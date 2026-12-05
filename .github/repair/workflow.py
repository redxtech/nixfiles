"""Prepare, build, and verify bounded repairs to a flake update PR."""

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

from policy import (
    FILE_LIMIT,
    MAX_FILES,
    MAX_LINES,
    PROTECTED_LINE,
    SHA,
    TARGETS,
    actionable_failure,
    digest,
    editable,
    patch_text,
    prepare_records,
    require,
)

ATTEMPTS = (1, 2, 3)
DRAFT_LIMIT = 3 * 1024 * 1024
PROPOSAL_LIMIT = 128 * 1024


def git(cwd, *args, input=None):
    return subprocess.run(
        ["git", "-C", str(cwd), *args],
        input=input,
        capture_output=True,
        text=True,
        check=True,
    ).stdout


def load(path, limit=16 * 1024 * 1024):
    path = Path(path)
    require(path.stat().st_size <= limit, "The input file exceeds the size limit.")
    return json.loads(path.read_text())


def save(path, value):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(value, sort_keys=True))


def output(key, value):
    if name := os.environ.get("GITHUB_OUTPUT"):
        with open(name, "a") as stream:
            stream.write(f"{key}={value}\n")


def artifact_files(directory, filename):
    return [
        path
        for pattern in (filename, f"*/{filename}")
        for path in Path(directory).glob(pattern)
    ]


def source_files(cwd, sha):
    files = {}
    for entry in git(cwd, "ls-tree", "-r", sha).splitlines():
        metadata, path = entry.split("\t", 1)
        mode, kind, _ = metadata.split()
        if mode != "100644" or kind != "blob" or not editable(path):
            continue
        text = git(cwd, "show", f"{sha}:{path}")
        if len(text.encode()) <= FILE_LIMIT and "\x00" not in text:
            files[path] = text
    require(
        sum(len(text.encode()) for text in files.values()) <= 8 * 1024 * 1024,
        "The source snapshot exceeds the size limit.",
    )
    return files


def identity(plan):
    return {key: plan[key] for key in ("sha", "base", "pr")}


def prepare(args):
    sha, base = os.environ["BUILD_REF"], os.environ["BASE_REF"]
    plan = {
        "sha": sha,
        "base": base,
        "pr": int(os.environ["REPAIR_PR"]),
        "eligible": False,
        "attempt": 1,
    }
    try:
        require(SHA.fullmatch(sha) and SHA.fullmatch(base), "Invalid source SHA.")
        require(
            git(args.candidate, "rev-parse", "HEAD").strip() == sha,
            "The candidate checkout does not match.",
        )
        require(
            git(args.candidate, "diff", "--name-only", base, sha).splitlines()
            == ["flake.lock"],
            "The update must change only flake.lock before repair.",
        )
        records = [
            load(file, 524288)
            for file in artifact_files(args.diagnostics, "diagnostic.json")
        ]
        complete, failures = prepare_records(records, sha)
        actionable = [record for record in failures if actionable_failure(record)]
        focus = {record["target"] for record in actionable}
        plan.update(
            failures=actionable,
            focusTargets=[target for target in TARGETS.values() if target in focus],
            infrastructureTargets=[
                record["target"]
                for record in failures
                if not actionable_failure(record)
            ],
            missingTargets=[
                target for target in TARGETS.values() if target not in complete
            ],
            reason="An actionable Nix evaluation or build failed."
            if focus
            else "No actionable Nix build failure was recorded.",
        )
        if focus:
            old = json.loads(git(args.candidate, "show", f"{base}:flake.lock"))["nodes"]
            new = json.loads(git(args.candidate, "show", f"{sha}:flake.lock"))["nodes"]
            plan["inputs"] = {
                name: {
                    "before": old.get(name, {}).get("locked"),
                    "after": node.get("locked"),
                }
                for name, node in new.items()
                if old.get(name, {}).get("locked") != node.get("locked")
            }
            plan.update(files=source_files(args.candidate, sha), eligible=True)
    except (
        ValueError,
        KeyError,
        TypeError,
        OSError,
        subprocess.SubprocessError,
    ) as error:
        plan["reason"] = f"Repair admission failed: {error}"
    save(args.output, plan)
    matrix = [{"id": name, "target": target} for name, target in TARGETS.items()]
    focused = [
        entry for entry in matrix if entry["target"] in plan.get("focusTargets", ())
    ]
    output("eligible", str(plan["eligible"]).lower())
    output("focused-matrix", json.dumps({"include": focused}, separators=(",", ":")))
    output("final-matrix", json.dumps({"include": matrix}, separators=(",", ":")))
    print(plan["reason"])


