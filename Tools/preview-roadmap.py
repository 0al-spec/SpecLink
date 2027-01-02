"""Preview the SpecLink roadmap in a separate SpecSpace workspace."""

import argparse
import json
import shutil
import subprocess
import sys
from graphlib import TopologicalSorter
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory

REPO = Path(__file__).resolve().parents[1]
WORKSPACE = REPO / ".specgraph-workspace"
CORE = "SPECLINK-SPEC-0007"


def read_candidate(workspace, path):
    from product_workspace_candidate_check import check_candidate
    from spec_yaml import load_yaml_text

    candidate = check_candidate(workspace, path.relative_to(workspace).as_posix())
    raw = path.read_bytes()
    node = load_yaml_text(raw.decode("utf-8"))
    if candidate["canonical"] or node.get("draft_status") != "pre_canonical":
        raise ValueError(f"Expected a draft at {path.name}")
    if sha256(raw).hexdigest() != candidate["source"]["sha256"]:
        raise ValueError(f"Source changed during inspection at {path.name}")
    if node.get("status") != "idea" or node.get("acceptance_evidence"):
        raise ValueError(
            f"Review the projection before including lifecycle or evidence changes at {path.name}"
        )
    if not node.get("acceptance"):
        raise ValueError(f"Missing criteria at {path.name}")
    return node, candidate["source"]


def read_drafts():
    from spec_yaml import load_yaml_text

    layout = load_yaml_text((WORKSPACE / "docs/roadmap.yaml").read_text())
    nodes = {}
    sources = {}
    for path in sorted((WORKSPACE / "docs/drafts").glob("SPECLINK-SPEC-*.yaml")):
        nodes[path.stem], sources[path.stem] = read_candidate(WORKSPACE, path)

    for key, parent in layout["parents"].items():
        if nodes[key].get("refines"):
            raise ValueError(f"Candidate now declares a parent. Review layout for {key}")
        nodes[key]["refines"] = [parent]
    for key, label in layout["labels"].items():
        node = nodes[key]
        spec = node["specification"]
        spec["objective"] = " ".join([node["title"] + ".", spec.get("objective", "")]).strip()
        node["title"] = label
    return layout["root"], nodes, sources


def read_canonical(workspace):
    from spec_yaml import load_yaml_text
    from traceability.criterion_inputs import read_regular

    nodes, sources, originals = {}, {}, {}
    for path in sorted((workspace / "specs/nodes").glob("*.yaml")):
        if path.resolve(strict=True) != path:
            raise ValueError(f"Expected a regular canonical source at {path}")
        raw = read_regular(path)
        node = load_yaml_text(raw.decode("utf-8"))
        key = path.stem
        if node.get("id") != key or node.get("kind") != "spec" or "draft_status" in node:
            raise ValueError(f"Expected a canonical SpecLink node at {path.name}")
        nodes[key] = node
        sources[key] = dict(
            path=path.relative_to(workspace).as_posix(), spec_id=key, sha256=sha256(raw).hexdigest()
        )
        originals[key] = raw
    roots = [key for key, node in nodes.items() if not node.get("refines")]
    if len(roots) != 1:
        raise ValueError("Expected one canonical roadmap root in specs/nodes")
    return roots[0], nodes, sources, originals


