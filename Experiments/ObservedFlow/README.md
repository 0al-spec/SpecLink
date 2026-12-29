# Observing a dispatch with a compiler macro

This experiment compares two local SwiftPM clients of the same pinned SpecLinkRuntime.
Start with [Dispatch.swift](Sources/ParcelKit/Dispatch.swift).
Binding owns the read port. The chooser receives only an order.

~~~swift
struct Binding: Sendable {
    let templates: any TemplateReading
}

let dispatch = #observed(DispatchSpec.self,
    decision: chooseService, bind: Binding.callAsFunction,
    consumer: renderLabel, output: printMark, input: \.service)
~~~

The call site is `try dispatch.observe(input, using: binding, recording: policy)`.
The Swift type checker infers the request, decision, owner, consumer input, intermediate value and return
from these references. For this fixture it finds ParcelOrder, Service, Binding, PrintJob, Service and Mark.
Swift can link any compatible pair of business types at the intermediate edge.
The macro definition restricts decision and output to UInt32-backed RawRepresentable values.
The fixture explicitly chooses service before renderLabel applies its template.

## Read the expansion

[Observed.swift](Sources/ObservationMacros/Observed.swift) is a compiler expression macro.
It splices expressions and never opens files. The compiler dump in `expansion.swift` includes this call
(the formatter expands short closures across several lines).

~~~swift
return try DecisionFlow.observe(recording, decide: { flow.decision(request) },
    bind: flow.bind(owner), consume: { flow.output(flow.consumer($0)) })
~~~

The same expansion constructs DecisionRecording with decision, input key path and output projections.
It passes the generated catalog's typed roles to the transport and uses the client's per-operation sink.
[Expression.swift](Sources/ParcelKit/Expression.swift) declares the expression macro in this client.
Both comparison packages stage [Observation.swift](../FlowChecks/MacroSupport/Observation.swift)
in the ParcelKit target. This shared file supplies generic storage, policy, link validation
and the envelope adapter. Disabled recording supplies nil. A thrown binding stops after the decision.
The binding's loadTemplate helper and read protocol remain domain code. The client owns the UInt32 vocabulary and transport.
[fixture.patch](fixture.patch) shows all edits to the staged #56 driver, domain file and tests.

## Reproduce from the repository root

Use the macOS Debug toolchain with Swift 6.4, Python 3.10+ and patch. Supply a new external directory.
An ordinary first run needs access to the package sources pinned by [Developer](../../Developer/Package.resolved).
The staged package adds SwiftSyntax to the manifest using the same pin. The manifest is an overlay assembled in WORK.

~~~sh
WORK="$(mktemp -d)/flow"
python3 -B -m Experiments.FlowChecks "$WORK" --suite observed
~~~

The [shared harness](../FlowChecks/README.md) stages the indexed reference and the expression
client independently. The [oracle](../FlowChecks/oracle.py) checks both cases under the same
identity, review and test rules. Paths below are relative to WORK/dispatch.

| File | Check |
| --- | --- |
| observed/expansion.swift | Actual compiler expansion |
| observed/resolved.json | Inferred types, declaration references, invocation, member and port |
| comparison.json | Same semantics across two builds after checking each run's own identities |
| indexed/Examples/BoundDispatch/operations | #56 raw events, requests, reports, snapshots and xUnit |
| observed/client/Examples/BoundDispatch/operations | Same artifacts from the observed client |
| observed/ParcelKit | Producer saved before any fault injections |
| observed/client/Examples/BoundDispatch/projection-control/resolved.json | Freshly pinned alternative accepted by the static check |

## What is checked where

- The runner and CLI still stage the passport, plan and mapping, generate Catalog.json and emit Catalog.generated.swift.
  DispatchSpec.selection and DispatchSpec.priorityMark bind chooseService and printsExpress() to priority-service.
  spec-index --emit-flow checks SwiftPM membership, declaration shapes, the local catalog and mapping.
  Its Reference.swift stays outside every target. The macro executable compiles without Flow.generated.swift.
- [the Swift AST check](../FlowChecks/macro.py) separately type-checks the current SwiftPM client sources with the built plugins,
  the Debug SWIFT_PACKAGE and DEBUG conditions and macOS 15 deployment target. It reads resolved symbols under
  the rewritten expression in the compiler dump. The check covers declarations, the invocation's reference
  list, the member and one stored reader passed directly to loadTemplate inside Binding.callAsFunction.
  This is a narrow Swift 6.4 dump check. The text format is toolchain-specific. Shape drift fails the trial.
  It does not attest the executable or prove arbitrary control flow and authority. SwiftPM, the checked
  fixture and compiler plugins remain trusted. Source digests are checked before and after the mutations.
- At runtime the producer verifies the actual Catalog.json bytes against the compiled roles and
  the mapping against the catalog before using its two parent field names. The source revision is
  the trial’s synthetic local identity. Replacing the producer and its inputs together is outside this check.
- [ParcelReview](../../Examples/Dispatch/Sources/ParcelReview/Review.swift) independently evaluates the
  prepared question. A separate handoff check tests agreement, including cases where the original decision is wrong.
  The witness reads actual storage on renderer entry. A type-correct key path can still lie.
  Local runtime evidence remains provider_reported, admission not_evaluated.

## Expected observations

| Operation | What the independent reviewer or separate refusal check sees |
| --- | --- |
| correct, standard | Three linked events with the expected vocabulary |
| choice | Incorrect standard decision on a two-piece priority order, matching handoff, mismatches at 1, 2 and 3 |
| masked | Express decision, standard job, EXPRESS label. Mismatch only at consumer input |
| output | Express received, STANDARD returned. Mismatch only at output |
| gap | Decision and output retained, one drop, missing input |
| off, direct | EXPRESS and no events. The request predates invocation. Silence cannot distinguish the two causes |
| refused | One read, decision alone, explicit failure, zero renders or writes, label unchanged |

The bound test passes. The filtered run reports no_result for the bound criterion.
[check.py](check.py) separately changes the macro argument and the actual plugin's consumer call,
substitutes a different valid key path, miswires a binding, tests unauthorized access and changes
the runtime catalog or mapping. A fresh catalog and matching projection to displayed pass static checks,
then invalidProjection at renderer entry stops publication of the misleading input. The first event survives.

## Authoring cost for this fixture

- The [baseline](../../Examples/BoundDispatch/README.md) already needs zero flow type aliases.
  Both clients retain the business functions, throwing binding, independent witness, provider choice,
  transport, tests, passport, plan, mapping, two link names and binding.json.
- The author adds one three-line macro call with six arguments and one stored reader on Binding.
  The three free-function names repeat anchor symbols. The member, reader name and interface repeat the
  binding file. The catalog namespace repeats the mapping. The binding reference is an explicit selection.
  The binder remains a method on the owner. Its port is hand-written here. The capability's meaning and
  supplied implementation remain author decisions.
- Counting nonblank Swift lines excluding comment-only lines in the domain, driver, tests and Dispatch.swift
  yields 203 for #56 and 215 here. This excludes the unchanged reviewer and generated catalogs.
  The baseline adapter occupies 97 physical generated lines. The experiment adds
  94 physical lines of shared support, 14 of expression declaration and imports, 36 of plugin
  implementation, the staged manifest and the comparison harness.
  The measured version adds manual work. Its benefit is that the role selection fits next to the binding,
  with an inspectable expansion and compiler-inferred types.
