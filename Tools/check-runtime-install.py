"""Install one pinned product in two independent SwiftPM projects. No host preparation."""

import argparse
import json
import os
from pathlib import Path
from urllib.parse import unquote, urlparse
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Examples/RuntimeClient"
UPSTREAM = "https://github.com/0al-spec/SpecLink.git"


def environment(root: Path) -> dict[str, str]:
    env = dict(os.environ)
    for name in ("HOME", "TMPDIR", "XDG_CACHE_HOME", "XDG_CONFIG_HOME", "CLANG_MODULE_CACHE_PATH",
                 "SWIFT_MODULECACHE_PATH", "SWIFTPM_BUILD", "SWIFTPM_CACHE"):
        directory = root / name.lower()
        directory.mkdir()
        env[name] = str(directory)
    env.update(CFFIXED_USER_HOME=env["HOME"], GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
               GIT_TERMINAL_PROMPT="0")
    return env


def trial(root: Path, url: str, revision: str, swift: str) -> dict:
    root.mkdir(mode=0o700)
    env = environment(root)
    app = root / "Client"
    target = app / "Sources/RuntimeClient"
    target.mkdir(parents=True)
    template = (SOURCE / "Package.swift.in").read_text()
    (app / "Package.swift").write_text(template.replace("@URL@", json.dumps(url))
                                      .replace("@REVISION@", json.dumps(revision)))
    shutil.copyfile(SOURCE / "Run.swift", target / "Run.swift")

    def run(*command: str) -> str:
        return subprocess.run(command, cwd=app, env=env, check=True, stdout=subprocess.PIPE,
                              text=True).stdout

    def spm(action: str, *args: str) -> str:
        return run(swift, action, "--scratch-path", env["SWIFTPM_BUILD"], "--cache-path",
                   env["SWIFTPM_CACHE"], "--config-path", str(root / "config"), "--security-path",
                   str(root / "security"), "--manifest-cache", "none", "--disable-dependency-cache", *args)

    version = run(swift, "--version")
    (root / "swift.txt").write_text(version)
    (root / "build.log").write_text(spm("build", "-j", "4"))
    lock = (app / "Package.resolved").read_bytes()
    pins = json.loads(lock)["pins"]
    local = url.startswith("file:")
    location = unquote(urlparse(url).path) if local else url
    kind = "localSourceControl" if local else "remoteSourceControl"
    if (len(pins) != 1 or pins[0]["identity"] != "speclink" or pins[0]["kind"] != kind
            or pins[0]["location"] != location or pins[0]["state"]["revision"] != revision):
        raise RuntimeError("Expected exactly the requested SpecLink Git revision")
    graph = spm("package", "--force-resolved-versions", "show-dependencies", "--format", "json")
    (root / "graph.json").write_text(graph)
    dependencies = json.loads(graph)["dependencies"]
    if len(dependencies) != 1 or dependencies[0]["identity"] != "speclink" or dependencies[0]["dependencies"]:
        raise RuntimeError("The application resolved extra packages")
    checkout = Path(dependencies[0]["path"]).resolve()
    if (not checkout.is_relative_to(Path(env["SWIFTPM_BUILD"])) or (checkout / "Dependencies").exists()
            or run("git", "-C", str(checkout), "rev-parse", "HEAD").strip() != revision):
        raise RuntimeError("Unexpected dependency checkout or prepared sources")
    manifest = spm("package", "--package-path", str(checkout), "dump-package")
    (root / "runtime.json").write_text(manifest)
    runtime = json.loads(manifest)
    if (runtime["dependencies"] or [p["name"] for p in runtime["products"]] != ["SpecLinkRuntime"]
            or [t["name"] for t in runtime["targets"]] != ["SpecLinkRuntime"]
            or runtime["targets"][0]["dependencies"]):
        raise RuntimeError("The selected runtime manifest includes other products or dependencies")
    binary = str(Path(spm("build", "--show-bin-path").strip()) / "RuntimeClient")
    first = run(binary)
    env.update(GIT_ALLOW_PROTOCOL="", GIT_TERMINAL_PROMPT="0")
    # Force a client recompile while keeping the resolved dependency checkout.
    with (target / "Run.swift").open("a") as source:
        source.write("\n// Recompile this client with Git transports disabled.\n")
    (root / "repeat.log").write_text(spm("build", "--force-resolved-versions", "-j", "4"))
    sandbox = ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)"] \
        if sys.platform == "darwin" and Path("/usr/bin/sandbox-exec").is_file() else []
    second = run(*sandbox, binary)
    if first != "off=42 on=42 linked=3\n" or second != first or (app / "Package.resolved").read_bytes() != lock:
        raise RuntimeError("Result, observation chain or resolution changed on replay")
    return {"revision": revision, "swift": version.strip(), "product": "SpecLinkRuntime",
            "dependencies": ["speclink"], "transitive": [], "first": first.strip(),
            "replay": second.strip(), "rebuild_git_disabled": True, "replay_network_denied": bool(sandbox)}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    parser.add_argument("new_directory", type=Path)
    parser.add_argument("--local", action="store_true", help="Use a bare Git mirror of this checkout")
    parser.add_argument("--swift", default="swift")
    args = parser.parse_args()
    if not re.fullmatch("[0-9a-f]{40}", args.revision):
        parser.error("Supply a full Git revision")
    root = args.new_directory.resolve()
    root.mkdir(mode=0o700)
    url = UPSTREAM
    if args.local:
        mirror = root / "SpecLink.git"
        subprocess.run(["git", "clone", "--bare", "--no-local", str(ROOT), str(mirror)], check=True)
        url = mirror.as_uri()
    first, second = (trial(root / name, url, args.revision, args.swift) for name in ("one", "two"))
    if first != second:
        raise RuntimeError("The second clean client did not reproduce the first")
    report = json.dumps({"source": "local_git" if args.local else "github", "clients": 2, **first}, indent=2)
    (root / "report.json").write_text(report + "\n")
    print(report)


if __name__ == "__main__":
    main()
