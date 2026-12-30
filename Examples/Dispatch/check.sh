#!/bin/sh
# Use a fresh directory, an external client and a pinned source kit inside it.
set -eu
if [ "$#" -ne 1 ]; then
    echo "Usage: sh Examples/Dispatch/check.sh NEW_DIRECTORY" >&2
    exit 1
fi
mkdir -m 700 "$1"
work=$(cd "$1" && pwd -P)
client=$(cd "$(dirname "$0")" && pwd -P)
app="$work/ParcelLabels"
mkdir "$app"
sdk="$app/Toolchain"
pin=$(cat "$client/sdk-revision.txt")
printf '%s\n' "$pin" | grep -Eq '^[0-9a-f]{40}$'
git init -q "$sdk"
git -C "$sdk" fetch --no-tags --depth=1 https://github.com/0al-spec/SpecLink.git "$pin"
# Keep the demo, its pinned dependency and repository preparation out of the client.
git -C "$sdk" sparse-checkout set --no-cone '/Developer/' '/Sources/Catalog*/' '/Sources/Spec*/' \
    '/Plugins/' '/Tools/run-client-tests.sh' '/LICENSE' '/THIRD-PARTY-NOTICES.md' '/.gitignore'
git -C "$sdk" checkout -q --detach "$pin"
test "$(git -C "$sdk" rev-parse HEAD)" = "$pin"
test ! -e "$sdk/Host"
test ! -e "$sdk/Tools/prepare.sh"
# Sibling roots share the compiler working directory. Preserve Developer's
# relative links to the pinned sources and use the launcher's default scratch.
cp -R "$sdk/Developer" "$work/"
for folder in Sources Plugins; do
    ln -s "$sdk/$folder" "$work/$folder"
    test "$(cd "$work/Developer/$folder" && pwd -P)" = "$sdk/$folder"
done
build_sdk() {
    swift build --package-path "$work/Developer" --scratch-path "$app/.build" \
        --disable-experimental-prebuilts --force-resolved-versions -j 4 "$@"
}
build_sdk --product spec-catalog
build_sdk --product spec-index
bin=$(build_sdk --show-bin-path)
for file in Package.swift Package.resolved; do
    cmp "$sdk/Developer/$file" "$work/Developer/$file"
done
# Keep the verification tools and their SwiftPM resources outside the mutable build tree.
tools="$work/tools"
mkdir "$tools"
(
    cd "$bin"
    shasum -a 256 spec-index spec-catalog > "$work/tools.sha256"
    cp spec-index spec-catalog "$tools/"
    for bundle in *.bundle *.resources; do
        if [ -d "$bundle" ]; then
            find "$bundle" -type f -exec shasum -a 256 {} + >> "$work/tools.sha256"
            cp -R "$bundle" "$tools/"
        fi
    done
)
(cd "$tools" && shasum -a 256 --quiet -c "$work/tools.sha256")
for file in Package.swift Package.resolved Sources Tests sdk-revision.txt trial.py check-replay.py \
            passport.json plan.json mapping.json Catalog.json source-lock.json; do
    cp -R "$client/$file" "$app/"
done
python3 -B "$app/trial.py" capture "$sdk" "$tools" "$work/run" > "$work/capture.log" || {
    tail -30 "$work/capture.log" >&2
    exit 1
}
(cd "$tools" && shasum -a 256 --quiet -c "$work/tools.sha256")
tail -1 "$work/capture.log"
manifest=$(tail -1 "$work/capture.log" | python3 -c 'import json,sys; print(json.load(sys.stdin)["manifest"])')
cd "$work/run"
python3 -B "$app/check-replay.py" observations "$manifest" reviewer/parcel-review
