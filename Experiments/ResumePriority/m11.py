"""One reviewed Player.resume example for proposal 0017."""
import argparse
import hashlib
import json
import os
import sys
import tempfile
from pathlib import Path
from uuid import UUID


REPO = Path(__file__).resolve().parents[2]
PLAYER = Path("Experiments/PlayerResume")
RUNNER = "Experiments/ResumePriority/m11.py"
sys.path.insert(0, str(REPO / "Experiments/OutcomeHistory"))
sys.path.insert(0, str(REPO / PLAYER))
from collect import capture, provenance
from export import measured
from passport import ENTRY_SOURCE, verify_passport
from pilot import CANDIDATE, POSITION, REVISION, NODE, check_frame, check_id, require, unique_object, write
from sources import verify


EXAMPLE = b"""import Foundation

@main
struct ResumePriority: Encodable {
    let run, operation: UUID
    let apiMS, playerFirstMS, apiFirstMS: Int
    let prior, first: Observation

    @MainActor
    static func main() throws {
        let playerFirstMS = 0
        let apiFirstMS = 42_000
        let player = Player(media: "clip-a", apiMS: 42_000, enabled: true, mode: .normal)
        let prior = try player.pause(Prior(media: "clip-a", positionMS: 0))
        guard prior.media == player.media, prior.positionMS == 0 else { throw Invalid.setup }

        let run = UUID()
        var first: Observation?
        let receipt = player.resume(run: run) { slot, operation, media, start in
            guard slot == .first, first == nil else { throw Invalid.capture }
            let shown = try Presentation.shared.present(media: media, startMS: start)
            first = Observation(slot: .first, operation: operation, frame: shown)
        }
        guard player.calls == 1, player.firstError == nil, player.laterError == nil,
              let first, first.operation == receipt.operation else { throw Invalid.capture }
        let capture = Self(run: run, operation: receipt.operation, apiMS: player.apiMS,
                           playerFirstMS: playerFirstMS, apiFirstMS: apiFirstMS,
                           prior: prior, first: first)
        FileHandle.standardOutput.write(try JSONEncoder().encode(capture))
    }

    enum Invalid: Error { case setup, capture }
}
"""


def digest(data):
    return hashlib.sha256(data).hexdigest()


def generate(output):
    output.mkdir(mode=0o700)
    with (output / "ResumePriority.swift").open("xb") as stream:
        stream.write(EXAMPLE)
    return preview()


def preview():
    return dict(example_sha256=digest(EXAMPLE), expected_ms=dict(player_first=0, api_first=42000),
                state="unexecuted")


def inspect_example(source):
    require(not source.is_symlink() and source.is_file() and source.stat().st_size == len(EXAMPLE)
            and source.read_bytes() == EXAMPLE, "expected the exact generated Swift example")
    return preview()


def pinned_inputs():
    verify_passport(REPO)
    pins = provenance(REPO)
    require(not pins["dirty"] and pins["sources"][NODE] == REVISION, "expected clean PlayerResume inputs")
    pins["runner_sha256"] = digest((REPO / RUNNER).read_bytes())
    inputs = {**pins["sources"], RUNNER: pins["runner_sha256"]}
    for name in inputs:
        source = REPO / name
        require(source.is_file() and source.resolve(strict=True) == source, "expected regular local inputs")
    # Check the complete measured inventory, including files missing from the working tree.
    verify(REPO, pins["commit"], inputs, lambda name: name == RUNNER or measured(name))
    return pins


def stage(root, sources):
    # Compile only the fixed bytes, never the input file or any sibling it names.
    for path, pin in sources.items():
        data = (REPO / path).read_bytes()
        require(digest(data) == pin, "source changed during staging")
        if path == ENTRY_SOURCE:
            # Keep the pilot's Prior, Observation and Receipt. Replace only its stdin driver.
            data, marker, _ = data.partition(b"\n@main\nstruct Entry:")
            require(marker, "unexpected PlayerResume entry")
        target = root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    package = root / PLAYER
    (package / "Sources/PlayerResume/ResumePriority.swift").write_bytes(EXAMPLE)
    return package


