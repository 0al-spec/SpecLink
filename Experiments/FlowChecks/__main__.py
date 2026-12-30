"""Run the selected @SpecObject flow or fresh, independent comparison clients."""

import argparse
import os
from pathlib import Path

from Examples.BoundDispatch import trial

from . import dispatch
from .controls import rejects_swaps
from .harness import ROOT, build_tools, call, flags, require
from .oracle import Matrix


def parcels(work, swift, binary, suite):
    variants = {"implements", "scope", "indexed", "observed", "declared/full", "declared/without-consumer",
                "declared/without-output", "declared/lean", "declared/scope"}
    if suite == "primary":
        variants = {"implements"}
    elif suite == "observed":
        variants = {"indexed", "observed"}
    elif suite == "declared":
        variants = {"indexed", *(v for v in variants if v.startswith("declared/"))}
    matrix = Matrix(work, variants)
    if suite in ("all", "primary", "dispatch"):
        from ..SpecObjectFlow import check as owner

        app = owner.run(work / "implements", swift, binary)
        matrix.record("implements", app)
        if suite != "primary":
            scoped = owner.run(work / "scope", swift, binary, scope=True)
            matrix.record("scope", scoped)
        owner.controls(app, swift, binary)
        call(app, *swift, "--product", "ParcelKit")

    if suite != "primary":
        baseline = work / "indexed"
        baseline.mkdir()
        (baseline / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)

        def compare(app, tools):
            dispatch.capture(app, tools)
            matrix.record("indexed", app)

        trial.check(baseline, swift, binary, capture=compare)

    if suite in ("all", "dispatch", "observed"):
        from ..ObservedFlow import check as expression
        expression.check(work / "observed", swift, binary, matrix)

    if suite in ("all", "dispatch", "declared"):
        from ..DeclaredFlow import check as attached
        attached.variants(work / "declared", swift, binary, matrix)

    first, metadata = next(iter(matrix.variants.items()))
    rejects_swaps(work, work / metadata["path"], work / first / "ParcelKit")
    matrix.finish()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path, help="new directory outside the checkout")
    parser.add_argument("--suite", choices=("all", "primary", "dispatch", "observed", "declared", "gate"),
                        default="all", help="default: all, including both Gate matrices")
    parser.add_argument("--build-system", choices=("native",), help="optional macOS SwiftPM backend for Gate")
    parser.add_argument("--scratch-path", type=Path, help="new SwiftPM scratch root (default: WORK/swiftpm)")
    parser.add_argument("--cache-path", type=Path, help="dependency download cache (default: WORK/cache)")
    args = parser.parse_args()
    work = args.work.resolve()
    scratch = (args.scratch_path or work / "swiftpm").resolve()
    cache = (args.cache_path or work / "cache").resolve()
    require(not any(p.is_relative_to(ROOT) for p in (work, scratch, cache)), "Choose paths outside the repository")
    require(not work.exists() and not scratch.exists(), "Choose fresh work and scratch roots")
    require(not work.is_relative_to(scratch) and not work.is_relative_to(cache)
            and not scratch.is_relative_to(cache) and not cache.is_relative_to(scratch), "Overlapping build roots")
    work.mkdir(parents=True)
    scratch.mkdir(parents=True)
    cache.mkdir(parents=True, exist_ok=True)
    for name in ("dispatch", "gate"):
        if name == "gate" and args.suite not in ("gate", "all"):
            continue
        if name == "dispatch" and args.suite == "gate":
            continue
        area = work / name
        tmp = area / "tmp"
        tmp.mkdir(parents=True)
        os.environ.update(TMPDIR=str(tmp), SWIFTPM_MODULECACHE_OVERRIDE=str(tmp / "modules"),
                          CLANG_MODULE_CACHE_PATH=str(tmp / "modules"))
        options = flags(scratch / name, cache)
        if args.build_system and name == "gate":
            options.extend(["--build-system", args.build_system])
        swift = ["swift", "build", *options]
        tools = build_tools(area, swift)
        if name == "dispatch":
            parcels(area, swift, tools, args.suite)
        else:
            from ..TicketGate.check import check
            from ..TicketGate.check_use import check_use
            check(area / "roles", options, tools)
            check_use(area / "use", options, tools)
    print("Verified", args.suite, "in", work, flush=True)


if __name__ == "__main__":
    main()
