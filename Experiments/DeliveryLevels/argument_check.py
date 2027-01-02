"""Fresh, build-scoped play input tests. Replay only the externally pinned result."""

import json
from pathlib import Path
import subprocess
from uuid import UUID, uuid4

from collect import API_MS, MEDIA, PLAYER, artifact, digest, encode, require, unique_object
from pilot import POSITION


def _header(projection):
    return dict(schemaVersion=1, test="PlayerResume.verifyResumeArgument", criterion=POSITION,
                projectionDigest=digest(encode(projection)), passportDigest=projection["passportDigest"])


def _invoke(binary, build):
    request = dict(build=build["build"], configuration=build["configuration"],
                   normal=str(uuid4()), control=str(uuid4()))
    require(artifact(binary) == request["build"], "wrong resume test artifact")
    result = subprocess.run([binary, "--verify-resume-argument"], input=encode(request),
                            check=True, capture_output=True, timeout=30)
    require(artifact(binary) == request["build"], "resume binary changed during its test")
    output = json.loads(result.stdout, object_pairs_hook=unique_object)
    for key in ("normal", "control"):
        require(output[key]["session"].lower() == request[key], "foreign resume test invocation")
    return output


def collect_arguments(projection, scratch):
    """Run each installed product once, including the zero-substitution control."""
    captures = []
    for build in projection["builds"]:
        key = build["configuration"]
        require(key in ("A", "B"), "expected a selected A or B artifact")
        binary = Path(scratch) / key / PLAYER
        require(not binary.parent.is_symlink(), "select the installed PlayerResume artifact")
        result = _invoke(binary, build)
        captures.append(dict(result, source=build["source"], flags=build["flags"], status="passed"))
    return verify_arguments(projection, dict(_header(projection), captures=captures))


def verify_arguments(projection, arguments):
    """Accept only direct test witnesses scoped to the independently reviewed projection."""
    used = {row["run"][key].lower() for row in projection["activations"] if "run" in row
            for key in ("session", "operation")}

    for row in projection["activations"]:
        used.update(row["scope"][key].lower() for key in ("rollout", "activation"))

    def fresh(value):
        require(isinstance(value, str), "expected a resume test UUID")
        identifier = UUID(value)
        require(identifier.version == 4 and str(identifier) == value.lower() and value.lower() not in used,
                "foreign or repeated resume test identity")
        used.add(value.lower())
        return value

    builds = projection["builds"]
    require(isinstance(arguments, dict), "expected a resume test report")
    captures = arguments.get("captures")
    require(isinstance(captures, list) and len(captures) == len(builds) == 2, "expected one test per installed build")
    checked = []
    for build, result in zip(builds, captures):
        require(isinstance(result, dict), "expected a resume test capture")

        def trial(row, expected):
            require(isinstance(row, dict), "expected both positive and negative trials")
            return dict(session=fresh(row.get("session")), operation=fresh(row.get("operation")), source="api",
                        media=MEDIA, apiMS=API_MS, calls=1, inputMS=expected)

        checked.append(dict(build, normal=trial(result.get("normal"), API_MS),
                            control=trial(result.get("control"), 0), status="passed"))
    expected = dict(_header(projection), captures=checked)
    require(encode(arguments) == encode(expected), "crossed build, stale projection or invalid resume argument check")
    return expected
