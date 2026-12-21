# Core 3 · One decision across suspension

[Call boundaries](../../drafts/SPECLINK-SPEC-0012.yaml) · [Implementation](../../../../Sources/SpecLinkRuntime/DecisionRecording.swift) · [Consumer tests](../../../../Tests/SpecLinkTests/DecisionRecordingTests.swift)

A selector returns coast. A binding accidentally switches the argument to
valley. The consumer returns coast regardless. A queue that accepts all three
samples sees codes `1, 2, 1`. Passing `nil` in place of the recording skips all
three projections and returns the same value.

```swift
import SpecLink

enum Road { case coast, valley }
struct Request { let road: Road }
struct Response { let road: Road }

func run(offer: @escaping @Sendable (DecisionSample) -> Bool,
         dropped: @escaping @Sendable (DecisionPoint) -> Void) async -> Response {
    let recording = DecisionRecording<Road, Request, Response>(
        decision: { $0 == .coast ? 1 : 2 },
        input: { $0.road == .coast ? 1 : 2 },
        output: { $0.road == .coast ? 1 : 2 },
        offer: offer, dropped: dropped)
    return await DecisionFlow.observeAsync(recording,
        decide: { .coast },
        bind: { _ in Request(road: .valley) },
        consume: { _ in Response(road: .coast) })
}
```

Use `DecisionFlow.observe` for synchronous calls. The original `run` callbacks
remain available to existing providers. A caller chooses pure projections to
a small numeric vocabulary. The sample carries only the code and typed point.
The application owns the mapping and must review which codes it releases.

## Follow a call

A recording owns an operation UUID. Every call generates a separate call UUID
and an independent event UUID as each boundary is reached. The input receives
a typed decision reference. The return receives a typed argument reference.
`DecisionPoint.follows` compares the exact reference including operation and
call. It never compares timestamps or values.

The callbacks run inline. Buffer locally and return quickly. A false `offer`
calls `dropped` with metadata only. Subsequent samples keep the original link.
A host can therefore show the missing argument even when a return is present.
The verifier still requires a passport, profile, run identity and original
provider envelopes. A sample alone does not constitute an admitted observation.

## Controls

- Two operations making the same choice resume in reverse order at one actor.
  Repeat with one operation reused by both calls. Crossed references fail.
- A task group runs 64 equal calls across suspension points. Grouping by call
  identity yields 64 independent triples.
- Throw from each application stage with recording disabled, enabled and
  rejecting every sample. Sync and async paths preserve the same error.
- Cancel a suspended consumer that propagates cancellation, then one that
  completes successfully. Only the latter produces a return observation.
- A [synthetic Route control](../../../../Tests/SpecLinkTests/ObservedUseTests.swift)
  puts real call references into synthetic envelopes. A dropped input yields
  `missing_evidence` at the consumer. The original application still returns.

The API preserves the caller's isolation and does not insert cancellation
checks or create child tasks. It makes no claim about remote delivery, automatic
cross-process propagation, buffering durability or observation overhead.
