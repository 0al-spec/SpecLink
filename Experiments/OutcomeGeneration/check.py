"""Compare generated Swift clients locally or around fresh PlayerResume captures."""
import argparse
import hashlib
import json
from itertools import combinations
import os
from pathlib import Path
import re
import select
import subprocess
import time
import sys
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE.parent / "PlayerResume"))
import collect
from controls import check_matrix
from passport import SOURCE_BLOBS, verify_passport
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
    files += [HERE / "bindings.json", HERE / "contracts.json", pilot.HERE / "Package.swift",
              pilot.HERE / "Package.resolved", pilot.HERE / "passport.json",
              *(HERE.parents[1] / relative for relative in SOURCE_BLOBS)]
    proof = HERE / "Proof"
    for path in proof.rglob("*"):
        if path.is_file() and not {".build", ".swiftpm", "__pycache__"}.intersection(path.relative_to(proof).parts):
            files.append(path)
    for tree in (HERE / "Sources", HERE / "Plugins", consumer / "Sources", consumer / "Negative",
                 developer / "Sources/OutcomeCommand", developer / "Sources/SpecLink", developer / "Sources/SpecLinkMacros"):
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
    verify_passport(HERE.parents[1])
    paths = {"gate": "TicketGate/passport.json", "resume": "PlayerResume/passport.json"}
    contracts = read(HERE / "contracts.json")
    require(len(contracts) == len(paths) and {row["profile"]: row["passport"] for row in contracts} == paths,
            "unexpected profile or passport path")
    # Preserve contract order for the generator CLI, independently of binding order.
    pins = {}
    for row in contracts:
        path = HERE.parent / row["passport"]
        require(path.resolve(strict=True) == path, "external passport")
        pins[row["profile"]] = "sha256:" + digest(path)
    bindings = read(HERE / "bindings.json")
    require(len(bindings) == len(pins) and {item["profile"]: item["passportDigest"] for item in bindings} == pins,
            "passport drift")
    return pins


def verify_catalog(demo, bindings, contracts, pins):
    # Match the generator's ordered raw input digests to both compiled sites.
    inputs = (bindings, contracts, *pins.values())
    raw = b"".join(bytes.fromhex(item.removeprefix("sha256:")) for item in inputs)
    expected = "sha256:" + hashlib.sha256(raw).hexdigest()
    response = subprocess.check_output([demo, "catalog"], timeout=15)
    sites = json.loads(response, object_pairs_hook=unique_object)
    require(sites == dict.fromkeys(pins, expected), "stale OutcomeDemo catalog; rebuild with current inputs")
    return expected


