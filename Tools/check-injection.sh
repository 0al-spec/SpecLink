#!/bin/sh
# Exercise the compiler on independent, minimal consumers of the public macro.
set -eu
cd "$(dirname "$0")/.."
swift build --product route-demo --disable-experimental-prebuilts -j 4
bin="$(swift build --show-bin-path)"
plugin="$bin/SpecLinkMacros"
if [ ! -x "$plugin" ] && [ -x "$plugin-tool" ]; then plugin="$plugin-tool"; fi
tmp="$(mktemp -d)"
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
