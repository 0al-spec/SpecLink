#!/bin/sh
# Materialize and verify the reviewed source snapshots without replacing an existing tree.
set -eu
cd "$(dirname "$0")/.."
base="$PWD"
mode="${1:-prepare}"
if [ "$#" -gt 1 ] || { [ "$mode" != prepare ] && [ "$mode" != --verify ]; }; then
    echo "Usage: Tools/prepare.sh [--verify]" >&2
    exit 1
fi
stage="$(mktemp -d "$PWD/.prepare.XXXXXXXX")"
lock=""
marker_tmp=""
cleanup() {
    rm -rf "$stage"
    if [ -n "$marker_tmp" ]; then rm -f "$marker_tmp"; fi
    if [ -n "$lock" ]; then rmdir "$lock"; fi
}
trap cleanup EXIT
if [ "$mode" = prepare ]; then
    if ! mkdir "$base/.prepare.lock"; then
        echo "Another dependency preparation owns .prepare.lock" >&2
        exit 1
    fi
    lock="$base/.prepare.lock"
fi

# The stamp records the preparation recipe and every file in both installed
# source trees. A missing, modified or legacy stamp cannot authorize a build.
stamp() {
    tree="$1"
    output="$2"
    test -f "$tree/SpecificationCore/Package.swift" && test -f "$tree/FeaturePassport/Package.swift" || return 1
    (cd "$tree" && find SpecificationCore FeaturePassport ! -type f ! -type d -print) > "$stage/unexpected" || return 1
    test ! -s "$stage/unexpected" || return 1
    (cd "$tree" && find SpecificationCore FeaturePassport -type f -exec shasum -a 256 {} +) > "$stage/tree.files" || return 1
    LC_ALL=C sort "$stage/tree.files" > "$stage/tree.sorted" || return 1
    (
        cd "$base" || exit 1
        printf 'speclink-prepared-v1\n'
        shasum -a 256 Tools/prepare.sh || exit 1
        printf 'installed source files\n'
        cat "$stage/tree.sorted"
    ) > "$output"
}

existing=false
if [ -e Dependencies ] || [ -L Dependencies ]; then
    existing=true
    if stamp "$base/Dependencies" "$stage/existing" &&
       cmp -s "$stage/existing" Dependencies/.speclink-604; then
        echo "SpecLink dependency recipe and source trees verified."
        exit 0
    fi
    if [ "$mode" = --verify ]; then
        echo "Dependency stamp or source tree differs. Run Tools/prepare.sh to check against the pinned archives." >&2
        exit 1
    fi
    if ! stamp "$base/Dependencies" "$stage/existing"; then
        echo "Dependencies is incomplete or contains unsupported entries. Keeping it unchanged." >&2
        exit 1
    fi
elif [ "$mode" = --verify ]; then
    echo "Dependencies is missing. Run Tools/prepare.sh." >&2
    exit 1
fi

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
fetch_snapshot SoundBlaster/SpecificationCore 81531437411bc68b5e31288fc584f0d0f27f1e9f 132caf896e38f44ca0946de1777bf7b1895fbb39b3bac2ad1c7833013ff9eab1
fetch_snapshot 0al-spec/FeaturePassport 05d67e706951cdeb48f5d05f14d450fa8f4ef8b7 c024d47a2881abd6328478c35d97070424ef08101adb02654d89adb728b3a84d
stamp "$stage/Dependencies" "$stage/expected"
if [ "$existing" = true ]; then
    # A legacy marker can be upgraded only after comparison with the freshly
    # verified archives. Keep divergent trees intact.
    if ! stamp "$base/Dependencies" "$stage/existing" || ! cmp -s "$stage/existing" "$stage/expected"; then
        echo "Existing dependency sources differ from the pinned snapshots. Keeping them unchanged." >&2
        exit 1
    fi
    if [ -d "$base/Dependencies/.speclink-604" ]; then
        echo "Dependency stamp is a directory. Keeping it unchanged." >&2
        exit 1
    fi
    marker_tmp="$(mktemp "$base/Dependencies/.speclink-604.XXXXXXXX")"
    cp "$stage/expected" "$marker_tmp"
    mv -f "$marker_tmp" "$base/Dependencies/.speclink-604"
    marker_tmp=""
    stamp "$base/Dependencies" "$stage/existing"
    cmp "$stage/existing" "$base/Dependencies/.speclink-604" || { echo "Dependency sources changed during preparation" >&2; exit 1; }
    echo "Verified existing dependency sources and updated their stamp."
    exit 0
fi
cp "$stage/expected" "$stage/Dependencies/.speclink-604"
if [ -e "$base/Dependencies" ] || [ -L "$base/Dependencies" ]; then
    echo "Dependencies appeared during preparation. Keeping it unchanged." >&2
    exit 1
fi
mv "$stage/Dependencies" "$base/Dependencies"
echo "Prepared SpecificationCore 2.3.0 and FeaturePassport for SwiftSyntax 604.0.0."
