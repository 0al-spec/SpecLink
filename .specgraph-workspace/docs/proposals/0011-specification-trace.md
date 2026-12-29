# 0011 · SpecificationTrace for SwiftProof

**Accepted architecture for SpecLink.** The [adoption record](../reviews/specification-trace-adoption.md)
links the original proposal and [draft](../drafts/0011/SPECLINK-SPEC-0051.yaml)
to the decision to extract [SpecificationTrace](https://github.com/SoundBlaster/SpecificationTrace).
A reviewer should be able to follow one rule evaluation through a decision
to the argument a consumer received and the result it returned. The reviewer
should see precisely where that account stops.

This extends [Executable Intent](0010-executable-intent.md). The first
[canonical check](../../specs/nodes/SPECLINK-SPEC-0051.yaml) refines
[Inspect an operation](../../specs/nodes/SPECLINK-SPEC-0039.yaml).
SwiftProof names the intended family here. Each project decides its own changes and releases.

## The missing link

A synthetic gate controller must return `closed` for `deny`. A local bridge
tried two ways to reach that decision and two calls per decision.

| Engine resolution | Selected value | Actual consumer input | Controller return | Independent comparison |
| --- | --- | --- | --- | --- |
| accepted | deny | deny | closed | agrees |
| accepted | deny | deny | open | return contradicts the rule |
| fallback | deny | deny | closed | agrees |
| fallback | deny | deny | open | return contradicts the rule |

The engine accepted a prediction or used a fallback. Both yielded the same
domain value. The application supplied a common operation ID and passed the
selected value to SpecLink after `await`. Each call had its own three linked
events. The ID grouped records, but no reference bound the engine's precise
resolution to a particular SpecLink decision event. Swapping the two equal
values would be invisible to a value comparison. These four rows describe the
existing bridge. The new association below remains to be tested.

The proposed check must also catch `deny → allow → closed`. A matching return
can hide a changed argument. Even a fully agreeing row describes one call.
A controller that always returns `closed` needs the independent `allow`
control. Physical movement of the gate requires its own observation.

## What moves

| Current source | Extract into SpecificationTrace | Keep with the producer |
| --- | --- | --- |
| SpecificationCore 2.2.0 [timeline][timeline] and [recorder][recorder] | One definition of the monotonic timeline and position, span IDs, nesting and generic recording storage. | The `Tracing` trait, evaluation wrappers, macros, suppression and the meanings of satisfied, skipped, failed and other rule outcomes. |
| SwiftDecision 0.9.0 [session and collector][session] | Generalize the per-invocation session, checkpoint collection and merge of points with completed spans. Provide immutable snapshots including the observed prefix on error. | The engine, policy, lifecycle stages, typed outcomes and [public snapshot view][snapshot]. Keep `DecisionResult.orderedTrace` and failure callbacks as clients of the package. |
| SpecLink [recording][recording] and [delivery][delivery] | Nothing from the evidence protocol. A separate adapter joins native references to trace records. | `DecisionFlow`, typed call and event identities, message witnesses, the FeaturePassport journal and its verifier. |

SwiftDecision already imports the timeline from SpecificationCore. Moving
only its private session would leave the new package dependent on the rule
engine. Copying the timeline would create two incompatible Swift types.
Use one owner for each shared type and keep source-compatible facades where
clients already import them. Test old import sites and mixed imports.

```text
Dependency arrows point to the imported module.

SpecificationCore (Tracing) ────────────► SpecificationTrace
SwiftDecision ─────────────────────────► SpecificationTrace
SwiftDecision ─────────────────────────► SpecificationCore (Tracing)

Optional SpecLink trace adapter ───────► SpecificationTrace
                                └──────► SpecLinkRuntime
Optional telemetry adapter ────────────► SpecificationTrace + exporter SDK
```

The new package has no external package dependencies, application models,
macros, network transport or verification policy. Put the SpecLink adapter
in a separate package manifest so the [runtime installation][runtime]
still resolves on its own. A plain Swift function or a SpecificationCore
rule can publish a selection without installing SwiftDecision. A client of
SwiftDecision can inspect its own snapshot without installing SpecLink.

## The shared API surface

Keep three concepts in the base package. Names here describe proposed roles.

- A `TraceSession` gives one operation an explicit scope and a timeline.
  A producer can open and finish a span or mark a point. Each write returns
  an opaque, stage-typed reference or an explicit recording loss. The
  producer can finish its business operation in either case.
- A `TraceReference<Stage>` identifies one occurrence. Producers retain
  stage-specific types for rule, resolution and use. A parent expresses
  nesting. An explicit link names the predecessor of a handoff. Adjacent
  marks imply neither relationship.
- A `TraceSnapshot` exposes immutable records, incomplete spans and loss
  counts. A producer may read an invocation prefix without closing the
  shared operation. Its own adapter restores its native view.

A business value belongs to its producer and consumer. Their typed carrier
keeps a value together with its origin in memory. The base package never
stores the value. If an origin is lost or tracing is off, the same carrier
can still deliver the value and report that distinction without a sentinel.

## How one result travels

Before execution, resolve the [passport and plan](0005-decision-use.md),
including the criterion revision, site, approved projections and expected
uses. Allocate one operation and a distinct producer invocation for each
attempt. Declare which invocation each expected use may consume. The
association must exist before inspecting results, even for two retries
inside the same operation.

```text
scope A
  invocation P
    policy evaluation E                 completed, unsatisfied
    engine checkpoint R ← E             resolved via fallback
    typed selection from R              deny
      ├─ use U1 → decision D1 → argument I1 → return O1    closed
      └─ use U2 → decision D2 → argument I2 → return O2    open
```

1. **Order.** A session owns a thread-safe timeline. Marks have a strictly
   increasing local sequence and monotonic elapsed time. Keep both ends of
   a span, its recorder-local parent and its outcome. Sort points and span
   starts for display. A skipped branch never ran. Keep unpositioned legacy
   events separately. Never order independent sessions by time or sequence.
2. **Rule use.** Where the plan names a governing rule, carry the completed
   evaluation reference alongside its result into the branch that actually
   reads it. At resolution, link to that occurrence. In this example the
   acceptance policy returned false and the caller supplied a fallback.
   A nearby validation with the same Boolean is a different observation.
   A skipped or unfinished rule cannot supply a result. Keep older snapshots
   readable with an unknown rule origin. A plain producer that declared
   no governing rule owes no such link.
3. **Origin.** The producer mints a scoped resolution reference at the
   actual terminal checkpoint. It carries that reference with the typed
   selection through mapping and suspension. The adapter that maps an engine
   index to a domain value preserves the reference and projects the selected
   value at that boundary. `accepted` and `fallback` say how the engine
   resolved. Neither tells the reviewer which value was selected.
4. **Use.** Open a distinct native call for each declared use. At the actual
   decision callback bind its native choice reference to the delivered
   selection. Record the actual bound argument before consumer code can
   mask a change, then the actual return. Reuse the existing typed
   `after` links. Fan-out shares the resolution only. Each use has its own
   call, events and expected site. In the first adapter, create one
   `DecisionRecording` per use. Its offer closure captures that use's
   origin, observes the native choice and forwards the sample. Return the
   journal's acceptance independently of diagnostic loss. Never look up
   the last decision on a shared recorder.
5. **Check.** Validate origin and links first. Independently compare the
   selected projection with the decision, the decision with the argument
   under the declared binding, and the return with the expected behavior.
   A correct handoff can still deliver a wrong choice. An independent rule
   or witness is needed to check the choice or a faulty projection.

Keep the expected association and the observed origin independent. A use
must read the origin from the carrier it received. Copying the expected
producer onto the observation would make the swap test pass falsely.

The local adapter keeps a correlation record for each use. Its key includes
the pinned run, build, passport and plan, operation, expected use and
producer invocation. Its endpoints are `(session, invocation, resolution)`
and the native `(operationID, callID, eventID)` of the choice. Keep a
trace-local reference distinct from the application's public IDs. Validate
the expected producer, stage and scope. Each use and native choice must
appear once. A resolution can recur only across its declared uses. Replacing
a resolution with a sibling's, duplicating a use or pointing at an input
instead of a choice invalidates that association. A missing endpoint leaves
a gap. Matching values, sequence adjacency, a current task, or a common
operation ID cannot recover it.

## What a Swift author supplies

The author supplies the decision, binding and consumer. A composition root
selects the recorder and expectation. This is an illustrative expansion
of one binding, with proposed names only.

```swift
let producer = operation.expectDecision(at: gate.choice)
let use = operation.expectUse(of: producer, at: gate.controller)
let resolution = try await engine.choice(request, tracing: producer)

return resolution.deliver(
    to: use,
    bind: makeCommand,
    consume: controller.apply,
    onAbstention: gate.withhold
)
```

A selection delivers its value and origin together. An abstention invokes
the explicit abstention path with no fictitious selected value or consumer
call. A thrown or cancelled stage propagates the original failure and keeps
only reached observations. A failure after selection preserves the earlier
selection. A separate application fallback needs its own producer.

Use the same adapter in explicit and generated wiring. The
[M10](../../specs/nodes/SPECLINK-SPEC-0050.yaml) experiment can derive sites
from a reviewed binding. Treat `@SpecObject`, `@Produces` and `@Consumes`
as candidate wiring in the gate experiment. Show the expansion, selected
ports and projected fields beside that binding. Require no hand-written trace events in domain code.
Prove the explicit path first. No new annotation or async code generator
is a prerequisite for this trial.

## Failure and trust boundaries

| Question | Source of the answer | If unavailable |
| --- | --- | --- |
| What ran, and in which invocation? | Optional position, span and checkpoint snapshot | Distinguish tracing off from a requested but incomplete trace. Report dropped records and the first missing link. |
| Did this selection reach this call? | Validated origin association and native decision reference | Withhold the cross-package explanation. Report foreign or ambiguous references separately from loss. |
| What did the consumer receive and return? | Independently retained SpecLink samples and the pinned verifier | A missing required input remains a gap even with a complete diagnostic trace. A contradiction in the journal stays visible even if tracing is off. |
| Was a message applied? | [M9](0009-async-decision-delivery.md) dispatch identity, read before filtering, receiver input and effect | Stop at the last observed boundary. An accepted send establishes no receiver effect. |
| Can the result be admitted? | A separate authority and policy | Local findings stay `provider_reported` with admission `not_evaluated`. |

Keep trace and journal switches independent. Reuse a witnessed sample at
its source, with separate delivery and loss accounting. A full diagnostic
buffer must never suppress the journal. The trace adapter cannot manufacture
a missing journal entry or change a verifier result. An optional
[OpenTelemetry adapter](0006-speclink-opentelemetry.md) can project approved
records. SDK span identifiers stay outside the evidence contract.

Use explicit, operation-local sessions. Close after all declared calls have
finished or the owner stops collection. Freeze the observed prefix and
report pending uses. Reject late writes to a closed session. Pass references
explicitly across tasks. A process default recorder cannot establish origin.
Use bounded storage, count drops out of band and perform no exporter I/O on
the application path. Disabled tracing performs no trace-only projections.
Preserve call counts, order of domain effects, return values and thrown
errors in every mode.

Project only approved site keys, local references and categorical outcomes.
Never copy prompts, feature payloads, free text, probabilities, arbitrary
rule names or exception messages into the shared view. Review the
projection independently. These references locate observations under a
trusted producer. They cannot authenticate a dishonest producer or prove
causality from agreement.

## Extraction and review

1. **Isolate the shared types.** Against the two pinned sources below,
   compare the existing ordered view with the extracted session on nested,
   skipped, thrown and concurrent evaluations. Check the earliest supported
   client toolchain and the `Tracing` trait both ways. Resolve one copy of
   the Swift types. Keep compiler plugins out of the new package.
   Record file origins and review the pinned [SpecificationCore license][sc-license],
   [SwiftDecision license][sd-license] and [notices][sd-notice] before moving source.
2. **Try the join in a separate client.** Run the synthetic gate with a
   plain Swift producer and with SwiftDecision. Check a fallback as well as
   an accepted selection. Deliberately cross references between equal
   decisions. Compare the results with and without diagnostics. Keep the
   root runtime installable alone.
3. **Review before wider adoption.** Compare explicit wiring with a generated
   binding, review the API and dependency cost, then consider a queue
   adapter and telemetry separately. Do not require those integrations
   for the first result. The shared package lives under
   SoundBlaster. Each project controls its own release schedule.

The [canonical node](../../specs/nodes/SPECLINK-SPEC-0051.yaml) retains the
following zero-based pointers from the original draft. Scenario IDs have
the prefix `SPECLINK-TRACE-0051-`.

| Pointer | Scenario suffixes | What would disprove the design? |
| --- | --- | --- |
| `/acceptance/0` | `IMPORTS`, `ORDER` | An extra engine dependency, duplicate type or lost nested result. |
| `/acceptance/1` | `RULE`, `FANOUT`, `CROSSED`, `REPLAY` | An equal result can stand in for a different rule, invocation or call. |
| `/acceptance/2` | `RETURN`, `MASK`, `GAP` | An agreeing endpoint hides the wrong argument or a missing observation. |
| `/acceptance/3` | `ABSTAIN`, `THROW`, `CLOSE` | A later observation appears for work that never ran, or changes a frozen snapshot. |
| `/acceptance/4` | `OFF`, `LOSS`, `PRIVACY` | Diagnostics affect behavior, evidence or disclosure. |

The local SpecDraft sketch `speclink` at `caa87385e6c24b3a8691053d73a4312e`
links `swiftdecision-question`, `swiftproof-trace-offer`,
`swiftproof-trace-request` and `swiftproof-trace-split`. The
[subsequent decision](../reviews/specification-trace-adoption.md)
accepts the architecture and adopts 0051. Implementation evidence and
admission remain separate.

[timeline]: https://github.com/SoundBlaster/SpecificationCore/blob/f2d4e528c1ee3f0d56d7c25fe1442d87c0d2dd27/Sources/SpecificationCore/Tracing/SpecificationTraceTimeline.swift
[recorder]: https://github.com/SoundBlaster/SpecificationCore/blob/f2d4e528c1ee3f0d56d7c25fe1442d87c0d2dd27/Sources/SpecificationCore/Tracing/SpecificationTraceRuntime.swift#L83-L137
[session]: https://github.com/SoundBlaster/SwiftDecision/blob/d98ebbc36f2d3df311790cb431a04cefbd64b36f/Sources/SwiftDecision/DecisionAPI.swift#L906-L952
[snapshot]: https://github.com/SoundBlaster/SwiftDecision/blob/d98ebbc36f2d3df311790cb431a04cefbd64b36f/Sources/SwiftDecision/DecisionAPI.swift#L158-L220
[recording]: ../../../Sources/SpecLinkRuntime/DecisionRecording.swift
[delivery]: ../../../Sources/SpecLinkRuntime/DeliveryRecording.swift
[runtime]: ../../../Package.swift
[sc-license]: https://github.com/SoundBlaster/SpecificationCore/blob/f2d4e528c1ee3f0d56d7c25fe1442d87c0d2dd27/LICENSE
[sd-license]: https://github.com/SoundBlaster/SwiftDecision/blob/d98ebbc36f2d3df311790cb431a04cefbd64b36f/LICENSE
[sd-notice]: https://github.com/SoundBlaster/SwiftDecision/blob/d98ebbc36f2d3df311790cb431a04cefbd64b36f/NOTICE
