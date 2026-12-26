#!/bin/sh
# Typecheck one known-good consumer, then remove exactly one rule per refusal.
set -eu
bin=$1
tmp=$2
mkdir "$tmp"
plugin="$bin/SpecLinkMacros"
if [ ! -x "$plugin" ] && [ -x "$plugin-tool" ]; then plugin="$plugin-tool"; fi
tmp=$(cd "$tmp" && pwd -P)
cp Tests/RouteContractTests/BoundRules.swift "$tmp/Contract.swift"
check() {
    code=0
    swiftc -typecheck -swift-version 6 -I "$bin" -I "$bin/Modules" \
        -load-plugin-executable "$plugin#SpecLinkMacros" "$tmp/$1.swift" > "$tmp/$1.log" 2>&1 || code=$?
    echo "$code" > "$tmp/$1.exit"
    if [ "$code" != "$2" ] || { [ "$2" != 0 ] && ! grep -Fq "$3" "$tmp/$1.log"; }; then
        echo "Unexpected swiftc outcome for $1 (exit $code)" >&2
        cat "$tmp/$1.log" >&2
        exit 1
    fi
}
check Contract 0 ""
for rule in requires ensures; do
    sed "/var $rule:/d" "$tmp/Contract.swift" > "$tmp/$rule.swift"
    check "$rule" 1 "type 'BoundRules' has no member '$rule'"
done