def check_milestones(workspace, nodes):
    directory = workspace / "docs/drafts/0017"
    milestones = {f"SPECLINK-SPEC-{n:04d}": f"M{i}" for i, n in enumerate(range(57, 63), start=11)}
    missing = milestones.keys() - nodes.keys()
    if missing:
        raise ValueError(f"Incomplete M11–M16 adoption. Missing canonical IDs: {sorted(missing)}")
    files = set(directory.glob("*.yaml")) | set(directory.glob("*.yml"))
    if files != {directory / f"{key}.yaml" for key in milestones}:
        raise ValueError("Expected exactly the six M11–M16 drafts in docs/drafts/0017")
    archives = {}
    for key, label in milestones.items():
        draft, source = read_candidate(workspace, directory / f"{key}.yaml")
        if (
            draft.get("gate_state", "none") != "none"
            or draft.get("admission", "not_evaluated") != "not_evaluated"
            or draft.get("evidence_claims")
        ):
            raise ValueError(f"Unexpected gate or admission on archived {key}")
        if not all(isinstance(draft.get(r), list) for r in ("refines", "depends_on", "relates_to")):
            raise ValueError(f"Expected explicit roadmap edges on {key}")
        if not isinstance(draft.get("title"), str) or not draft["title"].startswith(f"{label} · "):
            raise ValueError(f"Expected {label} on {key}")
        node = nodes[key]
        if "draft_status" in node or not node.get("status") or node["status"] == "idea":
            raise ValueError(f"Expected an adopted milestone at {key}")
        # Compare ordered criteria and the entire native specification, including every BDD step.
        for field in ("id", "kind", "title", "inputs", "refines", "depends_on", "relates_to",
                      "acceptance", "specification"):
            if field not in draft or node.get(field) != draft[field]:
                raise ValueError(f"{key}: {field} differs from the 0017 draft")
        archives[key] = source
    return archives


def check_graph(root, nodes):
    if root not in nodes:
        raise ValueError("Missing roadmap root")
    for relation in ("refines", "depends_on", "relates_to"):
        edges = {}
        for key, node in nodes.items():
            refs = node.get(relation, [])
            if (
                not isinstance(refs, list)
                or key in refs
                or len(set(refs)) != len(refs)
                or set(refs) - nodes.keys()
            ):
                raise ValueError(f"Invalid {relation} on {key}: {refs}")
            if relation == "refines" and len(refs) != (0 if key == root else 1):
                raise ValueError(f"Expected one rooted tree. Check {key}")
            edges[key] = refs
        if relation != "relates_to":
            TopologicalSorter(edges).prepare()


def descendants(nodes, root):
    return {root}.union(
        *(descendants(nodes, key) for key, node in nodes.items() if root in node.get("refines", []))
    )


def annotate_review(nodes, sources, sg):
    review = json.loads(
        subprocess.check_output(
            [sys.executable, "-B", str(REPO / "Tools/check-core-review.py"), str(sg), "--json"]
        )
    )
    if review["canonical"] or review["admission"] != "not_evaluated":
        raise ValueError("Unexpected Core review authority")
    groups = {}
    for address, row in review["criteria"].items():
        key = address.split("#")[0]
        if row["source"]["sha256"] != sources[key]["sha256"]:
            raise ValueError(f"Wrong source for {address}")
        groups.setdefault(key, []).append(row)
    if set(groups) != descendants(nodes, CORE):
        raise ValueError("Core review no longer covers the Core subtree")
    for key, rows in groups.items():
        node = nodes[key]
        summary = list(review["criteria"].values()) if key == CORE else rows
        exercised = sum(row["review"] == "exercised" for row in summary)
        node["title"] += f" · {exercised}/{len(summary)} exercised"
        notes = [f"Review at {review['revision'][:8]} (draft, no admission)."]
        for row in rows:
            if row["review"] != "exercised":
                notes.append(f"{row['source']['pointer']} {row['review']} — {row['note']}")
        spec = node["specification"]
        spec["objective"] = " ".join([*notes, spec["objective"]])
        node["inputs"].append("docs/reviews/0007-core-mvp/review.md")
    return review


