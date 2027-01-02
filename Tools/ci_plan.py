"""Choose CI jobs from a complete checkout. Any missing proof costs a fresh run."""

import json
import os
from pathlib import Path
import re
import subprocess


WORKFLOW = ".github/workflows/swift.yml"
MAIN = {"catalog", "static-binding", "binding-receipts"}
FAST = {"binding-receipts", "resume-priority"}
PLAYER_NODE = ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml"
SCENARIO_INPUTS = {
    "Developer", "Plugins/GenerateSpecScenarios",
    "Sources/SwiftProofBindings", "Sources/ScenarioProjection",
    "Sources/CatalogModel", "Sources/OutcomeCommand",
}
PROOF_INPUTS = SCENARIO_INPUTS | {"Plugins/GenerateSpecCatalog"}
PLAYER_INPUTS = SCENARIO_INPUTS | {
    PLAYER_NODE, ".specgraph-workspace/specgraph.project.yaml",
    "Examples/PlayerResume/SpecScenarios.json", "Examples/PlayerResume/scenarios.json",
    "Experiments/GeneratedPlayerTests/review.json", "Experiments/PlayerResume/passport.json",
    "Experiments/PlayerResume/pilot.py", "Experiments/OutcomeGeneration/Sources/Demo/Video.swift",
    "Experiments/OutcomeGeneration/bindings.json", "Experiments/OutcomeGeneration/contracts.json",
}
# DeliveryLevels links PlayerResume Swift files and verifies the same passport anchors.
PASSPORT_INPUTS = {
    PLAYER_NODE, "Experiments/PlayerResume/Sources/PlayerResume", "Experiments/PlayerResume/Tests/PlayerResumeTests",
    "Experiments/PlayerResume/passport.json", "Experiments/PlayerResume/passport.py",
}
RESUME_INPUTS = PASSPORT_INPUTS | {
    "Experiments/ResumePriority", "Experiments/PlayerResume/pilot.py", "Experiments/PlayerResume/collect.py",
    "Experiments/OutcomeHistory/export.py", "Experiments/OutcomeHistory/history.py",
    "Experiments/OutcomeHistory/sources.py",
}
# Keys are the exact Actions job names, both for the matrix and for reuse.
CLIENTS = {
    "client-dispatch": {"Examples/Dispatch"},
    "client-trace-adapter": {"Experiments/TraceAdapter", "Sources/SpecLinkRuntime", "Package.swift"},
    "client-developer-install": {
        "Developer", "Examples/Lane", "Tools/check-developer-install.py", "Plugins",
        "Experiments/SupervisorPrompt", "Design/DecisionUse",
    },
    "client-macro-trial": {
        "Examples/MacroTrial", "Examples/Route", "Developer", "Tools/check-macro-trial.py", "Plugins",
    },
    "client-flow": {
        "Examples/RouteObservation", "Examples/BoundDispatch", "Examples/Dispatch", "Developer", "Tools/check-flow.py",
    },
    "client-parcel-proof": PROOF_INPUTS | {
        "Examples/ParcelProof", "Tools/check-parcel-proof.py", "Tools/test-parcel-proof.py",
        "Tools/parcel_setup.py", "Tools/prepare.sh",
        "Examples/Dispatch/passport.json", "Examples/Dispatch/plan.json", "Examples/Dispatch/mapping.json",
        "Sources/ParcelProofGenerator", "Sources/SpecLink", "Sources/SpecLinkMacros",
        "Sources/SpecIndex", "Sources/SpecEvidence", "Sources/SpecCatalog", "Sources/SpecTesting",
        ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0050.yaml",
    },
    "client-delivery-levels": PASSPORT_INPUTS | {
        "Experiments/DeliveryLevels", "Package.swift", "Sources/SpecLinkRuntime",
        "Experiments/TraceAdapter/Package.swift", "Experiments/TraceAdapter/Sources",
        ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0060.yaml",
        ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0061.yaml",
    },
    "client-generated-player-tests": PLAYER_INPUTS | {
        "Experiments/GeneratedPlayerTests", "Plugins/GenerateSpecCatalog",
        ".specgraph-workspace/docs/reviews/player-resume-pilot.md",
    },
    "client-player-example": PLAYER_INPUTS | {
        "Tools/check-player-example.py", "Tools/test-player-example.py",
        "Examples/PlayerResume/Current.swift", "Examples/PlayerResume/Target.swift",
        "Examples/PlayerResume/Package.swift", "Examples/PlayerResume/Package.resolved",
        "Examples/PlayerResume/Ontology", "Examples/PlayerResume/Plugins",
        "Examples/PlayerResume/Sources", "Examples/PlayerResume/Tests",
        "Sources/SpecScenarios", "Sources/SpecLink", "Sources/SpecLinkMacros",
        "Experiments/OutcomeGeneration/Package.swift", "Experiments/OutcomeGeneration/Plugins/OutcomeGeneration",
        "Experiments/OutcomeGeneration/Sources/Demo", "Experiments/OutcomeGeneration/Sources/OutcomeGenerator",
        "Experiments/TicketGate/passport.json",
    },
}
ALL = MAIN | FAST | CLIENTS.keys()
# Experiments/ArchitectureBinding/README.md contains pins checked by XCTest.
READMES = {
    "README.md", "SpecLink-API.md", "Developer/README.md", "Examples/PlayerResume/README.md",
    "Examples/BoundDispatch/README.md", "Examples/Dispatch/README.md", "Examples/Lane/README.md",
    "Examples/MacroTrial/README.md", "Examples/RouteEffects/README.md", "Examples/RouteObservation/README.md",
    "Experiments/DeclaredFlow/README.md", "Experiments/DeliveryLevels/README.md", "Experiments/FlowAliases/README.md",
    "Experiments/FlowChecks/README.md", "Experiments/ObservedFlow/README.md",
    "Experiments/SpecObjectFlow/README.md",
    "Experiments/SupervisorPrompt/README.md", "Experiments/SymbolBindings/README.md",
    "Experiments/TicketGate/README.md", "Experiments/TraceAdapter/README.md",
}


