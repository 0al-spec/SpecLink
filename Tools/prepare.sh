#!/bin/sh
# Materialize the reviewed source snapshots into this example, without editing any existing clone.
set -eu
cd "$(dirname "$0")/.."
base="$PWD"
if [ -f Dependencies/.speclink-604 ] && [ -f Dependencies/SpecificationCore/Package.swift ] && [ -f Dependencies/FeaturePassport/Package.swift ]; then
    echo "SpecLink dependencies have already been prepared."
    exit 0
fi
if [ -e Dependencies ]; then
    echo "Dependencies already exists. Keeping it unchanged." >&2
    exit 1
fi
stage="$(mktemp -d "$PWD/.prepare.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
fetch_snapshot() {
    slug="$1"
    revision="$2"
    expected="$3"
    target="$stage/Dependencies/${slug##*/}"
    mkdir -p "$target"
    curl --fail --silent --show-error --location --retry 2 "https://codeload.github.com/$slug/tar.gz/$revision" -o "$stage/source.tar.gz"
    printf '%s  %s\n' "$expected" "$stage/source.tar.gz" | shasum -a 256 -c -
    tar -xzf "$stage/source.tar.gz" --strip-components=1 -C "$target"
}
fetch_snapshot SoundBlaster/SpecificationCore ccf317060d6b244a8bda52946c8b0eebf94cdec2 4261a6e6c3dd6c9bb3936887cffbb30be997cebb4dc6765b9a98ebaa97a73e01
fetch_snapshot 0al-spec/FeaturePassport d41deca2cd548d21a8599fd6532dac493697b10e b25efeea28e8f47f254dc3a64057c7d16795b5fd94290676c2cef62aa634d628
(
    # Resolve patch paths relative to the extracted package, even inside a Git checkout.
    export GIT_CEILING_DIRECTORIES="$stage/Dependencies"
    cd "$stage/Dependencies/SpecificationCore"
    git apply --no-index "$base/Patches/SpecificationCore-604.patch"
    git apply --no-index "$base/Patches/SpecificationCore-WASI.patch"
    grep -Fq 'exact: "604.0.0"' Package.swift
    grep -Fq 'func specificationTraceUptime()' Sources/SpecificationCore/Tracing/SpecificationTraceTimeline.swift
)
touch "$stage/Dependencies/.speclink-604"
mv "$stage/Dependencies" "$base/Dependencies"
echo "Prepared SpecificationCore and FeaturePassport for SwiftSyntax 604.0.0."
