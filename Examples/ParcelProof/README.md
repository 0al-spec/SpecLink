# Follow a parcel order from the rule to the renderer

This SwiftPM client exercises one synchronous binding. A priority order must select
express service, reach the label renderer as express and print the EXPRESS mark.
The [rule](Sources/ParcelKit/Label.swift) uses a SpecificationCore predicate even
for multi-piece orders. The client supplies a reader once at the
[composition root](Sources/ParcelKit/Run.swift). The generated dependencies of the
`@SpecObject` binder give it a read port. Its chooser and renderer get no such port.

## Run and inspect

Use the repository's Swift 6.4 toolchain, Python 3 with PyYAML and prepared
SpecificationCore sources. Run from the repository root. Choose an empty external
directory for `work`. On the local development Mac use the project's verified TB5
paths for SwiftPM build products and cache. Keep client and Developer builds separate.

```sh
sh Tools/prepare.sh
python3 -B Tools/check-parcel-proof.py "$work/run" \
    --scratch-path "$work/products" --cache-path "$work/cache"
```

The driver creates a disposable client at `$work/run/Examples/ParcelProof`.
It compiles the catalog, typed addresses and synchronous adapter into that client.
The default Developer scratch path is `$work/products/developer`. With
`--developer-scratch-path`, provide a separate path and reserve the full
`--scratch-path` for the client. Keep the private run directory local.
SwiftPM uses the checked-in dependency pins.

```sh
client="$work/run/Examples/ParcelProof"
node=".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0050.yaml"
bin=$(swift build --package-path Developer --scratch-path "$work/products/developer" \
    --cache-path "$work/cache" --show-bin-path)
"$bin/spec-proof" inspect "$client" "$node"
"$bin/spec-proof" verify "$client" "$node"
```

`inspect.json` joins the pinned criterion, scenario, Ontology paths, actor/action,
Swift type and symbol, passport binding, read capability and test. The Swift anchor
revision is the full `sha256:` content digest of Label.swift. It identifies local bytes.
`spec-proof generate CLIENT NODE` emits typed Swift for this reviewed parcel profile.
The value type `Service` occurs twice. A consumer address carries a different
stage parameter from the choice address. The negative compilation checks swap them,
omit the reader, attempt to write through it and attempt to access it outside binding.
Against the built `ParcelKit` module, `swiftc -typecheck` must accept a valid read
and reject all five examples at the expected lines with the specified diagnostics.

`spec-proof verify` checks the staged index snapshot, including which test has
`@Test(.verifies(DispatchSpec.priorityMark))`. The driver takes a fresh snapshot
and xUnit result per execution and checks the test with `spec-index --client-report`.
The separate [SwiftProofBindings](../../Sources/SwiftProofBindings/Addresses.swift)
product exposes `SwiftProofNode.load`, `criterion(at:)` and `scenario(id:)`.
The criterion and step pointers are zero-based addresses within one reviewed node revision.

## Explain a hidden input change

Open `generated.links.json` and select the attempt with `trial=masked` and
`mode=record`. The choice is 2 (express), the supplied service is 1 (standard),
and the mark is 20 (EXPRESS). The template overrides what was supplied. An application
tap reads the job's storage at renderer entry, before display. The first mismatch
is `consumer_input`. The test separately asserts the correct rule, the unexpected
input and the expected print. A deliberate change to the projected member makes
that test fail with `untrusted_projection`.

Each links file joins a fresh test report to the run's mapping, catalog, flow,
source and observed links. Follow `operation`, `call`, `event` and `after` within
that attempt. The journal checks the actual return and parent references before
explaining the transfer. The negative control splices in an equal mark from another
call. With `loseArgument`, the drop callback preserves the missing point's identity
and has no projected code. The output still follows that point. The test retains
the renderer witness separately and classifies the transfer as missing evidence.
With `disabled` even the projections stay idle. A refused load ends before entry.
UUIDs stay in private per-run files. Cross-build comparisons use stage names,
losses, observed codes, findings and application effects.

