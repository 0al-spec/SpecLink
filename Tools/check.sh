#!/bin/sh
# Local CI example, one fresh directory for every attempt. No uploads.
set -eu
cd "$(dirname "$0")/.."
mkdir -p .evidence
out="$(mktemp -d .evidence/run.XXXXXXXX)"
echo "Run directory: $out"
capture_inputs() {
    shasum -a 256 Package.swift Package.resolved Dependencies/SpecificationCore/Package.swift \
        Dependencies/FeaturePassport/Package.swift Examples/Route/*.json \
        Examples/Route/Workspace/specgraph.project.yaml Examples/Route/Workspace/specs/nodes/*.yaml \
        Catalog.json Sources/*/*.swift Tests/*/*.swift Plugins/*/*.swift Tools/check.sh
}
capture_inputs > "$out/inputs.sha256"
cp Catalog.json "$out/catalog.json"
swift --version > "$out/toolchain.txt" 2>&1
build_product() {
    swift build --product "$1" --disable-experimental-prebuilts -j 4 >> "$out/build.log" 2>&1 || {
        tail -35 "$out/build.log" >&2
        exit 1
    }
}
build_product spec-catalog
bin="$(swift build --show-bin-path)"
"$bin/spec-catalog" verify Examples/Route/Workspace Examples/Route/passport.json \
    Examples/Route/mapping.json "$out/catalog.json"
build_product route-demo
build_product spec-index
digest() { shasum -a 256 "$bin/route-demo" | awk '{print $1}'; }
digest > "$out/route-demo.sha256"
rc=0
swift test --disable-experimental-prebuilts --disable-xctest -j 4 --xunit-output "$out/tests.xml" "$@" > "$out/tests.log" 2>&1 || rc=$?
if [ ! -s "$out/tests.xml" ]; then
    tail -35 "$out/tests.log" >&2
    exit 1
fi
capture_inputs > "$out/after.sha256"
cmp "$out/inputs.sha256" "$out/after.sha256" || { echo "Inputs changed during run" >&2; exit 1; }
test "$(digest)" = "$(cat "$out/route-demo.sha256")" || { echo "Demo binary changed during run" >&2; exit 1; }
"$bin/route-demo" --entries-only > "$out/hits.jsonl"
"$bin/spec-index" --xunit "$out/tests.xml" --entries "$out/hits.jsonl" "$out/catalog.json" \
    Sources/RouteExample/RouteExample.swift Tests/RouteTests/RouteTests.swift > "$out/report.json"
"$bin/spec-index" --passport "$out/catalog.json" "$out/report.json" \
    Examples/Route/passport.json \
    "$out/observation.json" > "$out/evaluation.json"
(cd "$out" && shasum -a 256 evaluation.json observation.json catalog.json route-demo.sha256 inputs.sha256 tests.xml hits.jsonl report.json toolchain.txt > files.sha256)
"$bin/spec-index" --find "$out/report.json" deterministic-selection
echo "Report: $out/report.json"
if [ "$rc" -ne 0 ]; then tail -35 "$out/tests.log" >&2; fi
exit "$rc"
