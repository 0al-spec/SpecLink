# Bound Dispatch

A priority order should reach the renderer with express service. A template can still print EXPRESS after a standard job reaches it. This fixture compares the received job with both the original order and the recorded decision.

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

## Authoring surface

- [Label.swift](Sources/ParcelKit/Label.swift) contains the domain functions, read protocol, one request type and three Flow aliases, decision annotation and body of the binding object. The caller supplies a reader. A helper reads through that port. The chooser receives only the order.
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

The explicit [Dispatch](../Dispatch/README.md) path hand-writes observation closures, role dispatch and parent links. The bound path adds one member, a port declaration, one request type and three aliases, a narrow protocol and binding logic. Both retain the profile, vocabulary, transport and scenario assertions. This fixture adds witnesses, compile-fail probes and client staging. No net time saving has been established.

Each fresh run preserves client choices in the pinned inputs and driver. The author still reviews field semantics and read authority, selects concrete implementations, maintains the Swift type aliases, projection witness, test binding, independent expectations and transport. The script repeats assembly, digest updates, source checks, catalog and flow generation, builds, two test selections, request creation, nine ordinary executions and review. A tenth execution challenges the input projection in a separate build. Source snapshots check declarations inside the selected targets. A filtered test produces its own no_result even when the runtime report is consistent.
