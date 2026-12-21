#!/bin/sh
# Exercise real Swift Testing in a disposable package, never the source fixture.
set -eu
if [ "$#" != 2 ]; then
    echo 'Usage: check-client.sh HOST_BIN NEW_SCRATCH' >&2
    exit 1
fi
bin=$(cd "$1" && pwd -P)
mkdir -m 700 "$2"
root=$(cd "$2" && pwd -P)
cd "$(dirname "$0")/.."
export SPECLINK_CHECKOUT="$PWD"
client="$root/client"
mkdir "$client"
cp -R Examples/Lane/Sources Examples/Lane/Tests "$client/"
cp Examples/Lane/Package.swift Examples/Lane/*.json "$client/"
run() {
    label=$1 expected=$2 expectedCode=$3
    shift 3
    code=0
    sh Tools/run-client-tests.sh "$bin" "$client" "$root/$label" "$@" || code=$?
    test "$code" -eq "$expectedCode"
    report="$root/$label/report.json"
    grep -Fq "\"status\" : \"$expected\"" "$report"
    grep -Fq '"status" : "missing_binding"' "$report"
    grep -Fq '"test" : "LaneChecks.directsValidPass()"' "$report"
}
run full passed 0
run filtered no_result 0 anotherTest
test=Tests/LaneChecks/LaneTests.swift
sed 's/== "priority"/== "standard"/' "Examples/Lane/$test" > "$client/$test"
run failed failed 1
sed 's/LaneSpec.validPass/LaneSpec.expiredPass/' "Examples/Lane/$test" > "$client/$test"
if "$bin/spec-index" --client-report "$client" "$root/full/package.after" "$client/Catalog.json" \
    "$root/full/snapshot.json" "$root/full/tests.xml" > "$root/stale.out" 2> "$root/stale.err"; then
    echo "Reused a test after changing its source binding" >&2
    exit 1
fi
grep -Fq "changed during testing" "$root/stale.err"
test ! -s "$root/stale.out"
echo "Checked passed, filtered, failed, unbound and changed bindings"
