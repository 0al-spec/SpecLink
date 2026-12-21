#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
sh Tools/prepare.sh --verify
sdk="swift-6.4.4-RELEASE_wasm"
swift build --package-path Host --swift-sdk "$sdk" --product route-demo --disable-experimental-prebuilts -j 4 "$@"
bin="$(swift build --package-path Host --swift-sdk "$sdk" --show-bin-path)"
cp "$bin/route-demo.wasm" Tools/Web/route-demo.wasm
node Tools/wasm.mjs Tools/Web/route-demo.wasm
