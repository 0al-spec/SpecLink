"""Capture a single isolated deployment. Replay projections through the trusted Swift evaluator."""

import argparse
from copy import deepcopy
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from collect import (
    API_MS, FLAGS, MEDIA, PASSPORT, PLAN, PLAYER, POLICY, RELEASE, REPORTER, ROOT,
    build, capture, check_source, digest, encode, require, unique_object,
)

sys.path.insert(0, str(ROOT))
from Experiments.PlayerResume.passport import verify_passport

POLICY_PIN = "sha256:75c152daf8827a3539f865f406ad489a859349de6942a20aeaa042a7232f5e5c"
POSITION = "player.resume.preserves-position"
TOKEN = "player.resume.handles-expired-token"
FILENAME = "projection.json"


def inputs():
    passport = verify_passport(ROOT)  # Complete 0.1.1 inventory and all four reviewed source anchors.
    require(digest(POLICY.read_bytes()) == POLICY_PIN, "restore the reviewed delivery policy")
    return passport["metadata"], digest(PASSPORT.read_bytes())


def provenance(builds):
    # Cite the one reviewed declaration. Entry.swift here is a new collector, not the passport's old recorder.
    passport = verify_passport(ROOT)
    implementation = passport["spec"]["implementation"]
    selection = next(item for item in implementation["bindings"] if item["id"] == "resume-position")
    resume = next(item for item in implementation["elements"] if item["id"] == "resume")
    require(POSITION in selection["acceptance_criteria_ids"] and resume["id"] in selection["element_ids"],
            "expected the reviewed resume declaration")
    return dict(passport=passport["metadata"]["passport_id"], version=passport["metadata"]["version"],
                criterion=POSITION, binding=selection["id"], anchor=resume["anchors"][0],
                configurations={row["configuration"]: row["flags"] for row in builds})


def evaluate(reporter, data, policy, reject=False):
    # Snapshot the checked bytes. Never reopen the evidence path after checking its external digest.
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / FILENAME
        rules = Path(directory) / "policy.json"
        path.write_bytes(data)
        rules.write_bytes(policy)
        result = subprocess.run([reporter.resolve(strict=True), path, PASSPORT, rules], capture_output=True, timeout=30)
    if reject:
        require(result.returncode == 1 and not result.stdout and result.stderr.startswith(b"delivery-report: "),
                "expected rejection of crossed or stale evidence")
        return "rejected"
    if result.returncode:
        raise ValueError(result.stderr.decode(errors="replace").strip() or "Swift evaluator failed")
    return json.loads(result.stdout, object_pairs_hook=unique_object)


def check_history(projection):
    """Check the parent's selected sequence separately from the evaluator's verdicts."""
    records = projection["activations"]
    builds = projection["builds"]
    require(len(records) == len(PLAN) and len(builds) == 2, "incomplete pilot history")
    require(len({b["source"] for b in builds}) == 1, "A and B have different source pins")
    for (name, config, enabled), activation in zip(PLAN, records):
        scope = activation["scope"]
        require(scope["configuration"] == config and scope["enabled"] is enabled
                and activation["attempt"] == dict(scope=scope, media=MEDIA, apiMS=API_MS, mode="normal"),
                f"{name}: restore the selected pilot conditions")
        require(("run" in activation) == (name != "releaseOnly"), f"{name}: missing or unexpected process")


def scenarios(report):
    """Compare the Swift findings with the planned demonstration, retaining all observations."""
    expected = [("L4", "unknown"), (None, "matched"), ("L5", "not_evaluated"),
                ("L8", "violated"), (None, "matched")]
    comparison = {}
    for (name, _, _), row, (gap, outcome) in zip(PLAN, report["activations"], expected):
        position, token = row["criteria"]
        require(position["id"] == POSITION and token["id"] == TOKEN and token["firstGap"] == "L1"
                and token["outcome"] == "not_evaluated", "expected the complete passport inventory")
        samples = {item["kind"]: item for item in row["observations"]}
        matches = position.get("firstGap") == gap and position["outcome"] == outcome
        if name == "B-off":
            matches = matches and position["availability"] == "unavailable"
        if name in ("A1", "B1", "A2"):
            for kind in ("execution", "command"):
                sample = samples.get(kind, {})
                matches = matches and sample.get("media") == MEDIA and sample.get("positionMS") == API_MS
        if name == "B1":
            first, later = samples.get("first", {}), samples.get("later", {})
            matches = (matches and first.get("media") == later.get("media") == MEDIA
                       and first.get("positionMS") == 0 and abs(later["positionMS"] - API_MS) <= 500)
        comparison[name] = dict(asPlanned=matches, firstGap=position.get("firstGap"), outcome=position["outcome"])
    return comparison


