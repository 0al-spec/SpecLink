"""Local adapter for sealed PlayerResume format 2 runs. Never execute retained programs."""

import argparse
import os
from pathlib import Path
import stat
import subprocess
import sys

from history import LIMIT, check, digest, document, encode, identity
from sources import verify

REPO = Path(__file__).resolve().parents[2]
PLAYER = "Experiments/PlayerResume/"
sys.path.insert(0, str(REPO / PLAYER))
import pilot

# Chosen by the experimental design, never by looking at the outcome.
FOCUS = {"initial": "reference", "disabled": "flag-off", "enabled": "regression", "rollback": "restored"}


def measured(path, *, node=pilot.NODE):
    if path in {node, "Package.swift", "Experiments/TraceAdapter/Package.swift",
                PLAYER + "Package.swift", PLAYER + "Package.resolved", PLAYER + "passport.json"}:
        return True
    if path.startswith(PLAYER) and path.count("/") == 2 and path.endswith(".py"):
        return True
    return path.endswith(".swift") and path.startswith(
        ("Sources/", "Experiments/TraceAdapter/Sources/", PLAYER + "Sources/", PLAYER + "Tests/"))


def check_directory(root):
    check(root.resolve(strict=True) == root.absolute() and root.is_dir(), "invalid root")
    total = 0
    for index, path in enumerate(root.rglob("*")):
        info = path.lstat()
        check(index < 256 and (stat.S_ISREG(info.st_mode) or stat.S_ISDIR(info.st_mode)),
              "unexpected archive member")
        total += info.st_size
        check(total <= 64 * 1024**2, "archive size")


def attempt(row, case, journal):
    check(row.get("name") == case["name"] and row["expected"] == case["expected"]
          and row["attempt"] == case["attempt"] == journal["attempt"]
          and row["operation"] == journal["operation"] and row["outcome"] == journal["outcome"],
          "unbound observation")
    conditions = {key: case[key] for key in ("mode", "media", "apiMS", "prior", "expected")}
    return dict(scenario_id=case["name"], id=identity(row["attempt"]), operation=identity(row["operation"]),
                journal_sha256=journal["journal"], conditions_sha256=digest(encode(conditions)),
                expected=row["expected"]["ms"], decision=row.get("decisionMS"),
                received=row.get("playMS"), effect=row["effect"], executed=row["executed"],
                decision_correct=row.get("decisionCorrect"), transferred=row.get("transferEqual"),
                outcome=row["outcome"], gap=row["gap"], last=row["last"])


def project(report, plan, passport, evidence, replay_sha256):
    check(report["format"] == 2 and report["authority"] == "provider_reported"
          and report["admission"] == "not_evaluated" and report["dirty"] is False,
          "only canonical, clean local runs")
    check(report["passport"] == plan["sources"][PLAYER + "passport.json"]
          and report["candidate"] == plan["node"]
          and report["revision"] == plan["sources"].get(plan["node"]) == pilot.REVISION, "source pins")
    builds = [dict(id=key, artifact_sha256=b["artifact"], test_bundle_sha256=b["testBundle"],
                   configuration_sha256=digest(encode(b["flags"]))) for key, b in report["builds"].items()]
    journals = iter(evidence["attempts"])
    history = []
    for event, planned, (name, _, _, cases) in zip(report["history"], plan["history"], pilot.matrix(), strict=True):
        obligations = event["obligations"]
        check(obligations.keys() == {pilot.POSITION, pilot.SILENT}, "unexpected PlayerResume inventory")
        bound = obligations[pilot.POSITION]
        silent = obligations[pilot.SILENT]
        check(silent["attempts"] == silent["tests"] == [] and silent["outcome"] == "unobserved",
              "unexpected token evidence")
        check(event["plan"] == evidence["plan"] and event["id"] == planned["id"]
              and event["name"] == planned["name"] == name, "activation pin")
        selected_id = FOCUS[planned["name"]]
        attempts = []
        for row, case, original in zip(bound["attempts"], planned["cases"], cases, strict=True):
            check(case["name"] == original["name"], "unexpected scenario")
            journal = next(journals)
            check(journal["activation"] == event["id"] and journal["artifact"] == event["artifact"],
                  "foreign journal")
            item = attempt(row, case, journal)
            attempts.append(dict(item, selected=case["name"] == selected_id))
        coverage = {pilot.POSITION: dict(tests=len(bound["tests"]), attempts=attempts),
                    pilot.SILENT: dict(tests=len(silent["tests"]), attempts=silent["attempts"])}
        history.append(dict(id=identity(event["id"]), sequence=event["sequence"], build=event["build"],
                            enabled=event["enabled"], artifact_sha256=event["artifact"],
                            selected_scenario_id=selected_id, obligations=coverage))
    check(next(journals, None) is None, "extra journal")
    reference, = (row for row in history[0]["obligations"][pilot.POSITION]["attempts"] if row["selected"])
    focus = dict(criterion=pilot.POSITION, conditions_sha256=reference["conditions_sha256"],
                 feature_role="PlayerResume", decision_role="PositionSelection",
                 consumer_role="PlaybackDelivery", effect_role="FirstPresentedFrame", unit="ms")
    provenance = dict(repository="0al-spec/SpecLink", commit=report["commit"], run=identity(report["run"]),
                      passport_sha256=report["passport"], node_sha256=report["revision"],
                      plan_sha256=evidence["plan"], replay_sha256=replay_sha256,
                      sources_sha256=digest(encode(plan["sources"])), source_count=len(plan["sources"]),
                      policy_sha256=digest(encode(plan["policy"])), evidence_sha256=report["comparison"]["evidence"])
    return document(passport=passport, pointers=plan["inventory"], node=pilot.CANDIDATE,
                    builds=builds, history=history, focus=focus, provenance=provenance)


def export(root, revision, replay_sha256):
    check_directory(root)
    plan = pilot.read(root / "plan.json")
    check(plan.get("format") == 2 and plan["commit"] == revision and plan["dirty"] is False, "source revision")
    # Verify the exact path recorded by this run against that commit's complete inventory.
    node = plan.get("node")
    check(node in (pilot.NODE, pilot.ARCHIVED_NODE), "unexpected PlayerResume candidate")
    verify(REPO, revision, plan["sources"], lambda path: measured(path, node=node))
    report = pilot.replay(root)
    check(digest(pilot.encoded(report)) == replay_sha256, "untrusted replay")
    # The replay checks each supported passport against its matching Entry.swift.
    passport = pilot.read(root / "passport.json")
    check(pilot.digest(root / "passport.json") == report["passport"], "foreign passport")
    evidence = pilot.read(root / "outcomes.json")
    check(encode(plan) == (root / "plan.json").read_bytes()
          and digest(encode(plan)) == evidence["plan"]
          and digest(encode(evidence)) == report["comparison"]["evidence"], "changed history")
    return project(report, plan, passport, evidence, replay_sha256)


def write(root, path, data):
    check(len(data) <= LIMIT and path.parent.resolve(strict=True) == path.parent.absolute()
          and root.resolve() not in path.absolute().parents, "invalid destination")
    with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as handle:
        handle.write(data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, required=True)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--replay-sha256", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        data = encode(export(args.archive, args.revision, args.replay_sha256))
        write(args.archive, args.output, data)
        print(digest(data))
    except (OSError, ValueError, TypeError, KeyError, AttributeError, RecursionError,
            IndexError, StopIteration, OverflowError, subprocess.SubprocessError):
        parser.error("Unavailable or inconsistent outcome evidence or destination")


if __name__ == "__main__":
    main()