def check_text(text):
    require(
        isinstance(text, str)
        and text
        and "\x00" not in text
        and len(text.encode()) <= FILE_LIMIT,
        "A repair file is empty, binary, or exceeds the size limit.",
    )
    return text


def apply_files(cwd, plan, changes):
    require(plan["eligible"] is True, "The repair plan is not eligible.")
    require(
        isinstance(changes, dict) and 0 < len(changes) <= MAX_FILES,
        "The draft exceeds the file limit or has no changes.",
    )
    cwd = Path(cwd).resolve()
    require(
        git(cwd, "rev-parse", "HEAD").strip() == plan["sha"],
        "The candidate SHA changed.",
    )
    require(
        not git(cwd, "status", "--porcelain"), "The candidate checkout is not clean."
    )
    for path, text in changes.items():
        require(editable(path), "The repair path is outside its allowed scope.")
        check_text(text)
        destination = cwd / path
        require(
            destination.resolve() == destination and destination.parent.is_dir(),
            "A repair path traverses a symlink or has no parent directory.",
        )
        if path in plan["files"]:
            require(
                destination.is_file()
                and destination.read_bytes() == plan["files"][path].encode(),
                "The source file differs from the original snapshot.",
            )
        else:
            require(
                not destination.exists()
                and path.startswith("packages/")
                and path.endswith(".patch"),
                "Only new local source patches can be added.",
            )
        if path.endswith(".patch"):
            patch_text(text)
            git(cwd, "apply", "--numstat", "-", input=text)
            if path not in plan["files"]:
                recipe = str(Path(path).with_name("package.nix"))
                require(
                    recipe in plan["files"]
                    and re.search(
                        rf"\./{re.escape(destination.name)}(?![A-Za-z0-9_./-])",
                        changes.get(recipe, ""),
                    ),
                    "A new source patch must be referenced by its changed local recipe.",
                )
        destination.write_bytes(text.encode())
    git(cwd, "add", "--", *changes)
    git(cwd, "diff", "--cached", "--check")
    recorded = git(cwd, "diff", "--cached", "--name-only", "--no-renames").splitlines()
    require(set(recorded) == set(changes), "The staged paths do not match the draft.")
    counts = git(cwd, "diff", "--cached", "--numstat", "--no-renames").splitlines()
    require(
        sum(int(value) for line in counts for value in line.split("\t", 2)[:2])
        <= MAX_LINES,
        "The draft exceeds the changed-line limit.",
    )
    diff = git(
        cwd,
        "diff",
        "--cached",
        "--no-ext-diff",
        "--no-textconv",
        "--no-renames",
        "--unified=0",
    )
    require(
        not any(
            PROTECTED_LINE.search(line[1:])
            for line in diff.splitlines()
            if line.startswith(("+", "-")) and not line.startswith(("+++ ", "--- "))
        ),
        "The draft changes a protected setting.",
    )
    return git(cwd, "write-tree").strip(), diff


def draft_identity(plan, draft):
    require(
        all(draft[key] == value for key, value in identity(plan).items())
        and type(draft["attempt"]) is int
        and draft["attempt"] in ATTEMPTS
        and SHA.fullmatch(draft["tree"]),
        "The draft identity is invalid.",
    )


def apply_draft(cwd, plan, draft):
    draft_identity(plan, draft)
    tree, diff = apply_files(cwd, plan, draft["files"])
    require(tree == draft["tree"], "The applied tree differs from the draft tree.")
    return diff


