#!/bin/sh
# Verify that a prepared tree cannot be reused with stale sources or a changed recipe.
set -eu
cd "$(dirname "$0")/.."
sh Tools/prepare.sh --verify
tmp="$(mktemp -d "${TMPDIR:-/tmp}/speclink-preparation.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/Tools" "$tmp/Dependencies"
cp Tools/prepare.sh "$tmp/Tools/prepare.sh"
cp -R Dependencies/SpecificationCore "$tmp/Dependencies/SpecificationCore"
cp -R Dependencies/FeaturePassport "$tmp/Dependencies/FeaturePassport"
cp Dependencies/.speclink-604 "$tmp/Dependencies/.speclink-604"
sh "$tmp/Tools/prepare.sh" --verify

assert_rejected() {
    if sh "$tmp/Tools/prepare.sh" --verify; then
        echo "Unexpected prepared status ($1)" >&2
        exit 1
    fi
    echo "Rejected stale dependency preparation ($1)"
}

file=FeaturePassport/Sources/FeaturePassport/PassportValidator.swift
printf '\n' >> "$tmp/Dependencies/$file"
assert_rejected source
cp "Dependencies/$file" "$tmp/Dependencies/$file"
sh "$tmp/Tools/prepare.sh" --verify
file=SpecificationCore/Sources/SpecificationCore/Tracing/SpecificationTraceTimeline.swift
printf '\n' >> "$tmp/Dependencies/$file"
assert_rejected core_source
cp "Dependencies/$file" "$tmp/Dependencies/$file"
sh "$tmp/Tools/prepare.sh" --verify
printf '\n' >> "$tmp/Dependencies/SpecificationCore/Package.swift"
assert_rejected core_manifest
cp Dependencies/SpecificationCore/Package.swift "$tmp/Dependencies/SpecificationCore/Package.swift"
sh "$tmp/Tools/prepare.sh" --verify
printf '\n' >> "$tmp/Tools/prepare.sh"
assert_rejected recipe
cp Tools/prepare.sh "$tmp/Tools/prepare.sh"
sh "$tmp/Tools/prepare.sh" --verify
: > "$tmp/Dependencies/.speclink-604"
assert_rejected legacy_marker