def local(args, pins, contracts, catalog):
    import process_controls
    import public_client
    import third_client
    import validator_controls

    counts = json.loads(subprocess.check_output([args.demo, "local"], timeout=60), object_pairs_hook=unique_object)
    require(counts.pop("gateDigest") == pins["gate"] and counts.pop("videoDigest") == pins["resume"],
            "generated passport drift")
    require(counts == {"gate": 16, "video": 4, "videoSequences": 7}, "incomplete local matrix")
    area = args.work / "validation"
    area.mkdir()
    plan = process_controls.explain(args.generator, HERE, area / "explain")
    require(plan["catalogDigest"] == catalog, "review and executable catalogs diverged")
    rejected = validator_controls.check(args.generator, area)
    require(type(rejected) is int and rejected == validator_controls.EXPECTED_REJECTIONS, f"incomplete validator matrix: {rejected}")
    foreign = process_controls.check(args.demo, barrier)
    require(type(foreign) is list and len(foreign) == len(set(foreign)) == 16
            and all(type(item) is str and item for item in foreign), "incomplete scope controls")
    stale = process_controls.reject_stale(args.demo, args.generator, area, verify_catalog, contracts, pins)
    require(stale == ["bindings.json", "contracts.json"], "incomplete stale catalog controls")
    consumer = public_client.check(args.work / "consumer", args.scratch_path / "consumer", args.cache_path)
    require(consumer["product"] == "Admission" and consumer["passport"] == pins["gate"]
            and consumer["playback"]["passport"] == pins["resume"]
            and type(consumer["rejected"]) is dict and len(consumer["rejected"]) == 20
            and len(consumer["passed"]) == 11 and len(consumer["playback"]["passed"]) == 12,
            "consumer scope or coverage mismatch")
    third = third_client.check(args.work / "third", args.scratch_path / "third", args.cache_path)
    proof = HERE / "Proof"
    require(isinstance(third, dict) and third.get("product") == "Admission"
            and third.get("criterion") == read(proof / "contracts.json")[0]["criterion"]
            and third.get("passport") == "sha256:" + digest(proof / "Printer/passport.json")
            and third.get("lock") == digest(HERE / "Package.resolved")
            and third.get("passed") == ["MET", "WRONG", "LOSS", "REPEAT"]
            and third.get("violations") == ["blocked", "position", "wrongInk"]
            and third.get("adapter") == digest(proof / "Sources/Demo/Printer.swift")
            and third.get("missingDependenciesRejected") is True and third.get("sourceLessRejected") is True
            and third.get("wrongReplyRejected") is True,
            "third client evidence mismatch")
    products = [third.get(key) for key in ("executable", "combined", "custom")]
    require(third.get("customExecuted") is True
            and all(type(value) is str and re.fullmatch(r"[0-9a-fA-F]{64}", value) for value in products)
            and len({value.lower() for value in products}) == 3, "expected three distinct printer binaries")
    third_root = args.scratch_path / "third"
    third["explanation"] = process_controls.explain(args.generator, proof, area / "printer", assets=proof)
    for mode in ("custom", "combined"):
        stage = third_root / mode / "stage" / "Experiments" / HERE.name
        third[mode + "Explanation"] = process_controls.explain(args.generator, stage, area / mode)
    forwarded, = third["explanation"]["bindings"]
    custom, = third["customExplanation"]["bindings"]
    require(forwarded["command"] == "forwarded" and custom["command"] == "custom"
            and third["combinedExplanation"]["bindings"] == [*plan["bindings"], forwarded],
            "inconsistent command roles or combined profile order")
    return dict(cases=counts, rejected=rejected, foreign=foreign, consumer=consumer, third=third, explanation=plan,
                staleCatalogRejected=True, staleCatalogInputs=stale)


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


