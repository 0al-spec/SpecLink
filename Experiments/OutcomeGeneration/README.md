# Check the gate on an ordinary Swift call

A turnstile can acknowledge a command while its latch stays closed.
The [external client](Consumer/Sources/Consumer/Client.swift) imports
`Admission`. In a throwing `@MainActor` function, use the immutable
default action for a normal gate.

```swift
import Admission

@MainActor
func scan() throws -> AdmitReport {
    let request = TicketRequest(presentedAt: 99)
    let report = try Admit(request)
    return report
}
```

To inject a jammed gate, bind the action once in a local scope. Both
calls use that configuration. Each gets a fresh device, scope and journal.

```swift
@MainActor
func checkJam() throws {
    let Admit = AdmitAction(.jam)
    let request = TicketRequest(presentedAt: 99)
    let report = try Admit(request)
    let second = try Admit(request)
    precondition(report.scope != second.scope)
    precondition(report.receipt == .sent(true))
    precondition(report.verdict == .violated(.blocked))
}
```

The ticket expires at 100. The local binding leaves the default action
unchanged. Neither caller prepares a target, records probes or invokes
a separate check.

## Diagnose a result

[AdmitReport](Sources/Demo/Gate.swift) separates the first latch response
(`first`) from the most recent one (`last`). The verdict uses the first.
Inspect `transfer` to compare `decision` and `input`, and `receipt` for the reply.

| Model input | Transfer | Receipt | Expected verdict |
| --- | --- | --- | --- |
| `.jam` at 99, closed then open | aligned | `.sent(true)` | `.violated(.blocked)` |
| `.changedInput` at 100, deny → admit but interlock stays closed | changed | `.sent(true)` | `.met` |
| `.falseReply` at 99, opens | aligned | `.sent(false)` | `.met` |
| `.off`, no command | not sent | `.notSent` | `.unavailable` |
| `.missingFirst` at 99, later opening only | aligned | `.sent(true)` | `.unknown` |

Malformed readings throw an `AdmissionError`. For example, a reading
from another attempt produces `.scopeMismatch`.

## What makes the call checked?

The [#78 prototype](../../.specgraph-workspace/docs/reviews/spec-object-outcome.md)
required a separate `GateBinding.check` call. The [SwiftPM plugin](Plugins/OutcomeGeneration/plugin.swift)
now runs the [generator](Sources/OutcomeGenerator/emit.swift) with
`exportAdmit` enabled only for the gate in [bindings.json](bindings.json).
It emits the default `Admit` value and `AdmitAction.callAsFunction`.
`AdmitCommand`, `TicketDevice` and `GateBinding` stay internal. The
[raw command](Consumer/Negative/RawCommand.swift) and
[Boolean-only result](Consumer/Negative/Boolean.swift) examples should
fail to compile with an ordinary import.

The [public client checks](public_client.py) use `swift-symbolgraph-extract`
on the compiled `Admission` module. After filtering types, enum cases and
data properties, they compare four public entries by kind and path,
counting overloads. This catches extra methods that the negative examples
can miss. It cannot verify method bodies. See the [experiment report](../../.specgraph-workspace/docs/reviews/automatic-admit.md).

The handwritten [evaluateOutcome](Sources/Demo/Support.swift) fixes the
target before invoking `AdmitCommand`. [`@SpecObject`](../../Sources/SpecLinkMacros/SpecLinkMacros.swift)
supplies dependencies and an entry probe. The device records the first
latch response before the command returns. The evaluator checks the
readings and the public call returns the typed report.

The [binding checks](Sources/OutcomeGenerator/Binding.swift) cover two
specific adapters. The [TicketGate](../TicketGate/passport.json) L6 probe
references `GateKit.resultingState`. The sidecar selects the separate
`TicketDevice` model. This tests only part of `ticket-expiry`.
The [player](../PlayerResume/passport.json) presentation probe is L7 and
the passport requires L8. Local findings remain `provider_reported` with
admission `not_evaluated`.

## Run from the repository root

Use Swift 6.4, macOS 15 or later and Python 3.10+. Live playback requires
an unlocked Mac with a Metal display. The [lockfile](Package.resolved)
pins the SpecLink runtime to `d2f1b78d021ed47392e5c1f9238ee489efe5ab6d`.
The [Developer package](../../Developer/Package.swift) supplies the macro.
SwiftPM builds the plugin and handles SwiftSyntax automatically.

```sh
base="$(mktemp -d)"
python3 -B Experiments/OutcomeGeneration/check.py --live \
  --work "$base/work" --scratch-path "$base/scratch" --cache-path "$base/cache"
```

Keep all three paths outside the checkout and separate from one another.
The work and scratch directories must be new. The cache can be reused.
`--live` includes the local checks. Substitute `--local` to skip playback.
Read `report.json` under `--work`. Keep live artifacts private for at most
one day.

**Live video.** [VideoDevice.perform](Sources/Demo/Video.swift) sends
`Ready` with the fixed target, then returns `true` before receiving a
[PlayerResume](../PlayerResume/README.md) response. The wrapper runs
outside the player. Even with the feature off, it records one entry.
The [journal reader](Sources/Demo/VideoObservations.swift) checks the
actual `play` count and receipt separately. With the feature off it
expects zero calls and no receipt or frames.