def controls(projection, reporter, policy):
    """Deliberately remove or cross witnesses. Only the Swift evaluator computes findings."""
    output = {}
    for name, removed in [("missingExposure", {"exposure"}), ("missingFirst", {"first"}),
                          ("commandOnly", {"enginePlaying", "engineFailed", "first", "later"})]:
        modified = deepcopy(projection)
        events = modified["activations"][3]["run"]["observations"]
        events[:] = [event for event in events if event["kind"] not in removed]
        criterion = evaluate(reporter, encode(modified), policy)["activations"][3]["criteria"][0]
        output[name] = criterion
        if name == "missingExposure":
            excluded = encode(dict(json.loads(policy), exposure="excluded"))
            modified["policyDigest"] = digest(excluded)
            result = evaluate(reporter, encode(modified), excluded)["activations"][3]["criteria"][0]
            output["excludedExposure"] = result

    for name in ("staleA1", "crossedBuild", "foreignOperation"):
        modified = deepcopy(projection)
        rows = modified["activations"]
        if name == "staleA1":
            rows[4]["run"] = rows[1]["run"]
        elif name == "crossedBuild":
            rows[3]["run"]["scope"]["build"] = rows[1]["scope"]["build"]
        else:
            rows[3]["run"]["operation"] = rows[1]["run"]["operation"]
        output[name] = evaluate(reporter, encode(modified), policy, reject=True)
    return output


def review(data, expected, reporter):
    require(len(data) <= 1_048_576 and digest(data) == expected, "projection digest mismatch")
    _, passport = inputs()
    policy = POLICY.read_bytes()
    projection = json.loads(data, object_pairs_hook=unique_object)
    require(projection["policyDigest"] == digest(policy) == POLICY_PIN and projection["passportDigest"] == passport,
            "foreign passport or policy")
    report = evaluate(reporter, data, policy)
    check_history(projection)
    return dict(digest=expected, report=report, provenance=provenance(projection["builds"]), scenarios=scenarios(report),
                derivedControls=controls(projection, reporter, policy))


def replay(evidence, expected, reporter):
    require(evidence.is_dir() and not evidence.is_symlink() and set(evidence.iterdir()) == {evidence / FILENAME},
            "expected only the approved projection")
    path = evidence / FILENAME
    require(not path.is_symlink() and path.is_file() and path.stat().st_size <= 1_048_576,
            "expected a regular projection up to 1 MiB")
    require(reporter.name == REPORTER and not reporter.is_symlink() and reporter.is_file()
            and not reporter.resolve().is_relative_to(evidence.resolve()), "select a trusted offline delivery-report")
    return review(path.read_bytes(), expected, reporter)


def collect(args):
    work, scratch, cache = (p.resolve() for p in (args.work, args.scratch_path, args.cache_path))
    require(not any(p.is_relative_to(ROOT) for p in (work, scratch, cache))
            and not work.exists() and not scratch.exists(), "use fresh work and scratch paths outside the checkout")
    pairs = [(work, scratch), (work, cache), (cache, scratch)]
    require(not any(p.is_relative_to(q) or q.is_relative_to(p) for p, q in pairs),
            "separate the release, scratch and cache directories")
    check_source(args.source)
    feature, passport = inputs()
    work.mkdir(parents=True)
    scratch.mkdir(parents=True)
    reporter = build(scratch / "reporter", cache, REPORTER, RELEASE)
    installed = {config: build(scratch / config, cache, PLAYER, flags) for config, flags in FLAGS.items()}
    check_source(args.source)
    projection = capture(args.source, installed, feature, passport, POLICY_PIN)
    data = encode(projection)
    result = review(data, digest(data), reporter)
    check_source(args.source)
    evidence = work / "evidence"
    evidence.mkdir()
    (evidence / FILENAME).write_bytes(data)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    live = actions.add_parser("collect")
    live.add_argument("--source", required=True)
    for key in ("work", "scratch-path", "cache-path"):
        live.add_argument("--" + key, type=Path, required=True)
    offline = actions.add_parser("replay")
    offline.add_argument("--evidence", type=Path, required=True)
    offline.add_argument("--digest", required=True)
    offline.add_argument("--reporter", type=Path, required=True)
    args = parser.parse_args()
    try:
        os.umask(0o077)
        if args.action == "collect":
            result = collect(args)
        else:
            result = replay(args.evidence, args.digest, args.reporter)
        print(json.dumps(result, sort_keys=True, allow_nan=False))
    except (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.SubprocessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
