"""Build an ordinary external Admission client once, then probe its module with swiftc."""
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "PlayerResume"))
from pilot import POSITION, digest, read, require

HERE = Path(__file__).resolve().parent
CLIENT = HERE / "Consumer"
REPO = HERE.parents[1]
PASSED = "CALL REPEAT PROVIDER JAM RELOCK EARLY LOSS OFF INVALID TRANSFER REPLY"


PLAYBACK = "RESUME REPEAT SOURCE ZERO LIMIT REGRESSION TRANSFER MEDIA REPLY LOSS OFF INVALID"


def hidden(name):
    return rf"cannot find '{name}' in scope|'{name}' is inaccessible due to '(?:private|internal|package)' protection level"


DENIED = {
    "PlayCommand": hidden("Resume"),
    "PlaybackDevice": hidden("VideoDevice"),
    "CallerJournal": hidden("VideoJournal"),
    "RawRequest": hidden("VideoRequest"),
    "ResumeBinding": hidden("ResumePosition"),
    "PlayerSetup": hidden("prepare") + "|value of type 'Player' has no member 'prepare'",
    "PlayerValue": "cannot convert value of type '(?:PlaybackReport|Player.Output)'(?: \\(aka 'PlaybackReport'\\))? to specified type 'Bool'",
    "PlaybackReportInput": "'PlaybackReport' (?:initializer is inaccessible|cannot be constructed because it has no accessible initializers)",
    "CallerObservations": "'PlaybackReading' (?:initializer is inaccessible|cannot be constructed because it has no accessible initializers)",
    "SuppliedTarget": "extra argument 'expectedMS' in call",
    "RawCommand": hidden("AdmitCommand"),
    "Device": hidden("TicketDevice"),
    "Generated": hidden("GateBinding"),
    "Dependencies": hidden("GateBinding"),
    "Entry": hidden("OutcomeEntry"),
    "Evaluator": hidden("evaluateOutcome"),
    "ProviderState": hidden("configuration"),
    "SuppliedScope": "extra argument 'scope' in call",
    "Report": "'AdmitReport' (?:initializer is inaccessible|cannot be constructed because it has no accessible initializers)",
    "Boolean": "cannot convert value of type '(?:AdmitReport|AdmitAction.Output)'(?: \\(aka 'AdmitReport'\\))? to specified type 'Bool'",
}

# Protect the callable surface even when a new name isn't in the diagnostic fixtures.
PUBLIC_ENTRIES = [
    "swift.init AdmitAction.init(_:)",
    "swift.init PlaybackSource.init(rawValue:)",
    "swift.init Player.init(apiMS:media:history:mode:)",
    "swift.init TicketRequest.init(presentedAt:)",
    "swift.init VideoReason.init(rawValue:)",
    "swift.method AdmitAction.callAsFunction(_:)",
    "swift.method Player.resume()",
    "swift.var Admit",
]


PUBLIC_ALIASES = {"AdmitAction.Input": "TicketRequest", "AdmitAction.Output": "AdmitReport",
                  "AdmissionError": "OutcomeError", "PlaybackError": "OutcomeError", "Player.Output": "PlaybackReport"}
DATA = {"TicketRequest", "TicketReading", "AdmitReport", "PlaybackReading", "PlaybackReport"}


def audit_graph(directory):
    path = directory / "Admission.symbols.json"
    require(list(directory.glob("*.json")) == [path] and not path.is_symlink(),
            "expected a single Admission graph without external extensions")
    graph = read(path)
    require(graph["module"]["name"] == "Admission" and isinstance(graph["symbols"], list),
            "invalid Admission symbol graph")
    entries, aliases = [], {}
    owners = {row["owner"] for row in read(HERE / "contracts.json")}
    for symbol in graph["symbols"]:
        kind, parts = symbol["kind"]["identifier"], symbol["pathComponents"]
        require(symbol["accessLevel"] == "public" and parts, "unexpected Admission symbol")
        require(parts[0] not in owners, f"raw command exposed by Admission: {parts[0]}")
        if kind == "swift.typealias":
            name = ".".join(parts)
            target = "".join(part["spelling"] for part in symbol["declarationFragments"]).split("=", 1)[-1].strip()
            require(name not in aliases and PUBLIC_ALIASES.get(name) == target, f"unexpected public alias {name}")
            aliases[name] = target
            continue
        if kind in ("swift.struct", "swift.enum", "swift.enum.case"):
            continue
        if kind == "swift.property" and parts[0] in DATA:
            continue
        entries.append(f"{kind} {'.'.join(parts)}")
    # Keep duplicate paths: two callAsFunction(_:) overloads must fail even with identical labels.
    entries.sort()
    require(entries == PUBLIC_ENTRIES, f"unexpected Admission public entry points: {entries}")
    require(aliases == PUBLIC_ALIASES, f"missing public aliases: {aliases}")
    return entries, aliases


def public_api(products, scratch):
    directory = scratch / "public-api"
    directory.mkdir()
    sdk = subprocess.check_output(["xcrun", "--show-sdk-path"], cwd=scratch, text=True, timeout=30).strip()
    require(sdk, "missing macOS SDK")
    subprocess.run(["xcrun", "swift-symbolgraph-extract", "-module-name", "Admission",
                    "-target", platform.machine() + "-apple-macosx15.0", "-sdk", sdk,
                    "-I", products, "-I", products / "Modules", "-module-cache-path", scratch / "modules",
                    "-output-dir", directory, "-minimum-access-level", "public", "-skip-synthesized-members"],
                   cwd=scratch, env=dict(os.environ, TMPDIR=str(scratch)), check=True, timeout=90, stdout=sys.stderr)
    return audit_graph(directory)


