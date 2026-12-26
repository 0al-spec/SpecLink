#!/bin/sh
# Exercise the compiler on independent, minimal consumers of the public macro.
set -eu
cd "$(dirname "$0")/.."
sh Tools/prepare.sh --verify
swift build --package-path Host --product route-demo --disable-experimental-prebuilts -j 4
bin="$(swift build --package-path Host --show-bin-path)"
plugin="$bin/SpecLinkMacros"
if [ ! -x "$plugin" ] && [ -x "$plugin-tool" ]; then plugin="$plugin-tool"; fi
tmp="$(mktemp -d "${TMPDIR:-/tmp}/speclink-injection.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/Subject.swift" <<'SWIFT'
import RouteExample
import SpecLink

@SpecObject(RouteSpec.selection)
struct CheckedSelector {
    func callAsFunction(_ route: Route) -> Bool {
        deps.roads.isOpen(route)
    }
}

func makeSelector() -> CheckedSelector {
    CheckedSelector(.init(roads: RoadSnapshot(closed: [])))
}
SWIFT

check_source() {
    swiftc -typecheck -swift-version 6 -I "$bin" -I "$bin/Modules" \
        -load-plugin-executable "$plugin#SpecLinkMacros" "$1"
}
assert_rejected() {
    if check_source "$tmp/Invalid.swift" > "$tmp/log" 2>&1; then
        echo "Unexpected success for $1" >&2
        exit 1
    fi
    if ! grep -F "$2" "$tmp/log"; then
        cat "$tmp/log" >&2
        exit 1
    fi
    printf 'Rejected as expected (%s)\n' "$1"
}
check_source "$tmp/Subject.swift"
sed 's/deps.roads.isOpen(route)/deps.network.send(route)/' "$tmp/Subject.swift" > "$tmp/Invalid.swift"
assert_rejected network "has no member 'network'"
sed 's/deps.roads.isOpen(route)/deps.roads.close(route)/' "$tmp/Subject.swift" > "$tmp/Invalid.swift"
assert_rejected write "has no member 'close'"
sed 's/roads: RoadSnapshot(closed: \[\])//' "$tmp/Subject.swift" > "$tmp/Invalid.swift"
assert_rejected missing "missing argument"
awk '{ print; if ($0 == "struct CheckedSelector {") print "    private var extra = 0 { didSet {} }" }' \
    "$tmp/Subject.swift" > "$tmp/Invalid.swift"
assert_rejected stored "Declare dependencies in the catalog"

# Typecheck the same contract consumer first, then remove one binding at a time.
swift build --package-path Host --target RouteContracts --disable-experimental-prebuilts -j 4
cat > "$tmp/Contract.swift" <<'SWIFT'
import RouteContracts
import SpecLink
import SpecificationCore

struct BoundRules {
    let base: RouteRules
    init(_ deps: RouteSpec.SelectionDependencies) { base = RouteRules(deps) }
    var requires: PredicateSpec<RouteRequest> { base.requires }
    var ensures: PredicateSpec<(RouteRequest, RouteChoice)> { base.ensures }
    var preconditionFailure: RouteViolation { base.preconditionFailure }
    var postconditionFailure: RouteViolation { base.postconditionFailure }
}

@SpecObject(RouteSpec.selection, contract: BoundRules.self)
struct ContractSelector {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        return .noPath
    }
}
SWIFT
check_source "$tmp/Contract.swift"
for rule in requires ensures; do
    sed "/var $rule:/d" "$tmp/Contract.swift" > "$tmp/Invalid.swift"
    assert_rejected "unbound-$rule" "type 'BoundRules' has no member '$rule'"
done
sed 's/var requires: .*/var requires: PredicateSpec<RouteChoice> { PredicateSpec { _ in true } }/' \
    "$tmp/Contract.swift" > "$tmp/Invalid.swift"
assert_rejected wrong-input "value of type 'PredicateSpec<RouteChoice>'"
grep -Fq "PredicateSpec<RouteRequest>" "$tmp/log"

# Keywords are valid escaped Swift identifiers, including the catalog namespace,
# the site alias used by the macro and a protocol used by a generated port.
swift build --package-path Host --product spec-catalog --disable-experimental-prebuilts -j 4
swift build --package-path Host --product CatalogGenerator --disable-experimental-prebuilts -j 4
sed -e 's/"RouteSpec"/"class"/' -e 's/"selection"/"return"/' -e 's/"RoadReading"/"protocol"/' \
    Examples/Route/mapping.json > "$tmp/mapping.json"
"$bin/spec-catalog" generate Examples/Route/Workspace Examples/Route/passport.json \
    "$tmp/mapping.json" "$tmp/catalog.json"
"$bin/CatalogGenerator" "$tmp/catalog.json" "$tmp/KeywordCatalog.swift"
cat > "$tmp/KeywordConsumer.swift" <<'SWIFT'
import SpecLink

public protocol `protocol`: Sendable {
    func allow() -> Bool
}

@SpecObject(`class`.`return`)
struct KeywordSelector {
    func callAsFunction() -> Bool { deps.roads.allow() }
}
SWIFT
swiftc -typecheck -swift-version 6 -I "$bin" -I "$bin/Modules" \
    -load-plugin-executable "$plugin#SpecLinkMacros" "$tmp/KeywordCatalog.swift" "$tmp/KeywordConsumer.swift"
echo "Escaped catalog keywords compile"

# A separate client uses its own selected Swift roles and read-only capability.
lane=Examples/Lane
"$bin/spec-catalog" verify-local "$lane/passport.json" "$lane/plan.json" "$lane/mapping.json" "$lane/Catalog.json"
"$bin/spec-catalog" emit-swift "$lane/Catalog.json" "$tmp/Lane.swift"
cat "$lane/Sources/LaneKit/Policy.swift" "$lane/Sources/LaneKit/Lane.swift" >> "$tmp/Lane.swift"
cat >> "$tmp/Lane.swift" <<'SWIFT'
func useInput(_ value: DecisionReference<DecisionPoint.Argument>) -> String {
    LaneSpec.consumerRole.eventID(for: value)
}
SWIFT
check_source "$tmp/Lane.swift"
sed 's/deps.pass.isValid(pass)/deps.pass.revoke(pass)/' "$tmp/Lane.swift" > "$tmp/Invalid.swift"
assert_rejected client-write "has no member 'revoke'"
sed 's/LaneSpec.consumerRole.eventID/LaneSpec.decisionRole.eventID/' "$tmp/Lane.swift" > "$tmp/Invalid.swift"
assert_rejected wrong-role "cannot convert value"