def git(*args):
    return subprocess.check_output(["git", *args], stderr=subprocess.PIPE)


def changes(old, new, *options, readers=None):
    """Expose deletions and both sides of renames, even with special characters."""
    raw = git("diff", "--no-renames", "--ignore-submodules=none", "--raw", "-z", *options, old, new, "--")
    fields = raw.split(b"\0")
    if fields.pop() or len(fields) % 2:
        raise ValueError("incomplete diff")
    paths = set()
    for header, name in zip(fields[::2], fields[1::2]):
        path = os.fsdecode(name)
        modes = header[1:].split()[:2]
        if (all(mode in (b"100644", b"000000") for mode in modes)
                and (path in READMES or re.fullmatch(r"Design/(?:[\w.-]+/)*[\w.-]+\.md", path))):
            if readers is not None:
                readers.add(path)
            continue
        paths.add(path)
    return paths


def touches(path, roots):
    return any(path == root or path.startswith(root + "/") for root in roots)


def required(paths, pr, readers=()):
    if not paths:
        return set()
    jobs = {"catalog"}
    if paths & {WORKFLOW, "Tools/ci_plan.py", "Tools/test_ci_plan.py"}:
        return ALL if pr else MAIN
    if pr:
        # A mixed diff still exercises clients whose guides changed alongside code.
        for path in paths.union(readers):
            if path.startswith(("Sources/Catalog", "Sources/Spec")):
                jobs.update({"client-developer-install", "client-macro-trial", "client-flow"})
            for client, roots in CLIENTS.items():
                if touches(path, roots):
                    jobs.add(client)
    for path in paths:
        if (path.startswith(("Experiments/SymbolBindings/", "Experiments/OutcomeHistory/",
                             "Experiments/PlayerResume/"))
                or path == PLAYER_NODE):
            jobs.add("binding-receipts")
        if pr and touches(path, RESUME_INPUTS):
            jobs.add("resume-priority")
        if pr and (path.startswith(("Experiments/ArchitectureBinding/", "Sources/CatalogModel/"))
                   or path in ("Tools/prepare.sh", "Tools/check-preparation.sh")
                   or re.fullmatch(r"Tools/[^/]+-architecture-[^/]+\.py", path)
                   or re.fullmatch(r"\.specgraph-workspace/specs/nodes/SPECLINK-SPEC-00(30|4[4-8])\.yaml", path)):
            jobs.add("static-binding")
    return jobs


def api(path):
    return json.loads(subprocess.check_output(["gh", "api", "repos/{owner}/{repo}/actions/" + path], timeout=12))