def stage(root):
    # Keep the same relative package layout. SwiftPM only gets a disposable root and a frozen lock.
    host = root / "Experiments" / HERE.name
    for file in ("Package.swift", "bindings.json", "contracts.json", "Consumer/Package.swift", "Consumer/Package.resolved",
                 "../PlayerResume/passport.json", "../TicketGate/passport.json"):
        (host / file).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(HERE / file, host / file)
    for tree in ("Sources", "Plugins", "Consumer/Sources", "Consumer/Negative"):
        shutil.copytree(HERE / tree, host / tree)
    (root / "Developer").symlink_to(REPO / "Developer", target_is_directory=True)
    return host / "Consumer"


def access_checks(package, products, scratch):
    # SwiftPM's native and SwiftBuild backends expose their .swiftmodule files in either search path.
    compiler = ["swiftc", "-typecheck", "-parse-as-library", "-swift-version", "6",
                "-I", products, "-I", products / "Modules", "-module-cache-path", scratch / "modules"]
    if sys.platform == "darwin":
        compiler += ["-target", platform.machine() + "-apple-macosx15.0"]
    # Type-check the working client with the very same flags before accepting a single rejection.
    positive = sorted((package / "Sources/Consumer").glob("*.swift"))
    require(positive and all(file.read_text().splitlines()[0] == "import Admission" for file in positive),
            "missing public client")
    subprocess.run([*compiler, *positive], cwd=scratch, check=True, timeout=90)
    negatives = package / "Negative"
    require({path.stem for path in negatives.glob("*.swift")} == DENIED.keys(), "negative fixture inventory")
    # A renamed owner must not turn the raw-command refusal into a test of an obsolete name.
    policy = {row["profile"]: row for row in read(package.parent / "contracts.json")}
    for profile, name in (("gate", "RawCommand"), ("resume", "PlayCommand")):
        row = policy[profile]
        site = (negatives / (name + ".swift")).read_text().splitlines()[4].strip()
        require(row["command"] == "forwarded" and site == f"let _ = {row['owner']}.self"
                and DENIED[name] == hidden(row["owner"]), "stale raw command fixture: " + name)
    diagnostics = {}
    for name, expected in DENIED.items():
        path = negatives / (name + ".swift")
        result = subprocess.run([*compiler, path], cwd=scratch, capture_output=True, text=True, timeout=60)
        errors = [line for line in result.stderr.splitlines() if ": error: " in line]
        require(result.returncode == 1 and len(errors) == 1
                and re.search(rf"{name}\.swift:5:\d+: error: (?:{expected})", errors[0]),
                f"{name}: wrong public boundary or diagnostic: {result.stderr[-1500:]}")
        diagnostics[name] = errors[0].split(": error: ", 1)[1]
    return diagnostics


def check(work, scratch, cache):
    work, scratch, cache = (item.resolve() for item in (work, scratch, cache))
    paths = [REPO, work, scratch, cache]
    for index, path in enumerate(paths):
        for other in paths[:index]:
            require(not path.is_relative_to(other) and not other.is_relative_to(path), "overlapping consumer paths")
    work.mkdir(mode=0o700)
    scratch.mkdir(mode=0o700)
    package = stage(scratch / "stage")
    lock = CLIENT / "Package.resolved"
    require(read(lock)["pins"] == read(HERE / "Package.resolved")["pins"], "consumer dependency drift")
    command = ["swift", "build", "--package-path", package, "--scratch-path", scratch / "build",
               "--cache-path", cache, "--disable-experimental-prebuilts",
               "--force-resolved-versions", "-j", "4"]
    subprocess.run(command, cwd=scratch, check=True, stdout=sys.stderr, timeout=1800)
    path = subprocess.check_output([*command, "--show-bin-path"], cwd=scratch, text=True, timeout=60).strip()
    products = Path(path).resolve(strict=True)
    program = products / "Consumer"
    require(path and products.is_relative_to(scratch / "build") and program.is_file()
            and not program.is_symlink() and os.access(program, os.X_OK), "missing or external consumer")
    require((package / "Package.resolved").read_bytes() == lock.read_bytes(), "consumer lock changed")
    output = subprocess.check_output([program], cwd=work, text=True, timeout=30)
    criterion = "ticket-expiry"
    passport = "sha256:" + digest(HERE.parent / "TicketGate/passport.json")
    video = "sha256:" + digest(HERE.parent / "PlayerResume/passport.json")
    playback = dict(criterion=POSITION, passport=video, passed=PLAYBACK.split())
    require(output == f"{criterion} {passport}\n{PASSED}\n{playback['criterion']} {video}\n{PLAYBACK}\n",
            "wrong public criterion, digest or matrix")
    rejected = access_checks(package, products, scratch)
    entries, aliases = public_api(products, scratch)
    return dict(product="Admission", criterion=criterion, passport=passport, lock=digest(lock), executable=digest(program),
                passed=PASSED.split(), playback=playback, rejected=rejected, publicAPI=entries, publicAliases=aliases)
