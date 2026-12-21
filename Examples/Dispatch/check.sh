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
# Keep the demo, its patched dependency and repository preparation out of the client.
git -C "$sdk" sparse-checkout set --no-cone '/Developer/' '/Sources/Catalog*/' '/Sources/Spec*/' \
    '/Plugins/' '/Tools/run-client-tests.sh' '/LICENSE' '/THIRD-PARTY-NOTICES.md' '/.gitignore'
git -C "$sdk" checkout -q --detach "$pin"
test "$(git -C "$sdk" rev-parse HEAD)" = "$pin"
test ! -e "$sdk/Host"
test ! -e "$sdk/Tools/prepare.sh"
for tool in spec-catalog spec-index; do
    swift build --package-path "$sdk/Developer" --disable-experimental-prebuilts \
        --force-resolved-versions --product "$tool" -j 4
done
bin=$(swift build --package-path "$sdk/Developer" --show-bin-path)
(cd "$bin" && shasum -a 256 spec-index spec-catalog) > "$work/tools.sha256"
for file in Package.swift Package.resolved Sources Tests sdk-revision.txt trial.py check-replay.py \
            passport.json plan.json mapping.json Catalog.json source-lock.json; do
    cp -R "$client/$file" "$app/"
done
python3 -B "$app/trial.py" capture "$sdk" "$bin" "$work/run" > "$work/capture.log" || {
    tail -30 "$work/capture.log" >&2
    exit 1
}
(cd "$bin" && shasum -a 256 -c "$work/tools.sha256")
tail -1 "$work/capture.log"
manifest=$(tail -1 "$work/capture.log" | python3 -c 'import json,sys; print(json.load(sys.stdin)["manifest"])')
cd "$work/run"
python3 -B "$app/check-replay.py" observations "$manifest" reviewer/parcel-review
