# SpecLink macro roadmap

Draft for review against [252485f](https://github.com/0al-spec/SpecLink/tree/252485fa2b5b24f359ad0b9abcf63f05a506b914). This complements [Core MVP](../.specgraph-workspace/docs/proposals/0007-core-mvp.md). It proposes no change to the canonical graph, public API or evidence admission.

## What the author should have to write

A developer chooses the requirement that a declaration implements and the obligation that a test checks. The build supplies the typed names, dependencies and observation points. The application supplies domain logic and adapters. A reviewer can follow a criterion to its implementation, the actual test result and the observations for one operation.

These are existing declarations from the [Route implementation](../Sources/RouteExample/RouteExample.swift) and [test target](../Tests/RouteTests/RouteTests.swift), shown together.

```swift
@SpecObject(RouteSpec.selection)
public struct RouteSelector: Sendable {
    public func callAsFunction(_ candidates: [Candidate]) -> Route? {
        let available = PredicateSpec<Candidate> {
            $0.isPassable && deps.roads.isOpen($0.route)
        }
        return candidates.first(where: available.isSatisfiedBy)?.route
    }
}

@Test(.verifies(RouteSpec.firstAvailable))
func picksFirstAvailable() {
    let candidates = [
        Candidate(.hills, isPassable: false),
        Candidate(.coast, isPassable: true),
        Candidate(.hills, isPassable: true)
    ]
    #expect(selectRoute(candidates) == .coast)
}
```

The site and the obligation have different names and identities. The [pinned catalog](../.specgraph-workspace/docs/proposals/0001-pinned-catalog.md) supplies their context. A matching name alone cannot link a passport criterion to a SpecGraph acceptance item.

## How the design evolved

Reconstruction from the shared discussion *SpecLink - Swift* and its companion SpecLink-Objects.zip (SHA-256 `83318e84f047f36b0741a1a109401a1e683866ca90958b466938b5645215515f`). The discussion explored alternatives. The archive establishes which ones became Swift declarations.

| Design question | Earlier sketch | Archive and current implementation |
| --- | --- | --- |
| How does a function identify its contract? | String IDs in `@SpecScope`, or a combined `@Contract` | A typed site in `@Implements` for static indexing or `@SpecScope` for indexing and entry recording. Pick one per free function. |
| How does a test refer to a criterion? | Separate `@Verifies` | Swift Testing's `@Test` takes a SpecTesting trait, `.verifies(...)`. The test still needs to run. |
| How do we check before and after a call? | `@Requires`, `@Ensures`, or parameters of `@Contract` | No generated precondition or postcondition checks. A hand-written SpecificationCore predicate can evaluate a rule today. |
| What may the code do? | `@Effects` and `@Forbid` | Generated dependencies constrain calls through the supplied ports. Global APIs and adapter internals remain outside that guarantee. |
| How much should an object repeat? | Move declarations already present in SpecGraph behind one `@SpecObject` | Dependencies and automatic entry instrumentation for the single callAsFunction operation exist. State invariants and general effect checks remain open. |

Both snapshots declare the same three [SpecLink macros](../Sources/SpecLink/SpecLink.swift) and the same [test trait](../Sources/SpecTesting/SpecTesting.swift). The implementation has since added a catalog digest to numeric keys and source coordinates to observations. The missing work concerns what a binding can generate and check. Restoring every spelling would duplicate contract data.

The later suggestions `@OntologyEntity`, `@Decision`, `@Consumes` and `@Produces` are separate design options. None is a prerequisite for this roadmap.

## What the tools establish today

1. The [indexer](../Sources/SpecIndex/SpecIndex.swift) reads supported source shapes. Its current boundary includes free functions and the callAsFunction entry of a top-level SpecObject. The earlier example placing Implements on a service type exceeds this coverage.
2. The [object macro](../Sources/SpecLinkMacros/SpecLinkMacros.swift) supplies dependencies and applies SpecScope to the operation. The [injection checks](../Tools/check-injection.sh) reject an absent network port and writing through a read-only road interface. The scenario's `requires: [roads.read]` expresses a dependency. A predicate on a candidate is a different contract.
3. [SpecRuntime.withOperation](../Sources/RouteDemo/RouteDemo.swift) supplies an operation and sink. Entry records establish invocation only. A test binding, an xUnit outcome and a runtime hit answer different questions.
4. [DecisionRecording](../Sources/SpecLinkRuntime/DecisionRecording.swift) supports explicit projections at decision, consumer input and output. [Decision use](DecisionUse/README.md) requires linked observations. Automatic function entry cannot recover those values. A matched report still needs an independent admission decision.

## Delivery sequence

Each stage proposes a separate review. Preserve the public catalog and report behavior for existing scenarios. Record unsupported cases explicitly.

| Stage | Deliverable | Acceptance and negative control |
| --- | --- | --- |
| M1 · Author experience | One consumer fixture tracing an existing Route criterion through a typed declaration, a test result and an operation. Compare the three declaration styles in separate builds. | Static-only yields a binding without a hit. Scope and object each yield exactly one hit per instrumented invocation with an active sink. Filter out the test and keep its binding visible with no result. Reject a foreign catalog with the same numeric code. |
| M2 · Executable contract | Map one declared precondition and one postcondition to typed SpecificationCore rules. Generate the checks through the existing object binding. | A valid request returns the expected route. An ineligible selected route violates the postcondition. An unbound required rule fails preparation. First agree on rejection behavior, thrown errors and which state may be captured. |
| M3 · Decision use | Generate adapter wiring for one explicitly mapped decision and consumer while retaining the explicit recording API as a control. | For the same inputs compare both reports. Select coast, pass valley, return coast. Require an input contradiction even though output matches. Remove the input observation and require a gap. Disable recording and verify zero projections. |
| M4 · Effects and invariants | Model one forbidden effect and one before/after invariant with a declared analysis boundary. | Distinguish access via a missing port, direct global access and a hidden write inside an adapter. Report any unexamined path as uncovered. Detect an observed state change even if the returned route is correct. |

For M1, record the spec revision, passport binding, catalog digest, Swift symbol, test selection and result, operation identity and observed boundary. Use the existing Route tools in [the API guide](../SpecLink-API.md). Keep the trace local. No telemetry backend is required.

**Decision requested** — start with M1 and retain the three existing macros plus the test trait. Add a new author-written annotation only when two legitimate implementations sharing a contract need a distinction the catalog cannot express.
