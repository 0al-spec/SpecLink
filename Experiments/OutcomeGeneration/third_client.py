"""Build a one-profile printer fixture with the unchanged generator and evaluator."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from pilot import digest, read, require

HERE = Path(__file__).resolve().parent
PROOF = HERE / "Proof"
REPO = HERE.parents[1]
PASSED = "MET WRONG LOSS REPEAT"


def stage(root):
    package = root / "Experiments" / HERE.name
    shutil.copytree(PROOF / "Sources", package / "Sources")
    for path in ("Package.swift", "Package.resolved", "Sources/Demo/Support.swift"):
        shutil.copyfile(HERE / path, package / path)
    for tree in ("Plugins", "Sources/OutcomeGenerator"):
        shutil.copytree(HERE / tree, package / tree)
    for name in ("bindings.json", "contracts.json"):
        shutil.copyfile(PROOF / name, package / name)
    shutil.copytree(PROOF / "Printer", package.parent / "Printer")
    (root / "Developer").symlink_to(REPO / "Developer", target_is_directory=True)
    return package


def reject_wrong_reply(package, command, scratch):
    # Alter just the raw operation in the disposable tree. Its Bool is valid Swift
    # on its own, but cannot satisfy the generated PrintDevice.Reply connection.
    adapter = package / "Sources/Demo/Printer.swift"
    source = adapter.read_bytes()
    good = b"throws -> PrintReceipt {\n        try deps.device.perform(request)"
    bad = b"throws -> Bool {\n        try deps.device.perform(request) == .queued(request.ink)"
    require(source.count(good) == 1, "expected a single raw printer operation")
    try:
        adapter.write_bytes(source.replace(good, bad))
        result = subprocess.run([*command, "--target", "Admission"], cwd=scratch,
                                capture_output=True, text=True, timeout=1800)
        output = result.stdout + "\n" + result.stderr
        errors = list(dict.fromkeys(line.strip() for line in output.splitlines()
                                   if ": error:" in line or line.startswith("error:")))
        mismatch = re.compile(r"Outcome\.generated\.swift:\d+:\d+: error: cannot convert "
                              r".*\bBool\b.* to .*\b(?:PrintReceipt|PrintDevice\.Reply)\b")
        generated = [line for line in errors if "Outcome.generated.swift:" in line]
        diagnostics = "\n".join(dict.fromkeys([*generated, *errors])) or output[-2000:]
        require(result.returncode > 0 and any(mismatch.search(line) for line in generated),
                f"expected generated reply mismatch (exit {result.returncode}):\n{diagnostics}")
    finally:
        adapter.write_bytes(source)


def check(work, scratch, cache):
    work, scratch, cache = (item.resolve() for item in (work, scratch, cache))
    paths = [REPO, work, scratch, cache]
    for index, path in enumerate(paths):
        for other in paths[:index]:
            require(not path.is_relative_to(other) and not other.is_relative_to(path), "overlapping printer paths")
    work.mkdir(mode=0o700)
    scratch.mkdir(mode=0o700)
    package = stage(scratch / "stage")
    passport = "sha256:" + digest(PROOF / "Printer/passport.json")
    require(read(PROOF / "bindings.json")[0]["passportDigest"] == passport, "printer passport drift")
    command = ["swift", "build", "--package-path", package, "--scratch-path", scratch / "build",
               "--cache-path", cache, "--disable-experimental-prebuilts",
               "--force-resolved-versions", "-j", "4"]
    reject_wrong_reply(package, command, scratch)
    subprocess.run([*command, "--product", "OutcomeDemo"], cwd=scratch, timeout=1800, check=True, stdout=sys.stderr)
    path = subprocess.check_output([*command, "--show-bin-path"], cwd=scratch, text=True, timeout=60).strip()
    products = Path(path).resolve(strict=True)
    program = products / "OutcomeDemo"
    require(path and products.is_relative_to(scratch / "build") and program.is_file()
            and not program.is_symlink() and os.access(program, os.X_OK), "missing or external printer client")
    lock = HERE / "Package.resolved"
    require((package / lock.name).read_bytes() == lock.read_bytes(), "printer lock changed")
    output = subprocess.check_output([program], cwd=work, text=True, timeout=30)
    criterion = "print-first-sheet"
    require(output == f"{criterion} {passport}\n{PASSED}\n", "wrong printer criterion, digest or matrix")
    return dict(product="Admission", criterion=criterion, passport=passport, lock=digest(lock),
                executable=digest(program), passed=PASSED.split(), wrongReplyRejected=True)
