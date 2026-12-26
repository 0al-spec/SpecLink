#!/bin/sh
# Index a second consumer in isolation. The Route fixture has one passport anchor.
set -eu
index=$1
catalog=$2
root=$(mktemp -d "${TMPDIR:-/tmp}/speclink-index.XXXXXXXX")
trap 'rm -rf "$root"' EXIT
file=Sources/RouteExample/RouteExample.swift
mkdir -p "$root/Sources/RouteExample"
scan() {
    "$index" --root "$root" "$catalog" "$file"
}
cat > "$root/$file" <<'SWIFT'
@SpecObject(RouteSpec.selection, contract: RouteRules.self)
struct RouteSelector {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        return .noPath
    }
}
SWIFT
scan > "$root/links.json"
grep -Fq '"symbol" : "RouteSelector.callAsFunction"' "$root/links.json"
grep -Fq '"kind" : "scope"' "$root/links.json"
cp "$root/$file" "$root/valid"
reject() {
    sed "$1" "$root/valid" > "$root/$file"
    if scan > /dev/null 2> "$root/error"; then
        echo "Unexpected source binding for $1" >&2
        exit 1
    fi
    grep -Fq "$2" "$root/error" || { cat "$root/error" >&2; exit 1; }
}
reject 's/contract:/rules:/' 'unsupported @SpecObject'
reject 's/RouteRules.self/RouteRules/' 'unsupported @SpecObject'
reject 's/RouteRules.self/Domain.RouteRules.self/' 'unsupported @SpecObject'
reject 's/RouteRules.self/RouteRules.self, extra: true/' 'unsupported @SpecObject'
reject 's/@SpecObject/@SpecScope/; /^struct /d; $d' 'expected one unlabeled site'
reject 's/selection/unknown/' 'unknown site'
reject 's/_ request:/_ deps:/' 'unsupported @SpecObject'
reject 's/) ->/) throws ->/' 'unsupported @SpecObject'
reject 's/RouteSelector/OtherSelector/' 'site.anchor mismatch'
file=Sources/RouteExample/Other.swift
reject 's/RouteRules/OtherRules/' 'site.anchor mismatch'

# The pilot shares the numeric site, but the passport still names RouteExample.
if "$index" "$catalog" Sources/RouteContracts/RouteContracts.swift > /dev/null 2> "$root/error"; then
    echo "Unexpected RouteExample binding for RouteContracts" >&2
    exit 1
fi
grep -Fq 'site.anchor mismatch at Sources/RouteContracts/RouteContracts.swift:' "$root/error" || {
    cat "$root/error" >&2
    exit 1
}
