"""Check the scope and size of a proposed compatibility repair."""

import hashlib
import json
import re
from pathlib import PurePosixPath

TARGETS = {
    **{
        name: f".#packages.x86_64-linux.{name}"
        for name in (
            "attic-client-ci",
            "attic-server",
            "betterbird",
            "codebase-memory-mcp",
            "herdr",
            "himalaya-tui",
            "input-custom",
            "kagi-mcp",
            "osewa",
            "secretspec",
            "sysdvr",
            "voxtype-full",
        )
    },
    **{
        name: f".#nixosConfigurations.{name}.config.system.build.toplevel"
        for name in ("bastion", "voyager", "quasar")
    },
    "deck": '.#homeConfigurations."gabe@deck".activationPackage',
    "devshell": ".#devShells.x86_64-linux.default",
}
SHA = re.compile(r"[0-9a-f]{40}\Z")
INFRASTRUCTURE = re.compile(
    r"no space left on device|temporary failure in name resolution|could not resolve host|"
    r"connection timed out|connection reset|HTTP (?:error )?[45]\d\d|"
    r"unable to download|failed to download|out of memory|oom-kill|disk quota exceeded",
    re.IGNORECASE,
)
PROTECTED_PACKAGE = re.compile(
    r"^(attic-|secrets|cockpit$|cyber-mux$|home-assistant$|mcp-remote$|osewa$|reboot-to-windows$)"
)
PROTECTED_LINE = re.compile(
    r"\b(?:do(?:Install|Dist|Native|Cross)?Check|dontCheck|checkPhase|installCheckPhase|"
    r"preCheck|postCheck|checkFlags|checkFlagsArray|disabledTests|disabledTestPaths|"
    r"cargoTestFlags|cargoCheckType|pytestFlagsArray|allowInsecure|permittedInsecurePackages|"
    r"allowBroken|allowedRequisites|__noChroot|__impure|setuid|sudo|polkit|firewall|"
    r"assertions|assert)\b|"
    r"(?:^|\s)--(?:skip-tests|skip|no-tests|no-check|disable-tests|disable-testing)\b|"
    r"-D(?:BUILD_TESTING|BUILD_TESTS|ENABLE_TESTS)\s*=\s*(?:OFF|FALSE|0)\b",
    re.IGNORECASE,
)
PATCH_METADATA = re.compile(
    r"^(?:GIT binary patch|Binary files |(?:new file|deleted file|old|new) mode |"
    r"(?:rename|copy) (?:from|to) |Submodule )"
)
FILE_LIMIT = 65536
MAX_FILES = 6
MAX_LINES = 300


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(value):
    return hashlib.sha256(
        json.dumps(value, sort_keys=True, separators=(",", ":")).encode()
    ).hexdigest()


def editable(path):
    if not isinstance(path, str) or not re.fullmatch(r"[A-Za-z0-9_./-]+", path):
        return False
    parts = path.split("/")
    if any(part in ("", ".", "..") for part in parts):
        return False
    if parts[0] == "packages" and len(parts) >= 3:
        return not PROTECTED_PACKAGE.search(parts[1]) and path.endswith(
            (".nix", ".patch")
        )
    if parts[:3] == ["modules", "features", "workstation"]:
        return (
            len(parts) == 5 and parts[3] in ("apps", "gaming") and path.endswith(".nix")
        )
    return parts[0] == "overlays" and len(parts) >= 2 and path.endswith(".nix")


def patch_text(text):
    targets = []
    for line in text.splitlines():
        require(
            not PATCH_METADATA.match(line),
            "Source patches must not change file modes or identities.",
        )
        if line.startswith(("--- ", "+++ ")):
            path = line[4:].split("\t", 1)[0]
            parts = PurePosixPath(path).parts
            require(
                len(parts) >= 2
                and parts[0] in ("a", "b")
                and not any(part in (".", "..", ".git") for part in parts)
                and not any(
                    re.search(r"(?:^|[_.-])tests?(?:$|[_.-])", part, re.IGNORECASE)
                    for part in parts[1:]
                ),
                "Source patches may only change existing non-test source paths.",
            )
            targets.append((line[:3], parts[1:]))
        elif line.startswith(("+", "-")):
            require(
                not PROTECTED_LINE.search(line[1:]),
                "A source patch changes a protected setting.",
            )
    require(
        len(targets) > 0
        and len(targets) % 2 == 0
        and all(
            old[0] == "---" and new[0] == "+++" and old[1] == new[1]
            for old, new in zip(targets[::2], targets[1::2])
        ),
        "Source patches must keep their source file targets.",
    )


def failed_phase(record):
    return next(
        (phase for phase in record["phases"].values() if phase["exit_code"] != 0), None
    )


def actionable_failure(record):
    phase = failed_phase(record)
    return (
        phase is not None
        and 0 < phase["exit_code"] < 128
        and not phase.get("infrastructure_failure")
    )


def prepare_records(records, sha):
    require(bool(SHA.fullmatch(sha)), "Invalid build SHA.")
    seen = set()
    complete = set()
    failures = []
    for record in records:
        require(
            record.get("version") == 1 and record.get("sha") == sha,
            "Diagnostic identity does not match.",
        )
        target = record.get("target")
        require(
            target in TARGETS.values() and target not in seen,
            "Invalid or duplicate diagnostic target.",
        )
        seen.add(target)
        if record.get("complete") is not True:
            continue
        phases = record.get("phases", {})
        require(
            set(phases) in ({"evaluation"}, {"evaluation", "build"}),
            "Invalid diagnostic phases.",
        )
        for phase in phases.values():
            require(type(phase.get("exit_code")) is int, "Invalid exit status.")
            require(
                isinstance(phase.get("log"), str) and len(phase["log"]) <= FILE_LIMIT,
                "Invalid diagnostic log.",
            )
        require(
            failed_phase(record) or "build" in phases,
            "A successful build phase is missing.",
        )
        complete.add(target)
        if failed_phase(record):
            failures.append(record)
    return complete, failures