def measure(output, scratch, cache, sources):
    with tempfile.TemporaryDirectory(dir=scratch) as temp:
        private = Path(temp).resolve(strict=True)
        package = stage(private / "SpecLink", sources)
        env = dict(os.environ, TMPDIR=temp, CLANG_MODULE_CACHE_PATH=str(scratch / "modules"),
                   SWIFTPM_MODULECACHE_OVERRIDE=str(scratch / "modules"))
        args = ["swift", "build", "--package-path", package, "--scratch-path", private / "build",
                "--cache-path", cache, "--disable-automatic-resolution", "-j", "3", "--product", "PlayerResume"]
        capture(args, env)
        products = Path(capture([*args, "--show-bin-path"], env).strip()).resolve(strict=True)
        program = products / "PlayerResume"
        require(products.is_relative_to(private / "build") and program.is_file() and not program.is_symlink(),
                "unexpected Swift product")
        artifact = digest(program.read_bytes())
        write(output / "build.json", dict(plan_sha256=digest((output / "plan.json").read_bytes()),
                                          swift=capture(["swift", "--version"], env).strip(),
                                          artifact_sha256=artifact))
        raw = capture([program], env)
        require(artifact == digest(program.read_bytes()), "changed Swift product")
        return artifact, json.loads(raw, object_pairs_hook=unique_object)


def witness(observation, commit, artifact):
    prior, first = observation["prior"], observation["first"]
    seen = set()
    for value in (observation["run"], observation["operation"], prior["operation"]):
        check_id(value, seen)
        require(UUID(value).version == 4, "expected a version 4 UUID")
    for field, value in (("apiMS", 42000), ("playerFirstMS", 0), ("apiFirstMS", 42000)):
        require(type(observation[field]) is int and observation[field] == value, "changed input or expectation")
    require(prior["media"] == "clip-a" and check_frame(prior, "prior", prior["operation"]) == 0,
            "known zero setup failed")
    check_frame(first, "first", observation["operation"])
    require(first["presentedTime"] > prior["presentedTime"], "presentation order")

    def frame(value):
        return dict(media=value["media"], marker=value["marker"], position_ms=value["positionMS"],
                    presented_time=value["presentedTime"])

    operation = observation["operation"].lower()
    return dict(schema="speclink.resume_priority.v1", repository="0al-spec/SpecLink", commit=commit,
                node=CANDIDATE, node_sha256=REVISION, criterion=POSITION, pointer="/acceptance/0",
                review="reviewed_example", example_sha256=digest(EXAMPLE), artifact_sha256=artifact,
                run=observation["run"].lower(), operation=operation, media="clip-a", api_ms=observation["apiMS"],
                prior=frame(prior), expected_ms=preview()["expected_ms"], first=dict(frame(first), operation=operation))


def run(args):
    intent = inspect_example(args.example)
    require(args.reviewed_example_sha256 == intent["example_sha256"], "review digest mismatch")
    pins = pinned_inputs()
    args.output.mkdir(mode=0o700)
    write(args.output / "plan.json", dict(commit=pins["commit"], sources=pins["sources"],
                                          runner_sha256=pins["runner_sha256"],
                                         reviewed_example_sha256=args.reviewed_example_sha256,
                                         expected_ms=intent["expected_ms"]))
    args.scratch_path.mkdir(parents=True, exist_ok=True)
    artifact, observation = measure(args.output, args.scratch_path, args.cache_path, pins["sources"])
    write(args.output / "capture.json", observation)
    report = witness(observation, pins["commit"], artifact)
    write(args.output / "witness.json", report)
    return dict(witness_sha256=digest((args.output / "witness.json").read_bytes()),
                artifact_sha256=artifact, state="observed")


def external(path):
    value = Path(path)
    if not value.is_absolute() or value.resolve().is_relative_to(REPO):
        raise argparse.ArgumentTypeError("use an absolute path outside the checkout")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    generate_cmd = commands.add_parser("generate")
    generate_cmd.add_argument("--output", required=True, type=external)
    inspect_cmd = commands.add_parser("inspect")
    run_cmd = commands.add_parser("run", allow_abbrev=False)
    for command in (inspect_cmd, run_cmd):
        command.add_argument("--example", required=True, type=Path)
    run_cmd.add_argument("--reviewed-example-sha256", required=True)
    for name in ("output", "scratch-path", "cache-path"):
        run_cmd.add_argument("--" + name, required=True, type=external)
    args = parser.parse_args()
    os.umask(0o077)
    if args.command == "generate":
        result = generate(args.output)
    elif args.command == "inspect":
        result = inspect_example(args.example)
    else:
        result = run(args)
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, KeyError, TypeError) as error:
        sys.exit(f"ResumePriority: {error}")
