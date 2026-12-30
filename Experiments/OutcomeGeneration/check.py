"""Compare generated Swift clients locally or around fresh PlayerResume captures."""
import argparse
import hashlib
import json
from itertools import combinations
import os
from pathlib import Path
import select
import time
import subprocess
import sys
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE.parent / "PlayerResume"))
import collect
import pilot
from pilot import digest, encoded, read, require, unique_object, write


def prepare_paths(args):
    checkout = HERE.parents[1]
    paths = [args.work, args.scratch_path, args.cache_path]
    require(not any(path.is_symlink() for path in paths[:2]), "work and scratch must be fresh")
    args.work, args.scratch_path, args.cache_path = (path.resolve() for path in paths)
    paths = (checkout, args.work, args.scratch_path, args.cache_path)
    for left, right in combinations(paths, 2):
        require(not left.is_relative_to(right) and not right.is_relative_to(left),
                "checkout, work, scratch and cache must be separate")
    require(not args.work.exists() and not args.scratch_path.exists(), "work and scratch must be fresh")
    args.work.mkdir(parents=True)
    args.scratch_path.mkdir(parents=True)
    args.cache_path.mkdir(exist_ok=True, parents=True)


def sources():
    developer = HERE.parents[1] / "Developer"
    consumer = HERE / "Consumer"
    files = [HERE / "Package.swift", HERE / "Package.resolved", developer / "Package.swift",
             consumer / "Package.swift", consumer / "Package.resolved",
             *HERE.glob("*.py"), *pilot.HERE.glob("*.py")]
    for tree in (HERE / "Sources", HERE / "Plugins", consumer / "Sources", consumer / "Negative",
                 developer / "Sources/SpecLink", developer / "Sources/SpecLinkMacros"):
        files.extend(tree.rglob("*.swift"))
    return {str(file.resolve(strict=True).relative_to(HERE.parents[1])): (digest(file), file.stat().st_mtime_ns)
            for file in files}


def build(args):
    scratch = args.scratch_path / "client"
    command = ["swift", "build", "--package-path", HERE, "--scratch-path", scratch,
               "--cache-path", args.cache_path, "--disable-experimental-prebuilts",
               "--force-resolved-versions", "-j", "4"]
    subprocess.run(command, check=True, stdout=sys.stderr, timeout=1800)
    path = subprocess.check_output([*command, "--show-bin-path"], text=True, timeout=60).strip()
    require(path, "SwiftPM returned no product directory")
    products = Path(path).resolve(strict=True)
    require(not scratch.is_symlink() and products.is_relative_to(scratch), "products outside client scratch")
    args.demo = products / "OutcomeDemo"
    args.generator = products / "OutcomeGenerator"
    for program in (args.demo, args.generator):
        require(program.is_file() and not program.is_symlink() and os.access(program, os.X_OK),
                f"missing or external product: {program.name}")


def passports():
    pins = {profile: "sha256:" + digest(HERE.parent / experiment / "passport.json")
            for profile, experiment in (("gate", "TicketGate"), ("resume", "PlayerResume"))}
    bindings = read(HERE / "bindings.json")
    require({item["profile"]: item["passportDigest"] for item in bindings} == pins, "passport drift")
    return pins


def verify_catalog(demo, bindings, pins):
    # Match the generator's ordered raw input digests to BOTH compiled sites.
    inputs = (bindings, pins["gate"], pins["resume"])
    raw = b"".join(bytes.fromhex(item.removeprefix("sha256:")) for item in inputs)
    expected = "sha256:" + hashlib.sha256(raw).hexdigest()
    response = subprocess.check_output([demo, "catalog"], timeout=15)
    sites = json.loads(response, object_pairs_hook=unique_object)
    require(sites == dict(gate=expected, resume=expected), "stale OutcomeDemo catalog; rebuild with current inputs")
    return expected


def local(args, pins):
    import process_controls
    import public_client
    import validator_controls

    counts = json.loads(subprocess.check_output([args.demo, "local"], timeout=60), object_pairs_hook=unique_object)
    require(counts.pop("gateDigest") == pins["gate"] and counts.pop("videoDigest") == pins["resume"],
            "generated passport drift")
    require(counts == {"gate": 16, "video": 4, "videoSequences": 7}, "incomplete local matrix")
    area = args.work / "validation"
    area.mkdir()
    rejected = validator_controls.check(args.generator, area)
    foreign = process_controls.check(args.demo)
    process_controls.reject_stale(args.demo, args.generator, area, verify_catalog, pins)
    consumer = public_client.check(args.work / "consumer", args.scratch_path / "consumer", args.cache_path)
    require(isinstance(consumer, dict) and consumer, "missing public consumer results")
    return dict(cases=counts, rejected=rejected, foreign=foreign, consumer=consumer,
                staleCatalogRejected=True)


def barrier(stream):
    deadline = time.monotonic() + 15
    data = bytearray()
    while not data.endswith(b"\n"):
        remaining = deadline - time.monotonic()
        require(remaining > 0 and select.select([stream], [], [], remaining)[0], "target barrier timeout")
        chunk = stream.read1(4096)
        require(chunk and len(data) + len(chunk) <= 4096, "invalid target barrier")
        data.extend(chunk)
    require(data.count(b"\n") == 1, "unexpected output before launch")
    return json.loads(data, object_pairs_hook=unique_object)


