# Architecture binding and observations · M5–M6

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
