# Architecture binding and observations · M5–M8

Follow an existing Hypercode selector to one Swift declaration in a pinned snapshot.
This host experiment reuses SpecLink’s `Catalog.sha256`, `CheckedJSON` and `RepositoryPath`.
Its isolated package pins the Hypercode library and SwiftSyntax version compatible
with Hypercode’s SpecificationCore dependency. The app package has no dependency on this tool.

## Replay the synthetic example

From `Experiments/ArchitectureBinding` in a checkout with symlinks enabled, use Swift 6.4.

```sh
swift test --disable-automatic-resolution
swift run --disable-automatic-resolution ArchitectureBinding Fixtures Fixtures/pin.json
```

The first argument is the repository root. The second names a caller-reviewed JSON
file like [pin.json](Fixtures/pin.json). Each path is relative to the root. Pin
the exact bytes of the HC, HCS and Swift files, including any working-tree edits.
For each reviewed file use `shasum -a 256 FILE` and prefix the lowercase digest
with `sha256:`. Keep pins fixed across checks. Replacing a digest accepts a new
input and requires a fresh review. The report echoes local paths and digests,
so keep real project pins and reports private.

Try `PlaneGate`, `DepthRegion > PlaneGate` and `#gate` in the selector field.
All three resolve to the same element on line 2 and the local `let residual`
on line 2 of the synthetic Swift file. `PlaneGate > Residual` selects a different
element on line 3 sharing that declaration. The element path includes source
lines to distinguish repeated names within the pinned tree.

## Interpretation

- The host reads each file once, checks its digest and parses those bytes with
  Hypercode or SwiftParser. HC IDs must be unique. The HCS reader runs in
  single-sheet mode with imports disabled. The resolver uses an empty context.
- Use canonical Hypercode selector spelling with spaces around `>`. The host
  requires exactly one match before consulting its winning string properties
  `source` and `symbol`. A different source than the pinned Swift path fails.
- SwiftSyntax counts simple `let name` declarations in code blocks and closures,
  including nested conditional compilation branches. The location points at
  `let`, with 1-based lines and UTF-8 columns. The pilot counts syntax in one
  file. Tuple patterns, conditional bindings, type checking, active build flags,
  macro expansion and whole-module name resolution are outside its scope.
- Success emits one JSON report with `kind: static_binding`, the requested
  address, digests, resolver revision, context, element path and declaration.
  Failure exits nonzero with a diagnostic on stderr. The binding records a
  snapshot. It carries no execution, measurement or acceptance verdict.
  Admission remains `not_evaluated`.

## Measure two boundaries of one run · M6

Give the host a local producer export as a third argument. Run the synthetic
[example](Fixtures/observations.json) from the same package directory.

```sh
swift run --disable-automatic-resolution ArchitectureBinding Fixtures Fixtures/pin.json Fixtures/observations.json
```

The host verifies the M5 inputs first and requires the export's `binding` to
match the whole pin, including the selector. The JSON report contains the
resolved selection, original typed run and one measurement per case. Keep this
report local. It includes identifiers, file paths and point matches.

- Supply the producer's build, revision, device, OS, configuration, source
  digest, tool and metric versions, matching method, split, exclusions and
  ordered boundary names. Each case identifies the input and annotation digests.
  The host checks digest syntax for these producer declarations. Only M5
  rehashes local source files. Example case and producer digests are synthetic.
- A `direct` case needs an operation and a run-unique invocation for its pair
  of boundaries. The producer declares these references. The host cannot verify
  that a capture device executed the code. Use a distinct producer digest for
  an instrumented replay. A `reconstructed` case omits both references.
- The product assigns point IDs and matches them to marked ends. Within one
  case a retained point keeps its match. A missing `endID` means unmatched.
  Each additional match to an already covered end contributes one duplicate.
  The example goes from A, B, C to B, C, D. Losing A costs 1/3 and D is gained.
- `backgroundIDs` lists explicitly labelled input points independently of
  matching. Removal counts labelled IDs absent at exit over all listed IDs.
  Unlabelled points never supply this denominator. In the example only one
  of the two labelled points survives, giving removal 1/2.
- An absent boundary leaves changes unavailable (`missing_boundary`). An
  observed empty array contains zero points. Omitted labels yield
  `missing_labels` and an observed empty denominator yields `zero_denominator`.
  Available rates use exact numerator and denominator counts.

The report describes changes inside one run. Comparing algorithms and judging
an acceptance threshold require separate evidence. Admission stays
`not_evaluated`.