def propose(original, previous, proposal):
    edits = proposal["edits"]
    require(
        isinstance(edits, list) and len(edits) <= 24,
        "A proposal must contain no more than 24 edits.",
    )
    require(
        all(
            isinstance(proposal.get(key), str) and 0 < len(proposal[key]) <= limit
            for key, limit in (("summary", 1000), ("cause", 5000))
        ),
        "The proposal needs a bounded summary and rationale.",
    )
    if not edits:
        return {}
    changes = dict(previous)
    for edit in edits:
        path, old, new = edit["path"], edit["old"], edit["new"]
        require(editable(path), "The repair path is outside its allowed scope.")
        current = changes.get(path, original.get(path))
        if current is None:
            require(
                old is None and path.endswith(".patch"),
                "Only a local source patch may be added.",
            )
            text = check_text(new)
        else:
            require(
                isinstance(old, str)
                and old
                and current.count(old) == 1
                and isinstance(new, str),
                "An edit must match a unique text block in the current draft.",
            )
            text = check_text(current.replace(old, new, 1))
        if text == original.get(path):
            changes.pop(path, None)
        else:
            changes[path] = text
    require(changes != previous, "The proposal did not change the previous draft.")
    return changes


def check(args):
    plan, context = load(args.plan), load(args.context)
    proposal = load(args.proposal, PROPOSAL_LIMIT)
    result = {"allowed": False, "reason": "The agent did not propose a change."}
    try:
        attempt = int(os.environ["REPAIR_ATTEMPT"])
        require(
            attempt in ATTEMPTS
            and context["attempt"] == attempt
            and identity(context) == identity(plan),
            "The proposal context changed.",
        )
        previous = context.get("draft")
        if previous:
            draft_identity(plan, previous)
            require(
                previous["attempt"] == attempt - 1,
                "The previous draft is not from the preceding attempt.",
            )
        changes = propose(
            plan["files"], previous["files"] if previous else {}, proposal
        )
        if changes:
            tree, diff = apply_files(args.candidate, plan, changes)
            require(
                tree not in context.get("triedTrees", []),
                "This candidate tree was already tested.",
            )
            save(
                args.draft,
                {**identity(plan), "attempt": attempt, "tree": tree, "files": changes},
            )
            Path(args.draft).with_name("draft.patch").write_text(diff)
            result.update(allowed=True, reason="The draft passed the repair policy.")
    except (
        ValueError,
        KeyError,
        TypeError,
        OSError,
        subprocess.SubprocessError,
    ) as error:
        result["reason"] = f"The proposal failed the repair policy: {error}"
    save(args.output, result)
    output("has-patch", str(result["allowed"]).lower())
    print(result["reason"])


def receipt_identity(draft, stage):
    return {
        **identity(draft),
        "attempt": draft["attempt"],
        "tree": draft["tree"],
        "draft": digest(draft),
        "stage": stage,
    }


def validate(args):
    plan, draft = load(args.plan), load(args.draft, DRAFT_LIMIT)
    targets = plan["focusTargets"] if args.stage == "focused" else TARGETS.values()
    require(args.target in targets, "The validation target is not allowed.")
    receipt = {
        **receipt_identity(draft, args.stage),
        "target": args.target,
        "complete": False,
        "success": False,
        "reason": "Validation did not complete.",
    }
    save(args.output, receipt)
    try:
        apply_draft(args.candidate, plan, draft)
        os.environ["BUILD_REF"] = plan["sha"]
        subprocess.run(
            [
                sys.executable,
                str(Path(__file__).with_name("capture.py").resolve()),
                args.target,
                "./result-repair",
                str(Path(args.output).resolve().parent / "build"),
            ],
            cwd=args.candidate,
            check=True,
        )
        receipt.update(
            success=True,
            complete=True,
            reason="The repaired target built successfully.",
        )
    except (
        ValueError,
        KeyError,
        TypeError,
        OSError,
        subprocess.SubprocessError,
    ) as error:
        log = Path(args.output).parent / "build/diagnostic.json"
        if log.exists():
            diagnostic = load(log, 524288)
            receipt.update(
                diagnostic=diagnostic, complete=diagnostic["complete"] is True
            )
        receipt["reason"] = f"Repair validation failed: {error}"
    save(args.output, receipt)
    return 0 if receipt["success"] else 1


