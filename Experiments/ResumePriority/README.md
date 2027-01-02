# Which position wins on resume?

[M11](../../.specgraph-workspace/docs/proposals/0017-swiftproof-roadmap.md)
asks for one missing observation. Search the authorized scope first.
The [PlayerResume matrix](../PlayerResume/pilot.py) already includes
`known-zero`. A history limited to cases with agreeing positions can lack
that observation. Keep its earlier results and record the search boundary.

## Check the author's sources locally

Use an independently trusted SpecGraph reader (reviewed at `eab36877`),
Python 3.10+ and a private output directory outside the checkout. Use a
verified revision or a separately pinned historical snapshot. Check
`verify_history` for `complete` at the same head. Keep the workspace fixed
between commands. The projector accepts only trusted full `read_notes`
input on stdin. Checking the returned chain alone cannot authenticate it.

```sh
set -o pipefail
python3 -B "$reader" verify_history --workspace "$workspace"
python3 -B "$reader" read_notes --workspace "$workspace" --history-limit 100 |
  python3 -B Experiments/ResumePriority/intent.py --output "$private/intent.json"
```

The command prints only the new file's SHA-256. Retain it independently for
HyperReview's `--intent-sources FILE --intent-sha256 PIN`. To see the words
on a private terminal, append `--show-words` to the projector and choose a
fresh file. It prints a second line with exactly five excerpts in entry
order. Keep this view local.

For each reviewed address in [intent.py](intent.py), the citation on the
named node must match its history source at the exact revision, including
speaker and reference. Ambiguous sources and missing history fail closed.
Each `source_sha256` hashes the UTF-8 JSON citation (`quote`, `ref`, `speaker`)
with sorted keys, compact separators and unescaped Unicode. The private
projection contains the reviewed addresses, roles and digests. Treat agent
proposals as proposals. Owner consent needs a separate decision.

## Inspect before running

Use Python 3.10+ in a trusted SpecLink checkout. Set `preview` and `attempt`
to fresh absolute directories **outside** the checkout on a private build
volume. Set `scratch` and `cache` to separate absolute SwiftPM locations.
Generate the single fixed case or use HyperReview's `resume-priority.swift`.

```sh
python3 -B Experiments/ResumePriority/m11.py generate --output "$preview"
example="$preview/ResumePriority.swift"
python3 -B Experiments/ResumePriority/m11.py inspect --example "$example"
cat "$example"
shasum -a 256 "$example"
```

The example pins both targets before resume. Known player time wins at
0 ms under [0052](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml).
Saved API time wins at 42,000 ms under the proposed reading. Both use the
first presentation and the same inclusive 500 ms tolerance. Neither preview
command collects evidence. Read the source and retain its SHA-256 separately.
Only after review, enter that digest as `reviewed`.

## Collect one attempt

Use an unlocked interactive macOS desktop with a Metal display and Swift 6.4.
A small panel shows synthetic clip A. Use the clean measured inputs of the
existing [PlayerResume experiment](../PlayerResume/README.md). Commit the
reviewed runner before launch. Its bytes and the entire measured inventory
must match the selected Git HEAD. Symlinks or changed inputs block collection.

```sh
python3 -B Experiments/ResumePriority/m11.py run \
  --example "$example" --reviewed-example-sha256 "$reviewed" \
  --output "$attempt" --scratch-path "$scratch" --cache-path "$cache"
```

The runner checks the exact bytes and the review digest before building.
It stages the pinned Swift sources in private scratch space, keeps the types
above the pilot's `@main` and supplies the fixed entry instead. The checkout
stays in place. Each fresh output directory reserves one attempt.

* `plan.json` records the reviewed example, expectations, measured source
  commit and SHA-256 pins. `build.json` links that plan to the toolchain and
  executable digest before launch.
* `capture.json` retains one pause and one resume in the same player.
  [Presentation.swift](../PlayerResume/Sources/PlayerResume/Presentation.swift)
  reads the barcode from the drawable's pixels and requires Metal's positive
  presentation time. A skipped drawable has no presentation. Missing setup,
  capture failure or an invalid frame blocks the witness.
* Keep `witness.json` and the independently retained `witness_sha256` with
  the reviewed source digest. Supply all three to HyperReview. The compact
  projection records one operation, its preceding pause, the first presented
  frame and both expectations. Reopen the same report on replay. A fresh
  `run` command creates a separate experiment.

Keep local artifacts private. The result describes provider-reported
presentation on this Mac. Operator review records the selected example.
Requirement approval, BDD verdicts and admission remain open.

For offline controls on Linux or macOS run
`python3 -B Experiments/ResumePriority/test_m11.py -v`.