For a count-only export, add `--summary` before the observation file.

```sh
swift run --disable-automatic-resolution ArchitectureBinding Fixtures Fixtures/pin.json --summary Fixtures/observations.json
```

The example yields one `reconstructed` group with loss 1/3 and background
removal 1/2. Each origin has its own case count and pooled fractions. Counts
sum case-local measurements. A missing boundary increments `missingBefore`
or `missingAfter` and withholds its group total and paired changes. The other
boundary remains available when complete. Missing background labels withhold
only the removal rate. Empty labelled sets contribute zero to both counts.

## Compare a controlled replay · M7

Generate a synthetic experiment with jq from the M6 fixture. Use a local
output path for the experiment and the report.

```sh
jq -f Fixtures/experiment.jq Fixtures/observations.json > "$TMPDIR/experiment.json"
swift run --disable-automatic-resolution ArchitectureBinding Fixtures Fixtures/pin.json --compare "$TMPDIR/experiment.json"
```

[The generator](Fixtures/experiment.jq) illustrates the three required objects
`baseline`, `repeat` and `variant`. Each contains the following fields.

- `residualScale` is 1 for both baseline runs. The variant uses a different
  finite positive multiplier for the final asymmetric residual guard only.
  Keep the shared fitting tolerance fixed.
- `controls` contains one record per `caseID`. Use `mode: "relief"` and the
  same `planeDigest`, `samplesDigest` and `initializationDigest` for that case
  across runs. Commit to the fitted plane, ordered samples and initialization
  independently. Include the producer and harness in the fixed `producerDigest`.
- `immediate` and `final` each contain a raw M6 export. Use the same original
  `before` for both, with point IDs and end matches stable within each case.
  Supply `afterBoundary` as `PlaneGate` immediately after the guard, before
  further relief checks, and `ColorPlateaus` for the first member of each
  refined group. This pilot requires final points to survive the gate.
- Use one run ID and, for each direct case, one operation and invocation across
  both outputs. Give each replay a distinct run ID and fresh direct reference
  pairs. Use one origin throughout. The producer attests actual execution,
  capture positions, absence of fallback and the meaning of the control
  digests. The host validates their declarations and rechecks the shared M5
  snapshot. Changed bindings require separate correspondence review.

Keep the raw JSON locally beside the report. `experimentDigest` commits to its
exact bytes, including whitespace. Verify with `shasum -a 256 FILE` and the
`sha256:` prefix. A comparable report also identifies the common `origin`
as `direct` or `reconstructed`. The digest lets a reviewer recover the exact
export from the local archive and check all six records.

The host compares cases by ID. Both repeat outputs must reproduce the exact
sets of points and matches, in any order. Widening the gate must retain all
baseline survivors. Narrowing it must yield a subset. Final representatives
can change in either direction. Missing boundaries, drift or a changed
annotation digest yield `comparable: false` and `incompatibleFields`, with
`deltas` omitted. Malformed exports and stale local pins fail the command.

On success `deltas.immediate` and `deltas.final` compare baseline to variant
at each output. In the synthetic example the gate gains C. The final output
loses A and gains C despite equal coverage counts. Explicit background removal
at the final output changes from 2/2 to 1/2. Signed changes in point,
duplicate and unmatched counts subtract baseline from variant.
Totals sum case-local counts.
Removal pools numerators and denominators, with missing labels in any case
making the aggregate unavailable. The host leaves improvement and policy
decisions to a separate review. Admission stays `not_evaluated`.

Use the same raw experiment for the aggregate export.

```sh
swift run --disable-automatic-resolution ArchitectureBinding Fixtures Fixtures/pin.json --summary --compare "$TMPDIR/experiment.json"
```

When comparable, `immediate` and `final` contain the two verified aggregates
and `origin` identifies the shared observation method. In the example,
`final.baseline.backgroundRemoval` gives 2/2 and the variant gives 1/2.
Incompatible experiments yield only the report kind, `comparable: false`
and `admission: not_evaluated`. Both summary commands omit identifiers,
paths, pins, point labels and producer text. Keep the inputs and full reports
local. A summary error emits a fixed diagnostic.

## Evaluate one mapped criterion · M8

Use `--evaluate` with the **raw** experiment from M7. The host rechecks the pin,
replays all six observations and recomputes the comparison. It ignores any
supplied totals or verdict. Without review inputs a compatible comparison
returns `withheld` with `reason: missing_policy`. This also works on the
original diagnostic fixture and a local tuning experiment.

