#!/bin/sh
# Run the example twice with the same choice and once without a path.
# Keep the actual journals intact. Negative controls edit separate copies.
set -eu
cd "$(dirname "$0")/.."
bin="$(swift build --package-path Host --show-bin-path)"
mkdir -p .evidence
out="${1:-$(mktemp -d .evidence/run.XXXXXXXX)}/observed"
mkdir "$out"
example=Examples/Route
profile="$example/Observed"
checksum=$(shasum -a 256 "$bin/route-demo")
digest=${checksum%% *}

verify() {
    request=$1
    shift
    "$bin/spec-index" --verify-use "$example/Workspace" "$profile/passport.json" \
        "$example/mapping.json" "$request" "$profile/plan.json" "$@"
}

observe() {
    run=$(mktemp -d "$out/$1.XXXXXXXX")
    shift
    operation=${run##*/}
    sed -e "s/@OPERATION@/$operation/g" -e "s/@ARTIFACT@/$digest/g" \
        "$profile/request.json.in" > "$run/request.json"
    "$bin/route-demo" --observe-use "$operation" "sha256:$digest" "$run/trace" "$@" > "$run/result.txt"
    verify "$run/request.json" "$run"/trace/event-*.json > "$run/report.json"
    grep -Fq '"observed_use"' "$run/report.json"
    grep -Fq '"consistent"' "$run/report.json"
    echo "$run"
}

selected=$(observe selected)
other=$(observe repeat)
absent=$(observe absent --no-path)
grep -Fxq 'domain result=coast' "$selected/result.txt"
grep -Fxq 'domain result=coast' "$other/result.txt"
grep -Fxq 'domain result=noPath' "$absent/result.txt"
journal="$selected/trace"
# File order is not producer order.
verify "$selected/request.json" "$journal"/event-[456].json "$journal"/event-[123].json > "$out/permuted.json"
cmp "$selected/report.json" "$out/permuted.json"

reject() {
    name=$1 code=$2 reason=$3
    shift 3
    status=0
    verify "$selected/request.json" "$journal"/event-[123].json "$@" \
        > "$out/$name.stdout" 2> "$out/$name.stderr" || status=$?
    if [ "$status" -ne "$code" ] || [ -s "$out/$name.stdout" ] || ! grep -Fq "$reason" "$out/$name.stderr"; then
        echo "Unexpected verification result for $name (exit $status)" >&2
        cat "$out/$name.stderr" >&2
        exit 1
    fi
}

decision="$journal/event-4.json"
input="$journal/event-5.json"
output="$journal/event-6.json"
reject missing-input 2 'trace_sequence 5 for route-consumer' "$decision" "$output"
reject missing-output 2 'trace_sequence 6 for route-output' "$decision" "$input"
reject mixed 1 'operation_id mismatch' "$decision" "$other/trace/event-5.json" "$output"
sed '/"platform"/s/"fixture"/"other-platform"/' "$input" > "$out/foreign-platform.json"
reject foreign-platform 1 'delivery mismatch' "$decision" "$out/foreign-platform.json" "$output"
# The decision and return still agree. Change only the reported argument.
sed 's/"coast"/"valley"/g' "$input" > "$out/substituted.json"
reject substituted 1 'demo.route.input: expected coast, got valley' "$decision" "$out/substituted.json" "$output"
sed 's/candidate:1:route/candidate:2:route/g' "$out/substituted.json" > "$out/other-choice.json"
reject other-choice 1 'selected_candidate_reference mismatch for demo.route.input' "$decision" "$out/other-choice.json" "$output"
sed 's/"coast"/"valley"/g' "$decision" > "$out/wrong-decision.json"
reject wrong-decision 1 'demo.route.entry: expected coast, got valley' "$out/wrong-decision.json" "$input" "$output"
sed 's/"coast"/"valley"/g' "$output" > "$out/wrong-result.json"
reject wrong-result 1 'demo.route.result: expected coast, got valley' "$decision" "$input" "$out/wrong-result.json"
sed '/"decision_event_id"/d' "$input" > "$out/missing-link.json"
reject missing-link 2 'missing_evidence: decision_event_id' "$decision" "$out/missing-link.json" "$output"
sed 's/\("decision_event_id" *: *"\)[^"]*/\1unrelated/' "$input" > "$out/wrong-link.json"
reject wrong-link 1 'decision_event_id mismatch' "$decision" "$out/wrong-link.json" "$output"
# A valid ID from a different operation must fail even when all values match.
foreign=$(sed -n 's/.*"event_id" *: *"\([^"]*\)".*/\1/p' "$other/trace/event-5.json")
test -n "$foreign"
sed "s/\\(\"consumer_event_id\" *: *\"\\)[^\"]*/\\1$foreign/" "$output" > "$out/crossed.json"
reject crossed 1 'consumer_event_id mismatch' "$decision" "$input" "$out/crossed.json"
echo "Observed route: $selected/report.json"
echo "Observed absence: $absent/report.json"

# Use the same original events for both readers. Structured diagnostics must
# survive an unsuccessful exit and be independent of input file order.
report() {
    name=$1 code=$2 expected=$3
    shift 3
    rc=0
    "$bin/spec-index" --report-use "$example/Workspace" "$profile/passport.json" \
        "$example/mapping.json" "$selected/request.json" "$profile/plan.json" "$@" \
        > "$out/$name.v1.json" 2> "$out/$name.v1.stderr" || rc=$?
    test "$rc" -eq "$code"
    if [ "$expected" = rejected ]; then
        test ! -s "$out/$name.v1.json"
        test -s "$out/$name.v1.stderr"
    else
        test ! -s "$out/$name.v1.stderr"
        grep -Fq "\"status\" : \"$expected\"" "$out/$name.v1.json"
    fi
}
report mixed-gap 1 inconsistent "$journal"/event-[1234].json "$out/substituted.json"
grep -Fq '"observed" : "valley"' "$out/mixed-gap.v1.json"
grep -Fq '"expected" : "coast"' "$out/mixed-gap.v1.json"
grep -Fq '"reason" : "missing_event"' "$out/mixed-gap.v1.json"
report reordered 1 inconsistent "$out/substituted.json" "$decision" "$journal"/event-[123].json
cmp "$out/mixed-gap.v1.json" "$out/reordered.v1.json"
report complete 0 consistent "$journal"/event-*.json
report missing 2 missing_evidence "$journal"/event-[12345].json
report masked 1 inconsistent "$journal"/event-[1234].json "$out/substituted.json" "$output"
report foreign 1 rejected "$journal"/event-[1234].json "$other/trace/event-5.json" "$output"
"$bin/spec-index" --report-use "$example/Workspace" "$profile/passport.json" \
    "$example/mapping.json" "$absent/request.json" "$profile/plan.json" \
    "$absent"/trace/event-*.json > "$out/absence.v1.json"
grep -Fq '"value" : "no_path"' "$out/absence.v1.json"
grep -Fq '"status" : "consistent"' "$out/absence.v1.json"
