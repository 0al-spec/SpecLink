"""Review proposal 0007 with a trusted SpecGraph checkout. No candidate is adopted."""

import argparse
import json
import shutil
import subprocess
import sys
from graphlib import TopologicalSorter
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory

WORKSPACE = Path(__file__).resolve().parents[1] / ".specgraph-workspace"
ROOT = "SPECLINK-SPEC-0007"
REVIEW = [f"SPECLINK-SPEC-{n:04d}" for n in range(7, 16)]
INPUTS = {"docs/proposals/0007-core-mvp.md", "docs/reviews/0007-core-mvp/inventory.md"}


def check_edges(parents: dict[str, list[str]], prerequisites: dict[str, list[str]]) -> set[str]:
    for node, refs in parents.items():
        if len(refs) != (0 if node == ROOT else 1) or set(refs + prerequisites[node]) - set(REVIEW):
            raise ValueError(f"{node}: invalid parent or unknown prerequisite")
    TopologicalSorter(parents).prepare()
    TopologicalSorter(prerequisites).prepare()

    # Every step must contribute to the independent trial. In this DAG a
    # single terminal leaf implies a path to the trial from every other leaf.
    leaves = set(REVIEW).difference(parent for refs in parents.values() for parent in refs)
    required = {node for refs in prerequisites.values() for node in refs}
    if (
        len(leaves) != 6
        or "SPECLINK-SPEC-0015" not in leaves
        or any(prerequisites[n] for n in set(REVIEW) - leaves)
        or required != leaves - {"SPECLINK-SPEC-0015"}
    ):
        raise ValueError("Expected all six steps to lead to the independent trial")
    return leaves


def check_references(draft: dict) -> None:
    from product_workspace_candidate_check import check_candidate

    node = draft["id"]
    for relation in ("refines", "relates_to", "depends_on"):
        refs = draft[relation]
        if (
            not isinstance(refs, list)
            or not all(isinstance(r, str) for r in refs)
            or len(refs) != len(set(refs))
        ):
            raise ValueError(f"{node}: invalid or duplicate {relation} reference")
    for related in draft["relates_to"]:
        if not related.startswith("SPECLINK-SPEC-") or Path(related).name != related or related == node:
            raise ValueError(f"{node}: invalid related draft")
        check_candidate(WORKSPACE, f"docs/drafts/{related}.yaml")


def copy_candidate(path: str, preview: Path) -> tuple[dict, int]:
    from native_bdd import load_native_bdd
    from product_workspace_candidate_check import check_candidate
    from spec_yaml import load_yaml_text

    candidate = check_candidate(WORKSPACE, path)
    node = candidate["source"]["spec_id"]
    raw = (WORKSPACE / path).read_bytes()
    if sha256(raw).hexdigest() != candidate["source"]["sha256"]:
        raise ValueError(f"{node}: input changed during review")
    source = raw.decode("utf-8")
    draft = load_yaml_text(source)
    if candidate["canonical"] or draft.get("draft_status") != "pre_canonical":
        raise ValueError(f"{node}: expected a draft")
    if not isinstance(draft["inputs"], list) or not INPUTS.issubset(draft["inputs"]):
        raise ValueError(f"{node}: missing roadmap input")
    scope = draft["specification"]["scope"]
    if (
        not isinstance(scope, dict)
        or not all(isinstance(scope.get(side), list) and scope[side] for side in ("in", "out"))
        or not isinstance(draft["acceptance"], list)
        or not draft["acceptance"]
    ):
        raise ValueError(f"{node}: incomplete scope or acceptance")
    bdd = load_native_bdd(source, profile="bdd_scenarios_v1")
    if bdd.findings or not bdd.extracted_count:
        raise ValueError(f"{node}: missing or invalid scenarios {bdd.findings}")

    check_references(draft)
    (preview / path).write_bytes(raw)
    (preview / "specs/nodes" / Path(path).name).write_bytes(raw)
    return draft, bdd.extracted_count


def prepare_preview(preview: Path) -> None:
    (preview / "specs/nodes").mkdir(parents=True)
    for name in (
        "specgraph.project.yaml",
        ".specgraph/spec-id-policy.json",
        ".specgraph/root_intent.md",
    ):
        (preview / name).parent.mkdir(exist_ok=True)
        shutil.copyfile(WORKSPACE / name, preview / name)
    for name in INPUTS:
        if not (WORKSPACE / name).is_file():
            raise ValueError(f"Missing review material: {name}")
    (preview / "docs/drafts").mkdir(parents=True)


def review(tools: Path, preview: Path) -> None:
    sys.path.insert(0, str(tools))

    def invoke(name: str, *args: str) -> str:
        run = subprocess.run(
            [sys.executable, "-B", str(tools / name), *args],
            cwd=preview,
            stdout=subprocess.PIPE,
            text=True,
            check=False,
        )
        if run.returncode:
            raise SystemExit(run.stdout or f"{name} exited {run.returncode}")
        return run.stdout

    prepare_preview(preview)
    project = json.loads(invoke("supervisor.py", "--build-project-environment", "--output-mode", "full"))
    if (
        project["summary"]["status"] != "valid"
        or project["project"]["project_id"] != "speclink"
        or not project["engine"]["core_locked"]
    ):
        raise ValueError("Expected a valid, core-locked SpecLink product workspace")

    paths = [f"docs/drafts/{node}.yaml" for node in REVIEW]
    prerequisites = {}
    parents = {}
    scenarios = 0
    for path in paths:
        draft, count = copy_candidate(path, preview)
        parents[draft["id"]] = draft["refines"]
        prerequisites[draft["id"]] = draft["depends_on"]
        scenarios += count

    invoke("spec_yaml_lint.py", "--workspace-root", str(preview), *paths)
    leaves = check_edges(parents, prerequisites)
    advice = json.loads(
        invoke(
            "product_workspace_next_moves.py",
            "--workspace-root",
            str(preview),
            "--target-spec",
            ROOT,
        )
    )
    if set(advice["scope"]["selected_spec_ids"]) != set(REVIEW):
        raise ValueError("Product advisor did not find the complete review subtree")
    print(f"{len(REVIEW)} drafts, {len(leaves)} leaves, {scenarios} native scenarios")
    print("Leaves without declared prerequisites:", *sorted(n for n in leaves if not prerequisites[n]))
    print("Advisor recommendation:", advice["recommended_next_move_kind"])
    print(
        invoke("supervisor.py", "--observe-graph-health", "--target-spec", ROOT, "--output-mode", "full")
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("specgraph", type=Path, help="Path to the trusted SpecGraph checkout")
    args = parser.parse_args()
    with TemporaryDirectory(prefix="speclink-0007-") as directory:
        try:
            review(args.specgraph.resolve(strict=True) / "tools", Path(directory))
        except (OSError, KeyError, TypeError, ValueError) as error:
            raise SystemExit(f"Roadmap check failed: {error}") from error