def exchange(demo, request, expected, launches, capture=None, *, stale=None):
    # Every generated invocation issues its own challenge before the player gets its request.
    with subprocess.Popen([demo, "attempt"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE) as child:
        try:
            child.stdin.write(json.dumps(request).encode() + b"\n")
            child.stdin.flush()
            ready = barrier(child.stdout)
            launch = ready.pop("launch")
            pilot.check_id(launch, launches)
            require(launch == launch.lower() and encoded(ready) == encoded(dict(expected, ready=True)),
                    "target mismatch before launch")
            if stale is not None:
                # Same request and matching values, but this resume did not start that process.
                output, error = child.communicate(stale.encode() + b"\n", timeout=15)
                require(child.returncode == 1 and not output and error.strip() == b"OutcomeDemo: scopeMismatch",
                        "old launch did not fail at the scope check")
                return
            raw = capture(launch)
            journal = json.loads(raw, object_pairs_hook=unique_object)
            require(journal["launch"] == launch, "player did not echo this invocation's launch")
            output, error = child.communicate(raw.encode() + b"\n", timeout=15)
            require(child.returncode == 0 and output.endswith(b"\n") and output.count(b"\n") == 1,
                    f"generated resume failed or unexpected output: {error[-250:]!r}")
            return raw, journal, launch, json.loads(output, object_pairs_hook=unique_object)
        finally:
            if child.poll() is None:
                child.kill()


def play_facts(journal):
    def frame(slot):
        if slot in journal:
            reading = journal[slot]
            return dict(media=reading["media"], positionMS=reading["positionMS"])
        return None

    codes = [sample["code"] for sample in journal["samples"]]
    decision, argument, receipt = codes if journal["enabled"] else (None, None, None)
    transfer = "aligned" if argument == decision else "changed"
    return dict(playCalls=journal["calls"], source=journal["source"], decisionMS=decision, inputMS=argument,
                receipt=receipt, transfer=transfer if journal["enabled"] else "notSent",
                first=frame("frame"), later=frame("later"))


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
    witnesses, operations = set(), set()
    original = collect.capture

    def capture(command, env, payload=None):
        if command[0] not in programs:
            return original(command, env, payload)
        plan, _, reserved = pilot.check_plan(directory)
        if not attempts:
            witnesses.update(reserved)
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
        bound = dict(request, build=selected["build"])

        def launch_player(launch):
            return original(command, env, json.dumps(dict(request, launch=launch)).encode())

        raw, journal, launch, answer = exchange(args.demo, bound, target, witnesses, launch_player)
        if not attempts:
            exchange(args.demo, bound, target, witnesses, stale=raw)
        entry = answer["entryOperation"]
        require(type(entry) is int and 0 < entry < 2**64 and entry not in operations, "invalid or reused entry")
        operations.add(entry)
        for key in ("session", "operation"):
            pilot.check_id(journal[key], witnesses)
        projected = dict(target, operation=journal["operation"], session=journal["session"],
                         run=plan["run"], build=selected["build"], activation=activation["id"],
                         entryPoint="Player.resume", entryOperation=entry, launch=launch, calls=1,
                         criterion=pilot.POSITION, digest=pins["resume"], catalogDigest=catalog,
                         outcome=answer["outcome"], finding=answer["finding"], **play_facts(journal))
        require(encoded(answer) == encoded(projected),
                f"{case['name']}: public call, play or effect mismatch")
        attempts.append(dict(name=case["name"], **answer))
        # The base collector receives its original projection and still owns freshProcess.
        del journal["launch"]
        return json.dumps(journal, allow_nan=False)

    with patch.object(collect, "capture", capture):
        collect.collect(config)
    report = pilot.replay(directory)
    # Agreement alone could accept a failed experiment, including a regression that never happened.
    check_matrix(report)
    python = [row for channel in report["history"]
              for row in channel["obligations"][pilot.POSITION]["attempts"]]
    swift = read(directory / "outcomes.json")["attempts"]
    require(len(attempts) == len(operations) == 20, "incomplete launch matrix")
    require(attempts[-1]["build"] == attempts[0]["build"] == "A"
            and attempts[0]["activation"] != attempts[-1]["activation"]
            and attempts[-1]["activation"] == report["current"]["id"], "missing fresh rollback")
    for item, row, recorded in zip(attempts, python, swift, strict=True):
        require(item["session"] == row["session"] and row["freshProcess"], "unexpected player session")
        for key in ("attempt", "operation", "outcome"):
            require(item[key] == row[key] == recorded[key], f"{item['name']}: mismatch in {key}")
        require(item["finding"] == finding(row), f"{item['name']}: finding disagrees with the first frame")
        first = None if row["effect"] is None else dict(media=row["effectMedia"], positionMS=row["effect"])
        later = dict(media=row["media"], positionMS=row["laterMS"]) if row.get("laterMS") is not None else None
        require(item["first"] == first and item["later"] == later, f"{item['name']}: presentation drift")
        require(item["decisionMS"] == row.get("decisionMS") and item["inputMS"] == row.get("playMS")
                and item["receipt"] == (int(row["returned"]) if row["executed"] else None)
                and item["playCalls"] == int(row["executed"]), f"{item['name']}: play mismatch")
        require(item["activation"] == recorded["activation"] and item["expectedMS"] == row["expected"]["ms"],
                "mismatched target or activation")
    return dict(run=report["run"], seal=digest(directory / "seal.json"), comparison=report["comparison"],
                playerLaunches=len(attempts), staleLaunchRejected=True,
                generatedCalls=sum(item["calls"] for item in attempts),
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
    inputs, pins = sources(), passports()
    bindings, contracts = digest(HERE / "bindings.json"), digest(HERE / "contracts.json")

    def check_inputs():
        require(sources() == inputs and list(passports().items()) == list(pins.items()),
                "inputs changed during build or comparison")

    build(args)
    check_inputs()
    binary, generator = digest(args.demo), digest(args.generator)
    catalog = verify_catalog(args.demo, bindings, contracts, pins)
    result = local(args, pins, contracts, catalog)
    if args.live:
        check_inputs()
        result.update(live(args, pins, catalog))
    check_inputs()
    require((digest(args.demo), digest(args.generator)) == (binary, generator), "built products changed")
    report = dict(mode="local" if args.local else "live", demo=binary, generator=generator, passports=pins,
                  sources={name: identity for name, (identity, _) in inputs.items()},
                  authority="provider_reported", admission="not_evaluated",
                  bindings=bindings, contracts=contracts, catalogDigest=catalog, **result)
    write(args.work / "report.json", report)
    print(json.dumps(report, sort_keys=True, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError, TypeError, subprocess.SubprocessError) as error:
        sys.exit(f"OutcomeGeneration: {error}")
