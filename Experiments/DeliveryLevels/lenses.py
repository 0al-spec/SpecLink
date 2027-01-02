"""Collect one private pilot or replay its two pinned inputs. Print only the scoped Swift projection."""

import argparse
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile

import argument_check
import collect
import pilot
from collect import PASSPORT, POLICY, REPORTER, ROOT, digest, encode, require, unique_object

NODE = ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml"
NODE_PIN = "sha256:2368547b39286ebc76192e7eb1b3f82c74358ac145f50e72316cf6b8918033bb"
PLAYER_SOURCE = "Experiments/PlayerResume/Sources/PlayerResume/Player.swift"
SYMBOL_PIN = "sha256:c757663863ddd0869237dbf990cf5694c54ba4a53a96340bce8844e86236876e"
PASSPORT_PIN = "sha256:429a0c4c6541c45b2068104976ea39acd244035bedd4d909660bf7e0573ea289"
EXTRA_INPUTS = ("Experiments/DeliveryLevels/lenses.py", "Experiments/DeliveryLevels/argument_check.py",
                ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0061.yaml")
LIMIT = 1_048_576


def checked_bytes(path, expected):
    """Pin the open file's bytes, including the canonical trailing newline."""
    flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
    with os.fdopen(os.open(path, flags), "rb") as handle:
        require(stat.S_ISREG(os.fstat(handle.fileno()).st_mode), "expected regular evidence")
        data = handle.read(LIMIT + 1)
    require(len(data) <= LIMIT and digest(data) == expected, "input digest mismatch")
    return data


def reviewed_inputs():
    # The declaration is addressed by its historical passport anchor, not the rollout's Git revision.
    checked_bytes(ROOT / NODE, NODE_PIN)
    checked_bytes(ROOT / PLAYER_SOURCE, SYMBOL_PIN)
    passport = checked_bytes(PASSPORT, PASSPORT_PIN)
    policy = checked_bytes(POLICY, pilot.POLICY_PIN)
    return passport, policy


def replay(evidence, expected, arguments, arguments_digest, reporter):
    """Keep M14 history private. Neither a player nor a build is needed for replay."""
    require(evidence.is_dir() and not evidence.is_symlink() and set(evidence.iterdir()) == {evidence / pilot.FILENAME},
            "expected only the M14 projection")
    require(not reporter.resolve(strict=True).is_relative_to(evidence.resolve()), "use a separate trusted reader")
    data = checked_bytes(evidence / pilot.FILENAME, expected)
    tests = checked_bytes(arguments, arguments_digest)
    passport, policy = reviewed_inputs()

    # Use the same immutable snapshots for M14, argument verification and export.
    with tempfile.TemporaryDirectory() as folder:
        staging = Path(folder)
        private = staging / "evidence"
        private.mkdir()
        projection_path = private / pilot.FILENAME
        projection_path.write_bytes(data)
        pilot.replay(private, expected, reporter)
        projection = json.loads(data, object_pairs_hook=unique_object)
        checked = argument_check.verify_arguments(projection, json.loads(tests, object_pairs_hook=unique_object))
        require(encode(checked) == tests and encode(projection) == data, "use the pinned canonical evidence")

        files = [projection_path]
        for name, content in [("passport.json", passport), ("policy.json", policy), ("arguments.json", tests)]:
            path = staging / name
            path.write_bytes(content)
            files.append(path)
        result = subprocess.run([reporter.resolve(strict=True), "--lenses", *files],
                                check=True, capture_output=True, timeout=30)

    # Only the trusted Swift reader constructs the closed, local-reviewer view.
    view = json.loads(result.stdout, object_pairs_hook=unique_object)
    require(view["schema"] == "speclink.player.lenses.v1" and view["policy"] == "local-reviewer-v1"
            and view["projectionDigest"] == expected and view["testDigest"] == arguments_digest
            and view["nodeDigest"] == NODE_PIN and view["symbolDigest"] == SYMBOL_PIN
            and view["passportDigest"] == PASSPORT_PIN and view["policyDigest"] == pilot.POLICY_PIN
            and view["source"] == projection["builds"][0]["source"], "unexpected reader profile")
    return view


def capture(args):
    reviewed_inputs()
    collect.check_source(args.source, additional_inputs=EXTRA_INPUTS)
    expected = pilot.collect(args)["digest"]
    evidence = args.work / "evidence"
    data = checked_bytes(evidence / pilot.FILENAME, expected)
    tests = encode(argument_check.collect_arguments(json.loads(data, object_pairs_hook=unique_object), args.scratch_path))
    collect.check_source(args.source, additional_inputs=EXTRA_INPUTS)
    arguments = args.work / "arguments.json"
    with os.fdopen(os.open(arguments, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as output:
        output.write(tests)
    view = replay(evidence, expected, arguments, digest(tests), args.scratch_path / "reporter" / REPORTER)
    collect.check_source(args.source, additional_inputs=EXTRA_INPUTS)
    require(view["source"] == args.source, "foreign source revision")
    print(encode(dict(digest=expected, argumentsDigest=digest(tests))).decode(), file=sys.stderr, end="")
    return view


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    live = actions.add_parser("collect")
    live.add_argument("--source", required=True)
    for key in ("work", "scratch-path", "cache-path"):
        live.add_argument("--" + key, type=Path, required=True)
    offline = actions.add_parser("replay")
    for key in ("evidence", "arguments", "reporter"):
        offline.add_argument("--" + key, type=Path, required=True)
    offline.add_argument("--digest", required=True)
    offline.add_argument("--arguments-digest", required=True)
    args = parser.parse_args()
    try:
        os.umask(0o077)
        if args.action == "collect":
            view = capture(args)
        else:
            view = replay(args.evidence, args.digest, args.arguments, args.arguments_digest, args.reporter)
        sys.stdout.buffer.write(encode(view))
    except (OSError, ValueError, LookupError, TypeError, AttributeError, OverflowError, RecursionError,
            subprocess.SubprocessError):
        # Child errors may include a raw observation address. Keep both output streams scoped.
        parser.error("check the reviewed inputs, private evidence pins and trusted delivery-report")


if __name__ == "__main__":
    main()
