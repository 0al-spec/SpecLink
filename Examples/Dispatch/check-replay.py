"""Exercise the offline boundary on copies. Do not write to the original capture."""

import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path

import trial


def reject(reason, *args):
    try:
        trial.replay(*args)
    except ValueError as error:
        trial.require(reason in str(error), f"Unexpected rejection: {error}")
        return
    raise RuntimeError(f"Accepted a control intended to fail: {reason}")


def check(root, source, pin, reviewer):
    trial.replay(source, pin, reviewer)
    copy = root / "copy"
    shutil.copytree(source, copy)
    trial.replay(copy, pin, reviewer)
    reject("Different manifest", copy, "sha256:" + "0" * 64, reviewer)
    reject("Wrong review executable", copy, pin, Path(__file__))

    kit = root / "reviewer"
    shutil.copytree(reviewer.parent, kit)
    schema = next(kit.rglob("feature-passport.v1.schema.json"))
    schema.unlink()
    reject("Missing or changed reviewer resource", copy, pin, kit / reviewer.name)
    schema.write_bytes(b"{}")
    reject("Missing or changed reviewer resource", copy, pin, kit / reviewer.name)

    for name in ["masked/events/event-2.json", "inputs/plan.json",
                 "bound/tests.xml", "filtered/report.json", "correct/request.json"]:
        path = copy / name
        data = path.read_bytes()
        path.unlink()
        reject("file set changed", copy, pin, reviewer)
        path.write_bytes(data)

    # Even with a new file list, a hand-edited report is not a replay.
    path = copy / "masked/use.json"
    path.write_bytes((copy / "correct/use.json").read_bytes())
    manifest = copy / "manifest.json"
    body = trial.read(manifest)
    body["files"] = trial.files(copy)
    manifest.unlink()
    trial.write(manifest, body)
    reject("Different replay report for masked", copy, trial.digest(manifest), reviewer)

    # A journal copied from another operation must fail in the verifier itself.
    shutil.copyfile(copy / "correct/events/event-2.json", copy / "masked/events/event-2.json")
    mixed = subprocess.run([*trial.SANDBOX, reviewer, copy / "inputs", copy / "masked"], capture_output=True)
    trial.require(mixed.returncode != 0 and not mixed.stdout and b"operation_id mismatch" in mixed.stderr,
                  "Crossed operation was not rejected for the expected reason")
    print("Manifest, reviewer, missing-file, substituted-report and crossed-operation controls passed.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", type=Path)
    parser.add_argument("manifest_digest")
    parser.add_argument("trusted_reviewer", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="parcel-replay-") as scratch:
        check(Path(scratch), args.capture.resolve(strict=True), args.manifest_digest,
              args.trusted_reviewer.absolute())
