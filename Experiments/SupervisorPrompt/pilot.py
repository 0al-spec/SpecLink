"""Local experiment. Run with the SpecGraph Python environment, once per process."""

import argparse
import contextlib
import hashlib
import io
import json
import os
import subprocess
import sys
import tarfile
import tempfile
from copy import deepcopy
from dataclasses import replace
from pathlib import Path
from unittest.mock import patch

from observer import RECEIPT, SHIPMENT, inspect_prompt

PIN = "a7531de82c0fd30160fd0c08c6c3cb76497c21b1"
STALE = (2, "", "Dry-run selection failed: stale_preview\n")


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def export_sources(repository, root):
    archive = root / "source.tar"
    subprocess.run(
        [
            "git",
            "--no-replace-objects",
            "-C",
            repository,
            "archive",
            "--format=tar",
            "-o",
            archive,
            PIN,
        ],
        check=True,
    )
    with tarfile.open(archive) as source:
        source.extractall(root / "SpecGraph", filter="data")
    return root / "SpecGraph" / "tools"


def cli(tools, *flags):
    result = subprocess.run(
        [sys.executable, "-EsB", tools / "supervisor.py", "--dry-run", *flags],
        capture_output=True,
        text=True,
        timeout=45,
    )
    return result.returncode, result.stdout, result.stderr


def preview(tools, *flags):
    code, output, error = cli(tools, "--selection-preview", *flags)
    require(code == 0 and not error, f"Preview failed {code} {error} {output}")
    return json.loads(output)


def trace_summary(trace, capture):
    if not capture:
        return trace
    # The earlier report used bound_id for the value before fault injection.
    # In the new profile bound_id is the argument that reached build_prompt.
    return {
        "selected_id": trace["selected_id"],
        "before_injection": trace["bound_id"],
        "bound_id": trace["rendered_id"],
    }


def observe(route, flags, expected, fault, journal=None):
    """Capture the input to full_dry_run and the output it actually releases."""
    original_run = route.full_dry_run
    original_render = route.sg.build_prompt
    decisions, render_calls = [], []

    def record(response):
        decisions.append(deepcopy(response))
        if journal:
            journal.selection(response)
        return original_run(response)

    def render(node, *args, **kwargs):
        original_id = node.id
        if fault == "wrong_node":
            node = route.sg.index_specs(route.sg.load_specs())[SHIPMENT.id]
        elif fault == "wrong_goal":
            node = replace(node, data={**node.data, "prompt": SHIPMENT.goal})
        render_calls.append({"bound_id": original_id, "rendered_id": node.id})
        if journal:
            journal.render(node)
        prompt = original_render(node, *args, **kwargs)
        if fault == "change_during_render":
            Path(RECEIPT.path).write_text(replace(RECEIPT, goal="List the refunded items.").yaml())
        elif fault == "switch_during_render":
            Path(RECEIPT.path).write_text(RECEIPT.yaml() + "maturity: 0.10\n")
        return prompt

    out, err = io.StringIO(), io.StringIO()
    with (
        patch.object(sys, "argv", ["supervisor.py", "--dry-run", *flags]),
        patch.object(route, "full_dry_run", record),
        patch.object(route.sg, "build_prompt", render),
        contextlib.redirect_stdout(out),
        contextlib.redirect_stderr(err),
    ):
        code = route.main()
    require(decisions == [expected], f"{fault} did not consume the expected decision exactly once")
    selected = decisions[0]["observation"]["selected_id"]
    require(
        len(render_calls) == 1 and render_calls[0]["bound_id"] == selected,
        f"Unexpected node binding {render_calls}",
    )
    trace = {"selected_id": selected, **render_calls[0]}
    result = (code, out.getvalue(), err.getvalue())
    if journal:
        journal.finish(result, route.capture().state)
    return result, trace


def compare(tools, route, binary, pin, task, checks, capture=None, label="tied"):
    swift = ["--preview-binary", str(binary), "--preview-sha256", pin]
    reference = preview(tools)
    state = ["--preview-state", reference["state_sha256"]]
    decision = preview(tools, "--preview-engine", "swift", *swift, *state)
    require(decision == {**reference, "engine": "swift", "binary_sha256": pin}, "Preview mismatch")
    selected = decision["observation"]["selected_id"]
    require(selected == task.id, f"Expected {task.id}, got {selected}")
    python_flags = ["--selection-engine", "python", *state]
    swift_flags = ["--selection-engine", "swift", *swift, *state]
    direct = cli(tools, *swift_flags)
    require(direct == cli(tools, *python_flags), "Uninstrumented dry runs disagree")

    cases = {}
    for fault, differences in checks.items():
        name = label if fault == "control" else fault
        journal = capture.start(name, decision, task.id) if capture else None
        result, trace = observe(route, swift_flags, decision, fault, journal)
        require(
            (result, trace) == observe(route, python_flags, reference, fault),
            f"{fault} engines disagree",
        )
        if fault == "control":
            require(result == direct, "Instrumentation changed the output")
        code, output, error = result
        require(code == 0 and not error, f"{fault} failed {code} {error}")
        check = inspect_prompt(output, task)
        require(check["headers"] == [selected, selected], f"{fault} headers changed")
        require(check["differences"] == differences, f"Unexpected {fault} observation {check}")
        cases[fault] = {
            "scenario": "SPECLINK-PROMPT-002" if differences else "SPECLINK-PROMPT-001",
            "trace": trace_summary(trace, capture),
            **check,
            "engines_agree": True,
            "stdout_sha256": hashlib.sha256(output.encode()).hexdigest(),
        }
    return {"decision": decision, "cases": cases}