def build(sg, preview, *, draft=False, m11_m16=False):
    from spec_node_scenarios import encode_sidecar, native_scenario_sidecar
    from spec_yaml import dump_canonical_yaml

    if draft and m11_m16:
        raise ValueError("Select one preview mode")
    originals = {}
    if draft:
        root, nodes, sources = read_drafts()
    else:
        root, nodes, sources, originals = read_canonical(WORKSPACE)
    check_graph(root, nodes)
    if m11_m16:
        archives = check_milestones(WORKSPACE, nodes)
    if draft:
        review = annotate_review(nodes, sources, sg)
    directory = preview / "specs/nodes"
    directory.mkdir(parents=True)
    for source in ("specgraph.project.yaml", ".specgraph/root_intent.md", ".specgraph/spec-id-policy.json"):
        (preview / source).parent.mkdir(exist_ok=True)
        shutil.copyfile(WORKSPACE / source, preview / source)
    paths = []
    scenarios = set()
    for key, node in nodes.items():
        path = directory / f"{key}.yaml"
        raw = originals[key] if key in originals else dump_canonical_yaml(node).encode("utf-8")
        sidecar = native_scenario_sidecar(raw, source_redacted=False)
        if not sidecar or sidecar["scenario_projection"]["state"] != "present":
            raise ValueError(f"Missing or invalid native scenarios for {key}")
        for scenario in sidecar["scenario_projection"]["native"]:
            if scenario["id"] in scenarios:
                raise ValueError(f"Duplicate scenario {scenario['id']}")
            scenarios.add(scenario["id"])
        path.write_bytes(raw)
        path.with_suffix(".scenarios.json").write_bytes(encode_sidecar(sidecar))
        paths.append(path.relative_to(preview).as_posix())
        sources[key]["preview_sha256"] = sha256(raw).hexdigest()

    def run(script, *args):
        command = [sys.executable, "-B", str(sg / "tools" / script), *args]
        result = subprocess.run(command, cwd=preview, stdout=subprocess.PIPE, text=True)
        if result.returncode:
            raise ValueError(f"{script} failed: {result.stdout}")
        return json.loads(result.stdout)

    project = run("supervisor.py", "--build-project-environment", "--output-mode", "full")
    if (
        project["summary"]["status"] != "valid"
        or project["project"]["project_id"] != "speclink"
        or not project["engine"]["core_locked"]
    ):
        raise ValueError("Expected a valid core-locked SpecLink workspace")
    run("spec_yaml_lint.py", "--workspace-root", str(preview), *paths)
    advice = run("product_workspace_next_moves.py", "--workspace-root", str(preview), "--target-spec", root)
    if set(advice["scope"]["selected_spec_ids"]) != set(nodes):
        raise ValueError("SpecGraph did not select the full roadmap")
    # Prevent the viewer from substituting example activity and traces.
    run("supervisor.py", "--build-spec-activity-feed")
    run("supervisor.py", "--build-proposal-spec-trace-index")
    run(
        "supervisor.py",
        "--build-implementation-delta-snapshot",
        "--target-scope-kind",
        "active_subtree",
        "--target-spec-ids",
        root,
        "--operator-intent",
        "Inspect the SpecLink roadmap draft only." if draft else "Inspect the SpecLink roadmap.",
    )
    delta = json.loads((preview / "runs/implementation_delta_snapshot.json").read_text())
    if delta["validation_findings"] or set(delta["target"]["resolved_target_spec_ids"]) != set(nodes):
        raise ValueError("Incomplete implementation planning scope")
    run("supervisor.py", "--build-implementation-work-index")
    summary = dict(
        root=root,
        canonical=not draft,
        nodes=len(nodes),
        scenarios=len(scenarios),
        criteria=sum(len(n["acceptance"]) for n in nodes.values()),
        admission="not_evaluated",
    )
    if draft:
        summary["core_review"] = review["inventory_counts"]
    manifest = dict(summary, sources=sources)
    if draft:
        manifest["review"] = review
    if m11_m16:
        manifest["adoption_0017_sources"] = archives
    (preview / "roadmap.json").write_text(json.dumps(manifest, indent=2) + "\n")
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--draft", action="store_true", help="Project the historical drafts and Core review")
    mode.add_argument("--m11-m16", action="store_true", help="Check canonical M11–M16 against the 0017 drafts")
    parser.add_argument("specgraph", type=Path, help="Trusted SpecGraph checkout")
    parser.add_argument("destination", type=Path, help="New preview directory outside the project workspace")
    args = parser.parse_args()
    sg = args.specgraph.resolve(strict=True)
    sys.path.insert(0, str(sg / "tools"))
    target = args.destination.absolute()
    protected = REPO if args.m11_m16 else WORKSPACE
    if target.exists() or target.is_symlink() or target.resolve().is_relative_to(protected):
        parser.error("Select a fresh destination outside the project workspace")
    target.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=target.parent) as scratch:
        preview = Path(scratch) / "workspace"
        summary = build(sg, preview, draft=args.draft, m11_m16=args.m11_m16)
        preview.rename(target)
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
