#!/bin/sh
# Run in a trusted client checkout with an already built verification host.
# The client controls SwiftPM's build location. Each attempt gets a fresh directory.
set -eu
if [ "$#" -lt 3 ] || [ "$#" -gt 4 ]; then
    echo 'Usage: run-client-tests.sh BIN CLIENT NEW_RUN [FILTER]' >&2
    exit 1
fi
bin=$(cd "$1" && pwd -P)
client=$(cd "$2" && pwd -P)
mkdir -m 700 "$3"
run=$(cd "$3" && pwd -P)
cd "$client"
verify() {
    "$bin/spec-catalog" verify-local passport.json plan.json mapping.json Catalog.json
}
verify > "$run/catalog.before"
swift package describe --type json > "$run/package.before"
"$bin/spec-index" --client-snapshot "$client" "$run/package.before" Catalog.json > "$run/snapshot.json"
if [ "$#" = 4 ]; then set -- --filter "$4"; else set --; fi
code=0
swift test --disable-experimental-prebuilts --disable-xctest -j 4 \
    --xunit-output "$run/tests.xml" "$@" > "$run/tests.log" 2>&1 || code=$?
if [ ! -s "$run/tests.xml" ]; then
    tail -20 "$run/tests.log" >&2
    exit 1
fi
verify > "$run/catalog.after"
swift package describe --type json > "$run/package.after"
"$bin/spec-index" --client-report "$client" "$run/package.after" Catalog.json \
    "$run/snapshot.json" "$run/tests.xml" > "$run/report.pending"
mv "$run/report.pending" "$run/report.json"
echo "Test findings: $run/report.json"
exit "$code"