```sh
swift run --disable-automatic-resolution ArchitectureBinding Fixtures Fixtures/pin.json --evaluate "$TMPDIR/experiment.json"
```

### Synthetic positive control

Use the command below only on the synthetic M7 fixture. The [generator](Fixtures/holdout.jq)
adds invented operation references and a split for the control. The example
uses jq's default two-space indentation and LF line endings. The pins below
include whitespace. Preserve the exact bytes in a local archive.

```sh
jq -f Fixtures/experiment.jq Fixtures/observations.json | jq -f Fixtures/holdout.jq > "$TMPDIR/holdout.json"
swift run --disable-automatic-resolution ArchitectureBinding Fixtures Fixtures/pin.json \
  --evaluate "$TMPDIR/holdout.json" Fixtures/policy.json Fixtures/target.json \
  sha256:f9a706b992f6b1dfea570cc4008c0af07518d873b997dea54e195a24c0433fd2 \
  sha256:05e3a62392e59940842fe3b49abe3c4b362c3f1950e80869fcbe51ecfe24d8aa \
  Fixtures/run-link.json sha256:c45dc904fada9981a448e7344c82db33ee1632aad5f5a1bcdb20873be6b75024
```

At ColorPlateaus, the variant loses A out of A and B and removes point 6
out of the two labelled input points. Both synthetic limits permit equality
at 1/2. The result is `met`. All fixture identities, attestations and limits
are synthetic. The run supplies no product acceptance evidence.

### Freeze the scope before observing results

1. The reviewer checks the passport, plan, declaration and selected item
   externally. Keep a versioned [target](Fixtures/target.json) with one mapping
   to one exact `/acceptance/N` at the pinned declaration revision. Declare the
   stable operation, output (`PlaneGate` or `ColorPlateaus`) and scope
   `direct_observation`. The host checks the fields' shape and equality. It
   relies on the reviewer for the pointer's existence and its meaning.
2. Include the digest of the M5 pin file, selected scale, fixed measurement
   context and both sample manifests. Require `split: holdout` and exactly
   the declared case IDs, input and annotation digests. Supply nonempty tuning
   and holdout lists. Case IDs and input digests must each be unique across
   both lists. An annotation digest shared between splits blocks evaluation.
   Producers remain responsible for complete declarations, independence of
   captures, execution and the correspondence of labels to inputs.
3. Freeze the owner's [policy](Fixtures/policy.json) against that exact target.
   Supply independently retained policy and target digests in CLI argument
   order. Rehashing replacement documents locally only identifies new bytes.
   The caller supplies the external review and owner authority.
4. After capture, independently select one [run link](Fixtures/run-link.json)
   and pass its expected digest separately. The link identifies both review
   documents, the exact raw experiment bytes and the stable operation. Record
   three fresh operation IDs, one per arm. Every direct case must use the
   selected ID for its arm at both outputs. M7 checks invocation pairing.
   The pre-run policy depends on no measured values or runtime IDs.

### Read the decision

V1 pools case-local counts at the selected output. Count each end once per
case. Loss divides baseline ends absent in the variant by baseline covered
ends. Recovered ends never offset losses. Removal divides labelled background
input points absent from the variant by all labelled background inputs.
The repeat checks determinism and contributes no counts. An explicitly
empty label set contributes zero counts. One missing set or either zero
pooled denominator withholds both goals.

Each limit specifies an integer fraction in [0, 1] and an independent
`inclusive` flag. Full-width integer cross-products preserve exact ties.
Both goals must hold for `met`. A missed maximum or minimum gives `unmet`
when both rates are available. Missing review inputs, incompatible M7,
changed pins, ineligible observations or unavailable measures give
`withheld` and a reason code. Unreadable files, malformed experiments or
stale M5 inputs exit nonzero with a generic diagnostic.

Keep all five inputs and full comparison reports local. The aggregate export
carries only a comparison flag, policy outcome, optional pooled goals or
reason code, fixed scope markers and one `reviewDigest`. This reference
hashes UTF-8 lines separated by LF with no trailing LF. Start with the domain
`SpecLink.criterion_evaluation.v1`, then the `sha256:` digests of the pin
file and experiment. For a supplied review bundle append the file digests of
the policy, target and run link, then the digests of the three caller-supplied
expected strings in that same order. Hash each expected string as UTF-8,
including its prefix. Changing only an external pin changes this reference.
Trust remains
`provider_reported` and admission remains `not_evaluated`. The pilot
measures only the selected output. It cannot infer changes in imported
grids or manual corrections.
