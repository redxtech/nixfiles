"""Record Nix failures separately from cache upload failures."""

import json
import os
import re
import subprocess
import sys
from contextlib import nullcontext
from pathlib import Path

from policy import INFRASTRUCTURE

LOG_LIMIT = 65536
RAW_LOG_LIMIT = 16 * 1024 * 1024
STORE_PATH = r"/nix/store/[0-9a-z]{32}-[A-Za-z0-9+._?=-]+"
FAILED_DRV = re.compile(
    rf"^error: (?:Cannot build|builder for) '({STORE_PATH}\.drv)'", re.MULTILINE
)
BUILD_FILE = re.compile(
    r"\b(?:[A-Za-z0-9_-]+/)+(?:[A-Za-z0-9_-]+\.(?:rs|c|cc|cpp|h|hpp|comp|cmake))(?=:\d)"
)
WARNING = re.compile(rb"^(?:[^\s>]+>\s+)?warning:", re.IGNORECASE)


def infrastructure_error(line):
    return (
        not WARNING.match(line.lstrip())
        and INFRASTRUCTURE.search(line.decode("utf-8", errors="replace")) is not None
    )


def source_context(log):
    match = FAILED_DRV.search(log)
    if not match:
        return {}
    drv = match[1]
    try:
        if Path(drv).stat().st_size > 1024 * 1024:
            return {}
        # https://nix.dev/manual/nix/2.33/command-ref/new-cli/nix3-derivation-show
        raw = subprocess.check_output(
            ["nix", "derivation", "show", "--offline", drv],
            stderr=subprocess.DEVNULL,
            timeout=5,
        )
        data = json.loads(raw)
        entry = (
            data["derivations"][Path(drv).name] if "derivations" in data else data[drv]
        )
        src = entry["env"]["src"]
        if (
            not re.fullmatch(STORE_PATH, src)
            or not Path(src).is_dir()
            or Path(src).is_symlink()
        ):
            return {}
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        return {}

    root = Path(src)
    snippets = {}
    names = dict.fromkeys(
        [
            *BUILD_FILE.findall(log)[:32],
            "Cargo.toml",
            "build.rs",
            "CMakeLists.txt",
            "meson.build",
            "Makefile",
        ]
    )
    for name in names:
        if "secrets" in Path(name).parts:
            continue
        file = root / name
        try:
            if file.resolve() != file or not file.is_file():
                continue
            with file.open("rb") as stream:
                data = stream.read(8193)
            text = data[:8192].decode("utf-8", errors="ignore")
            if text and "\x00" not in text:
                snippets[name] = text + (
                    "\n[rest of source omitted]\n" if len(data) > 8192 else ""
                )
        except (OSError, RuntimeError):
            continue
        if len(snippets) == 4:
            break
    return snippets


def run_phase(command, log_path=None):
    error = re.compile(
        rb"error:|fatal error|Hunk #\d+ FAILED|FAILED|builder failed", re.IGNORECASE
    )
    with open(log_path, "wb") if log_path else nullcontext() as stream:
        return collect_phase(command, stream, error)


def collect_phase(command, stream, error):
    tail, head, failure, pending = b"", b"", b"", b""
    found, total, infrastructure = False, 0, False
    with subprocess.Popen(
        command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT
    ) as process:
        while chunk := process.stdout.read1(8192):
            sys.stdout.buffer.write(chunk)
            sys.stdout.buffer.flush()
            if stream and total < RAW_LOG_LIMIT:
                stream.write(chunk[: RAW_LOG_LIMIT - total])
            *lines, pending = (pending + chunk).split(b"\n")
            infrastructure |= any(infrastructure_error(line) for line in lines)
            # keep the line prefix so an oversized warning cannot become an error
            pending = pending[:LOG_LIMIT]
            total += len(chunk)
            head = (head + chunk)[:4096]
            if not found and any(
                not WARNING.match(line.lstrip()) and error.search(line)
                for line in lines
            ):
                found = True
                failure = tail[-4096:]
            if found:
                failure = (failure + chunk)[:45056]
            tail = (tail + chunk)[-LOG_LIMIT:]
        retained = (
            tail
            if total <= LOG_LIMIT
            else (
                head
                + b"\n[primary failure excerpt]\n"
                + failure
                + b"\n[final build output]\n"
                + tail[-14336:]
            )
        )
        return {
            "exit_code": process.wait(),
            "log": retained[:LOG_LIMIT].decode("utf-8", errors="replace"),
            "raw_log_truncated": total > RAW_LOG_LIMIT,
            "infrastructure_failure": infrastructure or infrastructure_error(pending),
        }


def capture(target, result, directory):
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    record = {
        "version": 1,
        "sha": os.environ["BUILD_REF"],
        "target": target,
        "phases": {},
        "complete": False,
    }
    path = directory / "diagnostic.json"

    def save():
        path.write_text(json.dumps(record))

    save()
    commands = {
        "evaluation": [
            "nix",
            "eval",
            f"{target}.drvPath",
            "--raw",
            "--show-trace",
            "--no-update-lock-file",
        ],
        "build": [
            "nix",
            "build",
            target,
            "--no-update-lock-file",
            "--out-link",
            result,
            "--print-build-logs",
        ],
    }
    status = 0
    for phase, command in commands.items():
        record["phases"][phase] = run_phase(command, directory / f"{phase}.log")
        log = record["phases"][phase]
        status = log["exit_code"]
        if 0 < status < 128 and phase == "build" and not log["infrastructure_failure"]:
            record["upstream"] = source_context(log["log"])
        save()
        if status:
            break
    record["complete"] = True
    save()
    return status if status >= 0 else 128 - status


if __name__ == "__main__":
    sys.exit(capture(*sys.argv[1:]))
