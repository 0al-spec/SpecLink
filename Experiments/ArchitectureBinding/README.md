# Architecture binding · M5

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
