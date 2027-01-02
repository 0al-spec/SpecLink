"""Parent-side installation and live capture for the isolated Player channel."""

import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
from uuid import uuid4

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PASSPORT = HERE.parent / "PlayerResume/passport.json"
POLICY = HERE / "policy.json"
RESUME_FIXTURE = "Experiments/PlayerResume/Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml"
RESUME_PIN = "sha256:2368547b39286ebc76192e7eb1b3f82c74358ac145f50e72316cf6b8918033bb"
RELEASE = ["-c", "release"]
FLAGS = {"A": RELEASE, "B": [*RELEASE, "-Xswiftc", "-DREGRESS_START"]}
PLAN = [("releaseOnly", "A", True), ("A1", "A", True), ("B-off", "B", False),
        ("B1", "B", True), ("A2", "A", True)]
PLAYER = "PlayerResume"
REPORTER = "delivery-report"
MEDIA = "clip-a"
API_MS = 42_000


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def encode(value):
    return (json.dumps(value, sort_keys=True, allow_nan=False, separators=(",", ":")) + "\n").encode()


def digest(data):
    return "sha256:" + hashlib.sha256(data).hexdigest()


def unique_object(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs), "duplicate JSON key")
    return result


def milliseconds():
    return time.time_ns() // 1_000_000


def check_source(source, *, additional_inputs=()):
    def git(*args):
        return subprocess.check_output(["git", "--no-replace-objects", "-C", ROOT, *args], timeout=30)

    require(re.fullmatch("[0-9a-f]{40}", source) and git("rev-parse", "HEAD").decode().strip() == source,
            "use the full checked-out commit as --source")
    inputs = ["Package.swift", "Sources", "Experiments/TraceAdapter/Package.swift", "Experiments/TraceAdapter/Sources",
              "Experiments/DeliveryLevels/Package.swift", "Experiments/DeliveryLevels/Package.resolved",
              "Experiments/DeliveryLevels/Sources", "Experiments/DeliveryLevels/collect.py",
              "Experiments/DeliveryLevels/pilot.py", "Experiments/DeliveryLevels/policy.json",
              "Experiments/PlayerResume/passport.py", "Experiments/PlayerResume/passport.json",
              "Experiments/PlayerResume/Sources/PlayerResume", "Experiments/PlayerResume/Tests/PlayerResumeTests",
              RESUME_FIXTURE]
    inputs.extend(additional_inputs)
    require(not git("status", "--porcelain", "--untracked-files=all", "--ignored=matching", "--", *inputs),
            "commit the delivery inputs or restore the pinned checkout before collection")
    require(not any((ROOT / path).is_symlink() for path in inputs), "unexpected input link")
    require(digest((ROOT / RESUME_FIXTURE).read_bytes()) == RESUME_PIN, "restore the reviewed resume fixture")
    for filename in ("Player.swift", "Presentation.swift", "Recording.swift"):
        link = HERE / "Sources/PlayerResume" / filename
        reviewed = HERE.parent / "PlayerResume/Sources/PlayerResume" / filename
        require(link.is_symlink() and link.resolve(strict=True) == reviewed and not reviewed.is_symlink(),
                "expected the reviewed PlayerResume source for " + filename)


def build(profile, cache, product, flags):
    profile.mkdir()
    temp = profile / "tmp"
    temp.mkdir()
    env = dict(os.environ, TMPDIR=str(temp), CLANG_MODULE_CACHE_PATH=str(profile / "modules"),
               SWIFTPM_MODULECACHE_OVERRIDE=str(profile / "modules"))
    args = ["swift", "build", "--package-path", HERE, "--scratch-path", profile / "build",
            "--cache-path", cache, "--force-resolved-versions", "--disable-experimental-prebuilts",
            "-j", "3", "--product", product, *flags]
    subprocess.run(args, check=True, stdout=sys.stderr, env=env, timeout=900)
    products = Path(subprocess.check_output([*args, "--show-bin-path"], env=env, timeout=60).decode().strip())
    binary = products / product
    require(binary.is_file() and not binary.is_symlink() and binary.resolve().is_relative_to(profile / "build"),
            "unexpected SwiftPM product")
    installed = profile / product
    shutil.copy(binary, installed)
    require(artifact(installed) == artifact(binary), "artifact changed on installation")
    return installed


def artifact(path):
    require(path.is_file() and not path.is_symlink() and os.access(path, os.X_OK), "expected installed executable")
    return digest(path.read_bytes())


def launch(binary, attempt):
    # One process per attempt. No retained stdout, trace or presentation payload.
    result = subprocess.run([binary], input=encode(attempt), check=True, timeout=45, stdout=subprocess.PIPE)
    return json.loads(result.stdout, object_pairs_hook=unique_object)


def capture(source, installed, feature, passport_digest, policy_digest):
    pins = {key: artifact(installed[key]) for key in FLAGS}
    require(pins["A"] != pins["B"], "A and B must have distinct artifacts")
    builds = [dict(source=source, build=value, configuration=key, flags=FLAGS[key]) for key, value in pins.items()]
    projection = dict(schemaVersion=1, passportDigest=passport_digest, policyDigest=policy_digest,
                      builds=builds, activations=[])
    history = projection["activations"]
    rollout = str(uuid4())
    for name, key, enabled in PLAN:
        program = installed[key]
        installed_digest = artifact(program)
        require(installed_digest == pins[key], "wrong installed binary")
        scope = dict(environment="isolated", channel="pilot", audience="local", flag="resume",
                     feature=feature["feature_id"], version=feature["version"], activation=str(uuid4()),
                     rollout=rollout, enabled=enabled, source=source, build=pins[key], configuration=key)
        # No prior player time in a newly launched process. Record the API expectation before starting it.
        attempt = dict(scope=scope, media=MEDIA, apiMS=API_MS, mode="normal")
        if history:
            time.sleep(0.002)  # Close a half-open interval strictly after its last witness.
        start = milliseconds()
        if history:
            require(start > history[-1]["start"], "non-monotonic installation clock")
            history[-1]["end"] = start
        release = dict(scope=scope, at=start, installed=installed_digest, transformation="none")
        row = dict(scope=scope, start=start, attempt=attempt, release=release)
        history.append(row)
        if name == "releaseOnly":
            continue
        run = launch(program, attempt)
        finished = milliseconds()
        require(artifact(program) == pins[key] and run["scope"] == scope, "installation or launch scope changed")
        require(all(start <= obs["at"] <= finished for obs in run["observations"]), "foreign launch interval")
        row["run"] = run
    return projection