def proven(sha, number, base, jobs):
    # pull_requests[] can change after a synchronize. The run title pins the original base.
    runs = api(f"workflows/swift.yml/runs?event=pull_request&head_sha={sha}&per_page=100")
    title = f"Swift PR {number} base {base}"
    candidates = [run for run in runs["workflow_runs"] if run["display_title"] == title]
    if not candidates or runs["total_count"] != len(runs["workflow_runs"]):
        return False
    run = max(candidates, key=lambda item: item["run_number"])
    if (run["head_sha"] != sha or run["path"] != WORKFLOW or run["event"] != "pull_request"
            or run["status"] != "completed" or run["conclusion"] != "success"):
        return False
    result = api(f"runs/{run['id']}/attempts/{run['run_attempt']}/jobs?per_page=100")
    passed = {job["name"] for job in result["jobs"]
              if job["status"] == "completed" and job["conclusion"] == "success"}
    return jobs <= passed


def stack_scope(stack, target):
    number, position, size = stack["number"], stack["position"], stack["size"]
    base = stack["base"]
    if (not all(type(n) is int and n > 0 for n in (number, position, size))
            or position > size or base["ref"] != "main" or not re.fullmatch("[a-f0-9]{40}", base["sha"])
            or (position == 1 and base["ref"] != target["ref"])
            or (base["ref"] == target["ref"] and base["sha"] != target["sha"])):
        raise ValueError("invalid stack")
    git("merge-base", "--is-ancestor", base["sha"], "refs/remotes/origin/main")
    print(f"Stack {number}, position {position}/{size}.")
    return base["sha"], position == size


def checked_code(head, base):
    # Include the first code commit even when its parent is the base itself.
    history = git("rev-list", "--first-parent", "--parents", "--max-count=64", head, "^" + base)
    for entry in history.decode().splitlines():
        commit, parent, *_ = entry.split()
        if changes(parent, commit):
            return commit
    return None


def plan(event, checkout):
    if "pull_request" not in event:
        print(f"Main push: {event['before']} to {checkout}.")
        paths = changes(event["before"], checkout)
        print("Checking code changes." if paths else "No changes outside reader documentation.")
        return required(paths, False), ""
    pr = event["pull_request"]
    target, head = pr["base"], pr["head"]["sha"]
    base, tip = target["sha"], True
    stack = pr.get("stack")
    if stack is not None:
        base, tip = stack_scope(stack, target)
    elif target["ref"] != "main" and pr["draft"] is not True:
        # Stack submission can open drafts against an intermediate branch before linking them.
        raise ValueError("unknown stack base")
    parents = git("rev-list", "-1", "--parents", checkout).decode().split()
    if parents not in ([checkout, target["sha"], head], [checkout, base, head]):
        raise ValueError("unexpected merge")
    print(f"PR {event['number']}: base {base}, head {head}, merge {checkout}.")
    # Include the entire stack, even when only the lower layer changes code.
    readers = set()
    paths = changes(base, checkout, readers=readers) | changes(base, head, "--merge-base")
    jobs = required(paths, True, readers)
    if not jobs:
        print("No changes outside reader documentation.")
        return set(), base
    if pr["draft"] is True or not tip:
        print("Swift checks deferred until ready for review." if pr["draft"] else
              "Swift checks deferred to the stack tip.")
        return jobs & FAST, base
    if stack is not None or event["action"] != "synchronize" or changes(event["before"], head):
        print("Checking the full code change against the base.")
        return jobs, base
    commit = checked_code(head, base)
    if commit and not changes(commit, head):
        # Only guides changed by the original PR and different from its pinned base
        # could select a client. Exclude later edits and guides changed only on main.
        original_readers = set()
        changes(base, commit, readers=original_readers)
        if original_readers:
            branch_readers = set()
            changes(base, commit, "--merge-base", readers=branch_readers)
            original_readers.intersection_update(branch_readers)
        if proven(commit, event["number"], base, required(paths, True, original_readers)):
            print(f"Reusing successful checks for {commit} against {base}.")
            return set(), base
    print("No successful matching code run. Checking the full change.")
    return jobs, base


def select(event, checkout):
    try:
        return plan(event, checkout)
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        print("Could not establish CI scope. Running all checks.")
        return (ALL if "pull_request" in event else MAIN), ""


def outputs(selected):
    clients = sorted(selected.intersection(CLIENTS))
    return {
        "clients": json.dumps(clients),
        **{job: str(job in selected).lower() for job in sorted(MAIN | FAST)},
    }


if __name__ == "__main__":
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    selected, _ = select(event, os.environ["GITHUB_SHA"])
    print("Selected jobs:", ", ".join(sorted(selected)) or "plan only")
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        for key, value in outputs(selected).items():
            print(f"{key}={value}", file=output)
