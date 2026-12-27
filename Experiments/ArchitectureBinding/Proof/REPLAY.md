# Replay public ArchitectureBinding checks

Use a trusted local checkout with the history referenced by the [mapping](README.md),
Swift 6.4, Git and a Python 3 interpreter with PyYAML. From the repository root,
prepare the pinned validator and choose a new directory for each run. Supply
external scratch and cache directories when required by the host.

```sh
work="$(mktemp -d)"
sh Tools/prepare.sh
swift build --package-path Dependencies/FeaturePassport --product feature-passport \
  --disable-automatic-resolution --scratch-path "$work/validator" --cache-path "$work/cache"
validator="$work/validator/debug/feature-passport"
python3 -B Tools/test-architecture-mapping.py --validator "$validator"
python3 -B Tools/test-architecture-proof.py
python3 -B Tools/check-architecture-proof.py --validator "$validator" \
  --output "$work/full" --scratch-path "$work/build" --cache-path "$work/cache"
```

The runner verifies the mapping, builds the locked XCTest bundle during
discovery, then runs it with SwiftPM in parallel. Each discovered selector
needs one successful xUnit case and one matching XCTest pass in the verbose log.
A skipped process can exit successfully. The second check catches that gap.
A nonzero exit, missing or repeated result, changed mapping, source drift or
reused output directory refuses the run. For the filtered control use another
output directory and append `--filter testAddressAndStaticReport`. Expect an
incomplete-run error and no new `report.json`.

Keep the run directory local. Compare the SHA-256 pins of `mapping.json`,
`discovery.txt`, `tests.xml` and `tests.log` with `verifiedMappingDigest`,
`discoveryDigest`, `xunitDigest` and `logDigest` in `report.json`. A fresh
`runID` ties each public observation to this execution. The binding rows retain
the criterion, pointer, pinned revision, operation, report kind and exact
selectors. The source records the local Git commit, tree, dirty flag and input
digests. CI supplies `--expect-commit "$GITHUB_SHA"` to require a clean checkout.
`binaryDigest` identifies the built ArchitectureBinding executable for separate
local trials. The runner asks SwiftPM for the binary directory with
`swift build --show-bin-path` using the same locked options.
`testBinaryDigest` identifies the code containing the tests. SwiftBuild on Linux
loads that code from `ArchitectureBindingTests.so` and records the separate
launcher as `testRunnerDigest`. Both digests must remain stable across the run.

Read `gaps` alongside `observations`. M5 on 0044 `/acceptance/3`
and M7 on 0046 `/acceptance/2` require private trials. The three selector
claims on 0048 share the M5 passport. Match every row by its pinned node
ID and pointer together. A public check can support the public portion of a
mixed criterion while the private portion remains open. The runner records
`provider_reported` observations with admission `not_evaluated`. Product
outcomes and independent review remain separate.
