"""Build the printer alone and with the other two adapters, sharing the unmodified evaluator."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from pilot import digest, read, require, write

HERE = Path(__file__).resolve().parent
PROOF = HERE / "Proof"
REPO = HERE.parents[1]
PASSED = "MET WRONG LOSS REPEAT"


def stage(root, *, combined=False, custom=False):
    package = root / "Experiments" / HERE.name
    demo = package / "Sources/Demo"
    shutil.copytree(PROOF / "Sources/Demo", demo)
    if combined:
        shutil.copytree(HERE / "Sources/Demo", demo, dirs_exist_ok=True)
        (package / "Sources/Driver").mkdir()
        shutil.copyfile(PROOF / "Combined.swift", package / "Sources/Driver/Combined.swift")
        contracts = read(HERE / "contracts.json") + read(PROOF / "contracts.json")
        bindings = read(HERE / "bindings.json") + read(PROOF / "bindings.json")
        write(package / "contracts.json", contracts)
        write(package / "bindings.json", bindings[::-1])
        for profile in ("TicketGate", "PlayerResume"):
            target = package.parent / profile
            target.mkdir()
            shutil.copyfile(HERE.parent / profile / "passport.json", target / "passport.json")
    else:
        shutil.copyfile(HERE / "Sources/Demo/Support.swift", demo / "Support.swift")
        shutil.copyfile(PROOF / "bindings.json", package / "bindings.json")
        if custom:
            printer, = read(PROOF / "contracts.json")
            write(package / "contracts.json", [dict(printer, command="custom")])
            shutil.copyfile(PROOF / "Custom/PrintCommand.swift", demo / "PrintCommand.swift")
            (package / "Sources/Driver").mkdir()
            shutil.copyfile(PROOF / "Custom/Client.swift", package / "Sources/Driver/Client.swift")
        else:
            shutil.copytree(PROOF / "Sources/Driver", package / "Sources/Driver")
            shutil.copyfile(PROOF / "contracts.json", package / "contracts.json")
    for path in ("Package.swift", "Package.resolved"):
        shutil.copyfile(HERE / path, package / path)
    for tree in ("Plugins", "Sources/OutcomeGenerator"):
        shutil.copytree(HERE / tree, package / tree)
    shutil.copytree(PROOF / "Printer", package.parent / "Printer")
    (root / "Developer").symlink_to(REPO / "Developer", target_is_directory=True)
    return package


def reject_projection(command, scratch, label, expected):
    result = subprocess.run([*command, "--target", "Admission"], cwd=scratch,
                            capture_output=True, text=True, timeout=1800)
    output = result.stdout + "\n" + result.stderr
    errors = list(dict.fromkeys(line.strip() for line in output.splitlines()
                               if ": error:" in line or line.startswith("error:")))
    diagnostic = re.compile(r"Outcome\.generated\.swift:\d+:\d+: error: " + expected)
    # Parallel frontends can repeat a diagnostic. Reject any unrelated source error.
    source_errors = [line for line in errors if re.search(r"\.swift:\d+:\d+: error:", line)]
    detail = "\n".join(errors) or output[-2000:]
    require(result.returncode > 0 and source_errors and all(diagnostic.search(line) for line in source_errors),
            f"expected generated {label} mismatch (exit {result.returncode}):\n{detail}")


def build_client(package, command, scratch):
    subprocess.run([*command, "--product", "OutcomeDemo"], cwd=scratch, timeout=1800, check=True, stdout=sys.stderr)
    path = subprocess.check_output([*command, "--show-bin-path"], cwd=scratch, text=True, timeout=60).strip()
    products = Path(path).resolve(strict=True)
    program = products / "OutcomeDemo"
    require(path and products.is_relative_to(scratch / "build") and program.is_file()
            and not program.is_symlink() and os.access(program, os.X_OK), "missing or external printer client")
    require((package / "Package.resolved").read_bytes() == (HERE / "Package.resolved").read_bytes(),
            "printer lock changed")
    return program


def controls(package, command, scratch, work):
    adapter = package / "Sources/Demo/PrintCommand.swift"
    source = adapter.read_text()
    good = "return try deps.device.perform(replacement)"
    marker = "@SpecObject(PrintDelivery.perform)\nstruct PrintCommand {"
    plain = """struct PrintCommand {
    let deps: PrintDelivery.PerformDependencies
    init(_ deps: PrintDelivery.PerformDependencies) { self.deps = deps }"""
    reply = "throws -> PrintReceipt"
    require(source.count(good) == source.count(marker) == source.count(reply) == 1,
            "expected a single custom printer operation")
    try:
        # A valid Bool operation cannot satisfy the typed receipt connection.
        adapter.write_text(source.replace(reply, "throws -> Bool").replace(good, good + " == .queued(replacement.ink)"))
        reject_projection(command, scratch, "reply", r"cannot convert .*\bBool\b.* to .*\b(?:PrintReceipt|PrintDevice\.Reply)\b")

        # A lookalike initializer alone does not provide the macro's associated name.
        adapter.write_text(source.replace(marker, plain))
        reject_projection(command, scratch, "dependencies",
                          r"'Dependencies' is not a member type of (?:struct )?'(?:Admission\.)?PrintCommand'")

        # A handwritten alias restores type compatibility. The manual hit still lacks source.
        manual = plain + "\n    typealias Dependencies = PrintDelivery.PerformDependencies"
        invoke = "SpecRuntime.enter(PrintDelivery.perform)\n        " + good
        adapter.write_text(source.replace(marker, manual).replace(good, invoke))
        program = build_client(package, command, scratch)
        output = subprocess.check_output([program], cwd=work, text=True, timeout=30)
        require(output == "PrintClient rejected: invalidEntry\n", "accepted a source-less manual entry: " + output)
    finally:
        adapter.write_text(source)


def build_command(package, scratch, cache):
    return ["swift", "build", "--package-path", package, "--scratch-path", scratch / "build",
            "--cache-path", cache, "--disable-experimental-prebuilts",
            "--force-resolved-versions", "-j", "4"]


def check(work, scratch, cache):
    work, scratch, cache = (item.resolve() for item in (work, scratch, cache))
    paths = [REPO, work, scratch, cache]
    for index, path in enumerate(paths):
        for other in paths[:index]:
            require(not path.is_relative_to(other) and not other.is_relative_to(path), "overlapping printer paths")
    work.mkdir(mode=0o700)
    scratch.mkdir(mode=0o700)
    package = stage(scratch / "stage")
    passport_file = package.parent / "Printer/passport.json"
    passport = "sha256:" + digest(passport_file)
    binding, = read(package / "bindings.json")
    require(binding == dict(profile="printer", passportDigest=passport), "printer selection drift")
    profile, = read(package / "contracts.json")
    require(profile["command"] == "forwarded", "printer must use the generated command by default")
    anchor, = read(passport_file)["spec"]["implementation"]["elements"][0]["anchors"]
    adapter = digest(package / "Sources/Demo/Printer.swift")
    require(anchor["revision"] == "sha256:" + adapter and anchor["path"] ==
            str((PROOF / "Sources/Demo/Printer.swift").relative_to(REPO)), "printer adapter drift")
    command = build_command(package, scratch, cache)
    program = build_client(package, command, scratch)
    lock = HERE / "Package.resolved"
    output = subprocess.check_output([program], cwd=work, text=True, timeout=30)
    criterion = "print-first-sheet"
    require(output == f"{criterion} {passport}\n{PASSED}\n", "wrong printer criterion, digest or matrix")
    executable = digest(program)

    # The same target and adapter, with the queue input changed inside a custom command.
    custom = scratch / "custom"
    custom.mkdir(mode=0o700)
    manual = stage(custom / "stage", custom=True)
    manual_command = build_command(manual, custom, cache)
    controls(manual, manual_command, custom, work)
    require(digest(manual / "Sources/Demo/PrintCommand.swift") == digest(PROOF / "Custom/PrintCommand.swift")
            and digest(manual / "Sources/Demo/Printer.swift") == adapter, "custom operation not restored")
    legacy = build_client(manual, manual_command, custom)
    reply = subprocess.check_output([legacy], cwd=work, text=True, timeout=30)
    require(reply == f"{criterion} {passport}\nCUSTOM cyan -> magenta: wrongInk\n",
            "expected custom ink substitution and a typed violation")

    # A separate product exercises three generated members in a single imported module.
    combined = scratch / "combined"
    combined.mkdir(mode=0o700)
    shared = stage(combined / "stage", combined=True)
    client = build_client(shared, build_command(shared, combined, cache), combined)
    summary = subprocess.check_output([client], cwd=work, timeout=30)
    require(summary == b"TRIPLE 3 accepted commands, 3 violations: blocked position wrongInk\n",
            "wrong cross-domain results")
    require(len({executable, digest(legacy), digest(client)}) == 3, "printer clients reused a binary")
    return dict(product="Admission", criterion=criterion, passport=passport, lock=digest(lock),
                executable=executable, custom=digest(legacy), customExecuted=True,
                combined=digest(client), violations=summary.decode().split()[-3:],
                passed=PASSED.split(), adapter=adapter, wrongReplyRejected=True,
                missingDependenciesRejected=True, sourceLessRejected=True)