def receipts(directory):
    return [load(file, 524288) for file in artifact_files(directory, "receipt.json")]


def verify_receipts(records, draft, stage, targets):
    expected = receipt_identity(draft, stage)
    require(
        len(records) == len(targets)
        and {record.get("target") for record in records} == set(targets),
        "Validation receipts are missing or duplicated.",
    )
    require(
        all(
            record.get("complete") is True
            and type(record.get("success")) is bool
            and all(record.get(key) == value for key, value in expected.items())
            for record in records
        ),
        "Validation receipts are incomplete or do not match this draft.",
    )
    return all(record["success"] for record in records)


def revise(args):
    plan = load(args.plan)
    attempt = int(os.environ["REPAIR_ATTEMPT"])
    context = {
        **identity(plan),
        "attempt": attempt,
        "eligible": False,
        "failures": plan["failures"],
    }
    try:
        draft = load(args.draft, DRAFT_LIMIT)
        previous = load(args.context)
        draft_identity(plan, draft)
        require(
            attempt in ATTEMPTS[1:]
            and draft["attempt"] == previous["attempt"] == attempt - 1
            and identity(previous) == identity(plan),
            "The preceding proposal is from another round.",
        )
        records = receipts(args.validation)
        require(
            not verify_receipts(records, draft, "focused", plan["focusTargets"]),
            "The focused builds already passed.",
        )
        failed = [record for record in records if not record["success"]]
        _, diagnostics = prepare_records(
            [record["diagnostic"] for record in failed], plan["sha"]
        )
        require(
            {record["target"] for record in failed}
            == {record["target"] for record in diagnostics},
            "A failed target did not record a Nix failure.",
        )
        actionable = [record for record in diagnostics if actionable_failure(record)]
        require(actionable, "The remaining failures are infrastructure-only.")
        context.update(
            eligible=True,
            draft=draft,
            failures=actionable,
            triedTrees=[*previous.get("triedTrees", []), draft["tree"]],
            reason="At least one focused build still has an actionable Nix failure.",
        )
    except (
        ValueError,
        KeyError,
        TypeError,
        OSError,
        subprocess.SubprocessError,
    ) as error:
        context["reason"] = f"Automatic revision stopped: {error}"
    save(args.output, context)
    output("eligible", str(context["eligible"]).lower())
    print(context["reason"])


def model_context(args):
    plan, context = load(args.plan), load(args.context)
    require(
        context["eligible"] and identity(plan) == identity(context),
        "The model context is not eligible.",
    )
    draft = context.get("draft")
    if draft:
        draft_identity(plan, draft)
    save(
        args.output,
        {
            **context,
            "files": {**plan["files"], **(draft["files"] if draft else {})},
            "inputs": plan["inputs"],
            "historyFailures": plan["failures"] if draft else [],
        },
    )


def select(args):
    plan, draft = load(args.plan), load(args.draft, DRAFT_LIMIT)
    draft_identity(plan, draft)
    require(
        verify_receipts(
            receipts(args.validation), draft, "focused", plan["focusTargets"]
        ),
        "The focused builds did not pass.",
    )
    save(args.output, draft)


