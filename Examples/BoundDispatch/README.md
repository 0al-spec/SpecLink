# Bound Dispatch

A priority order should reach the renderer with express service. A template can still print EXPRESS after a standard job reaches it. This fixture compares the received job with both the original order and the recorded decision.

For an author-defined binding start with [SpecObjectFlow](../../Experiments/SpecObjectFlow/README.md).
Both use this signature check and the same recording and witness controls.

## Run from the SpecLink root

Use the Developer toolchain and a new directory. SwiftPM scratch and cache default to that directory. The runner also accepts --scratch-path and --cache-path.

~~~sh
work="$(mktemp -d)/observations"
python3 -B Tools/check-flow.py "$work"
client="$work/Examples/BoundDispatch"
cat "$client/Sources/ParcelKit/Flow.generated.swift"
cat "$client/operations/masked/use.json"
cat "$client/operations/choice/handoff.json"
cat "$client/operations/refused/refusal.json"
~~~

The runner first exercises [RouteObservation](../RouteObservation/README.md) with its explicit and generated interfaces. It then stages this SwiftPM package with the sibling Developer tools, the dependency lock and a separate [Dispatch reviewer](../Dispatch/Sources/ParcelReview/Review.swift). It reuses the Dispatch passport, plan, mapping and priority question, updating the local fixture identities and dependent digests. The work directory holds generated Swift, requests, mutations and reports.

The local revision is the first 40 hex digits of SHA-256 over a sorted JSON inventory of source digests, including the driver, providers, domain code, reviewer, tests, manifest, lock and binding declaration. The legacy delivery.git_sha field carries this synthetic fixture identity. It identifies local inputs only. The request also carries the executable digest. These local comparisons have no release or admission authority.

## How the four positions reach the adapter

The local catalog assigns three roles to Swift symbols. [Label.swift](Sources/ParcelKit/Label.swift) supplies the types directly through function signatures. Start with the header of Flow.generated.swift. Each row names a role, the relative Swift file, the symbol and the selected position.

| Type needed | Swift declaration in the implementation target | Type here |
| --- | --- | --- |
| Request | Argument 1 of chooseService | ParcelOrder |
| Decision | Result of chooseService | Service |
| Consumer input | Argument 1 of renderLabel | PrintJob |
| Output | Result of printMark | Mark |

For example, the chooser gets a ParcelOrder and returns a Service. The binding turns the chosen Service into a PrintJob. The adapter reads job.service immediately before renderLabel receives that same job. The printer returns a Mark. The [mapping input](binding.json) explicitly names service and the templates read port. A type-correct alternative such as displayed can conceal a substitution. The renderer witness checks the chosen projection independently.

Run.swift decodes the order into ParcelOrder and passes it straight to observe. The private enum _DispatchSpecRoles in the generated file binds each free function to an explicitly typed @Sendable reference outside the adapter. A renderer method added by an extension of the adapter cannot take the place of renderLabel in this fixture. The pinned target and these lexical checks cover the supported declarations. Swift remains responsible for name lookup and type checking.

With spec-index on PATH, run these commands in the staged client prepared above. Use the same SwiftPM scratch, cache and package options as your build. SwiftPM describes target membership and SwiftSyntax reads the top-level declarations.

~~~sh
cd "$client"
swift package describe --type json > package.json
spec-index --emit-flow . package.json Catalog.json mapping.json Sources/ParcelKit/Flow.generated.swift
~~~

Use `spec-index --emit-flow --help` to see the example before generating. Refresh the package description after SwiftPM source membership changes. The indexer checks the supplied catalog and mapping against passport.json and plan.json under the given root. The snapshot and report commands still check the local Catalog.json and mapping.json files. The catalog-only command `spec-catalog emit-flow` continues to support the four conventional names in [RouteObservation](../RouteObservation/README.md).

To migrate, review the old adapter and move it outside the target. Remove the three conventional aliases when the signatures already carry the same information. Refresh package.json, regenerate, build and test. The new adapter belongs to the generator in its entirety. Regeneration can overwrite a regular file bearing this command's marker. The indexer refuses ordinary Swift files, symlinks and the older generator's shared header.

Each role needs a unique visible top-level synchronous function in the selected implementation module. Give it one unlabeled positional argument and an explicit result, both using simple unqualified ASCII type names. The indexer rejects overloads, conditional declarations, generic functions, effects, optionals, tuples and default arguments. The binding can still throw. Swift checks type compatibility, provider interfaces, member access and the raw-value vocabulary. The SwiftPM description and local declarations identify fixture inputs only.

## Authoring surface

- [Label.swift](Sources/ParcelKit/Label.swift) contains the domain functions, read protocol, the ParcelOrder struct, decision annotation and body of the binding object. The caller supplies a reader. A helper reads through that port. The chooser receives only the order.
- [binding.json](binding.json) supplies the optional client.bind in the existing mapping. This one port belongs to the generated Binding. The decision site has empty ports and requires. The input member projects a decision from the typed job before the renderer applies its template. Decision and output use UInt32 raw values.
- [Run.swift](Sources/ParcelKit/Run.swift) wires two implementations, controls faults and owns recording policy, sink, vocabulary, event transport and test witnesses. The regular call is try flow.observe(input, recording: recording). Direct composition serves as a negative control. The SDK emits the dependencies, operation, DecisionRecording, projections, links and field references.
- [LabelTests.swift](Tests/ParcelChecks/LabelTests.swift) binds one Swift test and supplies a filter control. [trial.py](trial.py) assembles the declarations, builds the products, runs the indexer before and after testing, fixes questions before execution and calls the reviewer.

## Controls

Every priority order requires express. The fixture deliberately mishandles multi-piece orders. The standard case checks vocabulary separately. The reviewer compares each observation with a fixed expectation. The local handoff check also follows operation, invocation and both parent links, then compares actual decision, received service and returned mark.

| Case | Observation |
| --- | --- |
| correct, standard | Both vocabularies round-trip. |
| choice | A two-piece priority order selects standard. The input and mark preserve that wrong decision. |
| masked | Standard reaches the renderer. The override still prints EXPRESS. |
| output | The renderer receives express and the return alone differs. |
| gap | Only the consumer input drops. |
| off, direct | Both return the expected word with empty journals. A prior request expects one call. Silence alone cannot identify the cause. |
| refused | A separate refusal question checks one failed read, unchanged state, zero renders and writes, and a decision alone. |

A second build projects the displayed service from the same job. It type-checks and can hide the masked fault. A witness reading independent storage at renderer entry rejects the projection. The port limits direct access through generated dependencies. The client owns interface semantics, provider behavior and the trusted witness. The local checks make no claim about global effects, observation authenticity or delivery.

The explicit [Dispatch](../Dispatch/README.md) path hand-writes observation closures, role dispatch and parent links. The bound path adds one member, a port declaration, a domain request, a narrow protocol and binding logic. Both retain the profile, vocabulary, transport and scenario assertions. This fixture adds witnesses, compile-fail probes and client staging. No net time saving has been established.

Each fresh run preserves client choices in the pinned inputs and driver. The author still reviews field semantics and read authority, selects concrete implementations, maintains the role signatures, projection witness, test binding, independent expectations and transport. The script repeats assembly, digest updates, source checks, catalog and flow generation, builds, two test selections, request creation, nine ordinary executions and review. A tenth execution challenges the input projection in a separate build. Source snapshots check declarations inside the selected targets. A filtered test produces its own no_result even when the runtime report is consistent.
