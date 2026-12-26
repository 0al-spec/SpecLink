#!/bin/sh
# Local CI example, one fresh directory for every attempt. No uploads.
set -eu
cd "$(dirname "$0")/.."
expectation=""
if [ "${1:-}" = --expect-fixture ]; then
    expectation="${2:-}"
    case "$expectation" in
        full|filtered) shift 2 ;;
        *) echo "Expected --expect-fixture full|filtered" >&2; exit 1 ;;
    esac
fi
mkdir -p .evidence
out="$(mktemp -d .evidence/run.XXXXXXXX)"
echo "Run directory: $out"
sh Tools/prepare.sh --verify
swift package --package-path Host describe --type json > "$out/package.json"
capture_inputs() {
    for entry in Sources Tests Plugins Catalog.json; do
        test "$(readlink "Host/$entry")" = "../$entry" || { echo "Unexpected Host/$entry" >&2; exit 1; }
    done
    shasum -a 256 Package.swift Host/Package.swift Host/Package.resolved Dependencies/SpecificationCore/Package.swift \
        Dependencies/FeaturePassport/Package.swift Dependencies/.speclink-604 Examples/Route/*.json \
        Examples/Route/Decision/*.json Examples/Route/Selection/*.json \
        Examples/Route/Observed/*.json Examples/Route/Observed/request.json.in Tools/check-use.sh \
        Examples/Route/Workspace/specgraph.project.yaml Examples/Route/Workspace/specs/nodes/*.yaml \
        Design/DecisionUse/supervisor-passport.json Design/DecisionUse/supervisor-plan.json \
        Examples/RouteContracts/*.json .specgraph-workspace/specgraph.project.yaml \
        .specgraph-workspace/specs/nodes/SPECLINK-SPEC-0026.yaml Sources/RouteContracts/Catalog.json \
        Sources/SpecCatalog/read-native-bdd.py Catalog.json Tools/check.sh Tools/check-contract-*.sh \
        Tools/check-contract-report.py Tools/check-trial.py \
        Examples/RouteObservation/*.json \
        Tools/prepare.sh Patches/*.patch
    if [ "$expectation" = full ]; then
        shasum -a 256 Examples/RouteEffects/*.swift Tools/check-effects.py \
            .specgraph-workspace/specs/nodes/SPECLINK-SPEC-0028.yaml
    fi
    find -L Sources Tests Plugins -type f -name '*.swift' -exec shasum -a 256 {} + > "$out/source-hashes"
    LC_ALL=C sort "$out/source-hashes"
}
capture_inputs > "$out/inputs.sha256"
cp Catalog.json "$out/catalog.json"
swift --version > "$out/toolchain.txt" 2>&1
build_product() {
    swift build --package-path Host --product "$1" --disable-experimental-prebuilts -j 4 >> "$out/build.log" 2>&1 || {
        tail -35 "$out/build.log" >&2
        exit 1
    }
}
build_product spec-catalog
bin="$(swift build --package-path Host --show-bin-path)"
"$bin/spec-catalog" verify Examples/Route/Workspace Examples/Route/passport.json \
    Examples/Route/mapping.json "$out/catalog.json"
build_product route-demo
build_product spec-index
sh Tools/check-contract-index.sh "$bin/spec-index" "$out/catalog.json"
swift build --package-path Host --target RouteContracts --disable-experimental-prebuilts -j 4
sh Tools/check-contract-bindings.sh "$bin" "$out/bindings"
if [ "$expectation" = full ]; then
    python3 -B Tools/check-effects.py "$bin" "$out/effects"
fi
digest() { shasum -a 256 "$bin/route-demo" | awk '{print $1}'; }
digest > "$out/route-demo.sha256"
rc=0
swift test --package-path Host --disable-experimental-prebuilts --disable-xctest -j 4 --xunit-output "$out/tests.xml" "$@" > "$out/tests.log" 2>&1 || rc=$?
if [ ! -s "$out/tests.xml" ]; then
    tail -35 "$out/tests.log" >&2
    exit 1
fi
verify_inputs() {
    sh Tools/prepare.sh --verify
    swift package --package-path Host describe --type json > "$out/after.package.json"
    cmp "$out/package.json" "$out/after.package.json" || { echo "SwiftPM targets changed during run" >&2; exit 1; }
    capture_inputs > "$out/after.sha256"
    cmp "$out/inputs.sha256" "$out/after.sha256" || { echo "Inputs changed during run" >&2; exit 1; }
    test "$(digest)" = "$(cat "$out/route-demo.sha256")" || { echo "Demo binary changed during run" >&2; exit 1; }
}
verify_inputs
"$bin/spec-index" --route-contracts "$out/package.json" "$out/tests.xml" "$out/bindings" > "$out/contracts.json"
if [ -n "$expectation" ]; then
    python3 -B Tools/check-contract-report.py "$bin/spec-index" "$out" "$expectation"
fi
if [ "$expectation" = full ]; then
    python3 -B Tools/check-trial.py "$bin" "$out/trial-controls"
fi
"$bin/route-demo" --entries-only > "$out/hits.jsonl"
"$bin/spec-index" --xunit "$out/tests.xml" --entries "$out/hits.jsonl" \
    --package-description "$out/package.json" "$out/catalog.json" > "$out/report.json"
"$bin/spec-index" --passport "$out/catalog.json" "$out/report.json" \
    Examples/Route/passport.json \
    "$out/observation.json" > "$out/evaluation.json"
# This is a separate synthetic operation. The local macro hit contains no decision.
example=Examples/Route
read_decision() {
    "$bin/spec-index" --decision "$example/Workspace" "$example/passport.json" \
        "$example/mapping.json" "$example/Decision/request.json" "$@"
}
read_decision "$example/Decision/selected.json" > "$out/synthetic-decision.json"
test -s "$out/synthetic-decision.json"
if read_decision > "$out/missing.stdout" 2> "$out/missing.stderr"; then
    echo "Unexpected decision without a probe observation" >&2
    exit 1
fi
test ! -s "$out/missing.stdout"
grep -Fq 'Missing observation for demo.route.entry' "$out/missing.stderr"
# Separately check an application's final choice against a planned, ordered trace.
trace="$example/Selection"
verify_selection() {
    "$bin/spec-index" --verify-selection "$example/Workspace" "$example/passport.json" \
        "$example/mapping.json" "$trace/request.json" "$trace/event-1.json" "$trace/event-2.json" \
        "$trace/event-3.json" "$trace/event-4.json" "$@"
}
verify_selection "$trace/event-5.json" > "$out/synthetic-selection.json"
test -s "$out/synthetic-selection.json"
rc_missing=0
verify_selection > "$out/incomplete.stdout" 2> "$out/incomplete.stderr" || rc_missing=$?
test "$rc_missing" -eq 2 && test ! -s "$out/incomplete.stdout" || exit 1
grep -Fq 'missing_evidence: trace_sequence 5 for route-output' "$out/incomplete.stderr"
sed 's/candidate:1:route/candidate:9:route/g' "$trace/event-5.json" > "$out/wrong-reference.json"
rc_wrong=0
verify_selection "$out/wrong-reference.json" > "$out/wrong.stdout" 2> "$out/wrong.stderr" || rc_wrong=$?
test "$rc_wrong" -eq 1 && test ! -s "$out/wrong.stdout" || exit 1
grep -Fq 'selected_candidate_reference mismatch' "$out/wrong.stderr"
sh Tools/check-use.sh "$out"
verify_inputs
(cd "$out" && shasum -a 256 evaluation.json observation.json synthetic-decision.json synthetic-selection.json \
    observed/*.v1.json observed/*/request.json observed/*/result.txt observed/*/trace/event-*.json observed/*/report.json \
    contracts.json bindings/* catalog.json package.json route-demo.sha256 inputs.sha256 tests.xml \
    hits.jsonl report.json toolchain.txt > files.sha256)
if [ "$expectation" = full ]; then
    (cd "$out" && shasum -a 256 effects/*.json effects/*.swift effects/*.log >> files.sha256)
fi
"$bin/spec-index" --find "$out/report.json" deterministic-selection
echo "Report: $out/report.json"
if [ -n "$expectation" ]; then
    "$bin/spec-index" --expect-fixture "$expectation" "$out/report.json" "$out/tests.xml"
fi
if [ "$rc" -ne 0 ]; then tail -35 "$out/tests.log" >&2; fi
exit "$rc"