def report(args):
    plan = load(args.plan)
    evidence = Path(args.evidence)
    result = {
        **identity(plan),
        "version": 2,
        "admission": plan["reason"],
        "missingTargets": plan.get("missingTargets", []),
        "infrastructureTargets": plan.get("infrastructureTargets", []),
        "jobs": json.loads(os.environ.get("REPAIR_JOB_RESULTS", "{}")),
        "attempts": [],
        "selectedAttempt": None,
        "finalValidation": [],
        "publication": {
            "status": "not-published",
            "commit": None,
            "reason": "No repair passed every publication check.",
        },
    }
    Path(args.bundle).unlink(missing_ok=True)
    drafts = {}
    for attempt in ATTEMPTS:
        directory = evidence / f"proposal-{attempt}"
        if not directory.exists():
            continue
        entry = {
            "attempt": attempt,
            "reason": plan["reason"],
            "changes": [],
            "validation": [],
            "policy": {"allowed": False, "reason": "No proposal was available."},
        }
        result["attempts"].append(entry)
        try:
            if (directory / "context.json").exists():
                entry["reason"] = load(directory / "context.json")["reason"]
            for name, key, limit in (
                ("error", "error", 8192),
                ("checked", "policy", 8192),
                ("proposal", "proposal", PROPOSAL_LIMIT),
            ):
                if (file := directory / f"{name}.json").exists():
                    entry[key] = load(file, limit)
            if (directory / "draft.json").exists():
                draft = load(directory / "draft.json", DRAFT_LIMIT)
                draft_identity(plan, draft)
                require(
                    draft["attempt"] == attempt and entry["policy"]["allowed"] is True,
                    "The reported draft was not admitted for this attempt.",
                )
                drafts[attempt] = draft
                entry["changes"] = sorted(draft["files"])
                patch = directory / "draft.patch"
                require(
                    patch.stat().st_size <= DRAFT_LIMIT,
                    "The report diff exceeds the size limit.",
                )
                entry["diff"] = patch.read_text()
                Path(args.output).with_name(f"attempt-{attempt}.patch").write_text(
                    entry["diff"]
                )
            entry["validation"] = [
                public_receipt(record)
                for record in receipts(evidence / f"focused-{attempt}")
            ]
        except (ValueError, KeyError, TypeError, OSError) as error:
            entry["error"] = {"stage": "report", "message": str(error)}
    try:
        final = receipts(evidence / "final")
        result["finalValidation"] = [public_receipt(record) for record in final]
        if Path(args.selected).exists():
            draft = load(args.selected, DRAFT_LIMIT)
            attempt = draft["attempt"]
            require(
                drafts.get(attempt) == draft,
                "The selected draft does not match the admitted proposal.",
            )
            require(
                verify_receipts(
                    receipts(evidence / f"focused-{attempt}"),
                    draft,
                    "focused",
                    plan["focusTargets"],
                ),
                "The focused builds did not pass.",
            )
            require(
                verify_receipts(final, draft, "final", TARGETS.values()),
                "One or more final validation builds failed.",
            )
            diff = apply_draft(args.candidate, plan, draft)
            Path(args.output).with_name(f"attempt-{attempt}.patch").write_text(diff)
            save(args.bundle, draft)
            result["selectedAttempt"] = attempt
            result["publication"]["reason"] = (
                "All targets passed for the exact selected tree. Publication has not started."
            )
    except (
        ValueError,
        KeyError,
        TypeError,
        OSError,
        subprocess.SubprocessError,
    ) as error:
        result["publication"]["reason"] = (
            f"Publication did not pass verification: {error}"
        )
    save(args.output, result)


def public_receipt(record):
    return {
        key: record.get(key)
        for key in ("target", "tree", "stage", "complete", "success", "reason")
    }


def main():
    cli = argparse.ArgumentParser()
    commands = cli.add_subparsers(dest="command", required=True)
    for function, names in (
        (prepare, "candidate diagnostics output"),
        (check, "candidate plan context proposal draft output"),
        (validate, "candidate plan draft target stage output"),
        (revise, "plan context draft validation output"),
        (model_context, "plan context output"),
        (select, "plan draft validation output"),
        (report, "plan evidence selected candidate output bundle"),
    ):
        parser = commands.add_parser(function.__name__.replace("_", "-"))
        parser.set_defaults(handler=function)
        for name in names.split():
            parser.add_argument(
                f"--{name}",
                required=True,
                choices=("focused", "final") if name == "stage" else None,
            )
    args = cli.parse_args()
    return args.handler(args)


if __name__ == "__main__":
    sys.exit(main())