`report.json` includes the real product and composition hashes of the local and
remote reader builds. For split Linux builds it records separate digests for
`ParcelChecks-test-runner` (`runner`) and `ParcelChecks.so` (`artifact`).
Only the default provider selection changes in Run.swift.
Both builds retain the same rule and generated call. Seven cases in three modes
cover priority, ordinary, remote cache, two pieces, substitution, changed mark and
refusal. A separate disposable predicate fault selects standard for two pieces.
The report compares generated and [explicit](Controls/Explicit.swift) paths for
the full matrix, including the faithfully transferred wrong choice. The driver
refreshes pins only on its disposable fault clients.

## Reproduce the authoring inventory

To reconstruct an initial candidate in a new folder, run the following from
the repository root. Add `--compare` for a byte check against the four reviewed
files. The helper uses the three JSON inputs of the existing Dispatch example, the
node, the domain package and the Swift application and test symbols. The profile
supplies three owner values and three read-port values. The driver first constructs
the candidate and then compiles from the independently reviewed files. A clean-start
control repeats setup with the reviewed outputs absent. The helper checks stale
inputs, ambiguous owner selection and overwrites in disposable copies.

[Candidate selection](../../Tools/parcel_setup.py) has one parcel profile. It
checks the SHA-256 of Dispatch's mapping, the SpecGraph node, the domain package,
Label.swift and LabelTests.swift. It follows the plan and passport digests from the
mapping. Within those bytes it requires exactly one acceptance entry
containing “masked input change” and one scenario titled “Detect a changed argument
behind the expected word”. It joins relation subjects ending in `Selector`,
`Renderer`, `Composer` and `Binder` to three observation slots and a read action.
It extracts Swift names with narrow patterns for free functions, a macro immediately
before a struct and a verification trait immediately before a test. Changing a name
or signature in another project requires reviewing those rules and pins. The
compiler check and independent snapshots follow this extraction.

The candidate inventory compares those six new values against 34 distinct legacy
identifiers, relation names and site codes by exact equality. There are zero hits.
It reconstructs three role joins and four byte-identical files. The profile still
costs a maintained [helper](../../Tools/parcel_setup.py), five direct pins, a plan
and passport digest chain and a human choice of join rules. A new profile needs
its own review of terms, symbols and criterion. The example uses an existing
Dispatch passport, with the initial cost of that upstream passport outside this
migration.

```sh
python3 -B Tools/parcel_setup.py "$work/candidate"
```

Review the [terms](Ontology/README.md), Swift entry points, independent criterion
and expected results. Select the owner and read capability. Review the passport,
plan, mapping and [address selectors](Proof.json) before generating. Rebuild from
the same reviewed bytes by rerunning the command with a fresh output directory.
The check removes its own generated files, regenerates, compares their bytes and
executes the same test again. No manual joins or language model are part of that
replay.

`report.json` under `work` counts nonblank lines excluding standalone Swift
`//` comments, by source and test file, manifest, lock file, reviewed declarations,
driver and generated file. The explicit path replaces the entire generated
adapter with a handwritten version. Both use the same typed references and SDK.
The count of `DecisionFlow.observe(` is zero in generated-path authored Swift
and one in explicit wiring. The test harness and witness are included. The
generated sources are tallied separately. The example has 325 authored Swift lines
including tests. The explicit path adds 27 lines for a total of 352. Both paths
use 46 emitted address and dependency lines.
Generation emits 65 adapter lines. The driver checks three planned and emitted
observation roles plus one binding owner. These counts describe the example at
the current pins.

The identifier inventory lists 17 quoted literals under `reviewed_references`.
It finds zero occurrences in authored Swift, including tests. The same identifiers
account for 45 quoted references across five reviewed inputs (343 lines).
These references, named Swift symbols, declarations and chosen dependencies
are part of setup. The original manual transfers, individual author actions,
model calls and tokens have no recorded counts.

This is local, provider-reported diagnostic output. Test success records that the
expectations executed, including deliberate negative controls. Admission and a
verdict on the BDD scenarios remain unevaluated. The application supplies the
entry witness. The compiled surface bounds this binding's reader access, with
no global isolation or physical printing claim.