def exchange(demo, request, expected, capture):
    # One evaluator per attempt. No journal is available until the target is acknowledged.
    with subprocess.Popen([demo, "attempt"], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as child:
        try:
            child.stdin.write(json.dumps(request).encode() + b"\n")
            child.stdin.flush()
            ready = barrier(child.stdout)
            require(encoded(ready) == encoded(dict(expected, ready=True)), "target mismatch before launch")
            raw = capture()
            output, _ = child.communicate(raw.encode() + b"\n", timeout=15)
            require(child.returncode == 0 and output.endswith(b"\n") and output.count(b"\n") == 1,
                    "generated resume failed or unexpected output")
            return raw, json.loads(output, object_pairs_hook=unique_object)
        finally:
            if child.poll() is None:
                child.kill()


def finding(row):
    if row["outcome"] != "violated":
        return row["outcome"]
    if row["effectMedia"] != row["media"]:
        return "media"
    require(abs(row["effect"] - row["expected"]["ms"]) > 500, "violation inside tolerance")
    return "position"


def live(args, pins, catalog):
    directory = args.work / "evidence"
    config = argparse.Namespace(directory=directory, scratch_path=args.scratch_path / "player", cache_path=args.cache_path)
    programs = {directory / label / "PlayerResume" for label in pilot.FLAGS}
    attempts = []
    original = collect.capture

    def capture(command, env, payload=None):
        if command[0] not in programs:
            return original(command, env, payload)
        plan, _, _ = pilot.check_plan(directory)
        entries = [(index, activation, case) for index, activation in enumerate(plan["history"])
                   for case in activation["cases"]]
        require(len(attempts) < len(entries), "unexpected extra launch")
        index, activation, case = entries[len(attempts)]
        selected = read(directory / "active.json")
        program = directory / activation["build"] / "PlayerResume"
        require(selected == pilot.selector(directory, activation, index, digest(program)), "activation changed")
        request = pilot.request(plan, selected, case)
        require(command == [program] and not program.is_symlink() and program.resolve() == program
                and "build" not in request and encoded(json.loads(payload, object_pairs_hook=unique_object)) == encoded(request),
                "unexpected player invocation")
        target = dict(attempt=case["attempt"], media=case["media"], expectedMS=case["expected"]["ms"],
                      expectedSource=case["expected"]["source"])
        raw, answer = exchange(args.demo, dict(request, build=selected["build"]), target,
                               lambda: original(command, env, payload))
        journal = json.loads(raw, object_pairs_hook=unique_object)
        projected = dict(target, operation=journal["operation"], outcome=answer["outcome"],
                         calls=1, criterion=pilot.POSITION, digest=pins["resume"],
                         catalogDigest=catalog, finding=answer["finding"])
        require(encoded(answer) == encoded(projected),
                f"{case['name']}: generated scope, target or passport mismatch")
        attempts.append(dict(name=case["name"], activation=activation["id"], **answer))
        return raw

    with patch.object(collect, "capture", capture):
        collect.collect(config)
    report = pilot.replay(directory)
    require(report["authority"] == "provider_reported" and report["admission"] == "not_evaluated",
            "unexpected player authority or admission")
    python = [row for channel in report["history"]
              for row in channel["obligations"][pilot.POSITION]["attempts"]]
    swift = read(directory / "outcomes.json")["attempts"]
    require(len(attempts) == 20, "expected 20 generated observations")
    for item, row, recorded in zip(attempts, python, swift, strict=True):
        for key in ("attempt", "operation", "outcome"):
            require(item[key] == row[key] == recorded[key], f"{item['name']}: mismatch in {key}")
        require(item["finding"] == finding(row), f"{item['name']}: finding disagrees with the first frame")
        require(item["activation"] == recorded["activation"] and item["expectedMS"] == row["expected"]["ms"],
                "mismatched target or activation")
    return dict(run=report["run"], seal=digest(directory / "seal.json"), comparison=report["comparison"],
                playerLaunches=len(attempts), generatedCalls=sum(item["calls"] for item in attempts),
                playCalls=sum(row["executed"] for row in python), attempts=attempts)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--local", action="store_true")
    mode.add_argument("--live", action="store_true")
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--scratch-path", type=Path, required=True)
    parser.add_argument("--cache-path", type=Path, required=True)
    args = parser.parse_args()
    os.umask(0o077)
    prepare_paths(args)
    inputs, pins, bindings = sources(), passports(), digest(HERE / "bindings.json")

    def check_inputs():
        require(sources() == inputs and passports() == pins and digest(HERE / "bindings.json") == bindings,
                "inputs changed during build or comparison")

    build(args)
    check_inputs()
    binary, generator = digest(args.demo), digest(args.generator)
    catalog = verify_catalog(args.demo, bindings, pins)
    result = local(args, pins)
    if args.live:
        check_inputs()
        result.update(live(args, pins, catalog))
    check_inputs()
    require((digest(args.demo), digest(args.generator)) == (binary, generator), "built products changed")
    report = dict(mode="local" if args.local else "live", demo=binary, generator=generator, passports=pins,
                  sources={name: identity for name, (identity, _) in inputs.items()},
                  authority="provider_reported", admission="not_evaluated",
                  bindings=bindings, catalogDigest=catalog, **result)
    write(args.work / "report.json", report)
    print(json.dumps(report, sort_keys=True, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError, TypeError, subprocess.SubprocessError) as error:
        sys.exit(f"OutcomeGeneration: {error}")