def check_freshness(tools, route, swift, decision, capture=None, fault="change_during_render"):
    flags = ["--selection-engine", "swift", *swift, "--preview-state", decision["state_sha256"]]
    journal = capture.start(fault, decision, RECEIPT.id) if capture else None
    stale, trace = observe(route, flags, decision, fault, journal)
    require(stale == STALE, "Stale prompt leaked or unexpected error during rendering")
    require(cli(tools, *flags) == STALE, "Old state did not fail closed on replay")
    updated = preview(tools, "--preview-engine", "swift", *swift)
    require(updated["state_sha256"] != decision["state_sha256"], "Edit did not change state")
    unchanged = updated["snapshot_sha256"] == decision["snapshot_sha256"]
    if fault == "change_during_render":
        require(updated == {**decision, "state_sha256": updated["state_sha256"]}, "Ranking changed")
    else:
        require(
            not unchanged and updated["observation"]["selected_id"] == SHIPMENT.id,
            "Expected a different selected task after the ranking edit",
        )
    return {
        "scenario": "SPECLINK-PROMPT-003",
        "trace": trace_summary(trace, capture),
        "new_state_sha256": updated["state_sha256"],
        "snapshot_unchanged": unchanged,
        "stdout_bytes": len(stale[1]),
        "exit": stale[0],
        "diagnostic": stale[2].strip(),
        "old_state_rejected": True,
    }


def experiment(tools, binary, pin, capture=None):
    Path("specs/nodes").mkdir(parents=True)
    Path(SHIPMENT.path).write_text(SHIPMENT.yaml())
    Path(RECEIPT.path).write_text(RECEIPT.yaml())

    sys.path.insert(0, str(tools))
    import selection_preview as route

    swift = ["--preview-binary", str(binary), "--preview-sha256", pin]
    tied = compare(
        tools,
        route,
        binary,
        pin,
        RECEIPT,
        {
            "control": [],
            "wrong_node": ["id", "title", "goal", "path"],
            "wrong_goal": ["goal"],
        },
        capture,
    )
    tied["cases"]["change_during_render"] = check_freshness(
        tools, route, swift, tied["decision"], capture
    )
    extra = {}
    if capture:
        edited = replace(RECEIPT, goal="List the refunded items.")
        extra["revised"] = compare(
            tools, route, binary, pin, edited, {"control": []}, capture, "revised"
        )
        Path(RECEIPT.path).write_text(RECEIPT.yaml())
        tied["cases"]["switch_during_render"] = check_freshness(
            tools, route, swift, tied["decision"], capture, "switch_during_render"
        )
    else:
        # The legacy run changes the ranking between dry runs.
        Path(RECEIPT.path).write_text(RECEIPT.yaml() + "maturity: 0.10\n")
    switched = compare(tools, route, binary, pin, SHIPMENT, {"control": []}, capture, "switched")
    if capture:
        Path(RECEIPT.path).write_text(RECEIPT.yaml())
        extra["restored"] = compare(
            tools, route, binary, pin, RECEIPT, {"control": []}, capture, "restored"
        )
        require(extra["restored"]["decision"] == tied["decision"], "Restored selection changed")
    require(not Path("runs").exists(), "Unexpected run artifacts")
    return {
        "specgraph_commit": PIN,
        "tied": tied,
        "switched": switched,
        **extra,
        "evidence": "provider_reported",
        "admission": "not_evaluated",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--specgraph", type=Path, required=True, help="Local source Git repository")
    parser.add_argument("--preflight", type=Path, required=True, help="Trusted s4-preflight build")
    parser.add_argument("--sha256", required=True, help="Digest recorded at build time")
    parser.add_argument(
        "--capture-use", type=Path, help="New private directory for the synthetic journals"
    )
    parser.add_argument(
        "--scratch", type=Path, required=True, help="Existing private scratch directory"
    )
    args = parser.parse_args()
    binary = args.preflight.resolve(strict=True)
    capture = None
    if args.capture_use:
        from capture_use import Capture

        require(
            hashlib.sha256(binary.read_bytes()).hexdigest() == args.sha256,
            "preflight_digest_mismatch",
        )
        capture = Capture(args.capture_use.absolute(), PIN, args.sha256)
    with tempfile.TemporaryDirectory(dir=args.scratch.resolve(strict=True)) as directory:
        root = Path(directory)
        tools = export_sources(args.specgraph.resolve(strict=True), root)
        workspace = root / "workspace"
        workspace.mkdir()
        os.environ["TMPDIR"] = directory
        tempfile.tempdir = directory
        with contextlib.chdir(workspace):
            report = experiment(tools, binary, args.sha256, capture)
    if capture:
        capture.finish()
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
