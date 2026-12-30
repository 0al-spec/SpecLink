# Generate an outcome check for two Swift clients

A turnstile can accept a command while the latch stays closed. In
[Gate.swift](Sources/Demo/Gate.swift) the author gives the wrapper one
device and asks for both the return value and the observed outcome.

```swift
@SpecObject(GateBinding.perform)
struct Admit {
    @MainActor
    func callAsFunction(_ request: TicketRequest) throws -> Bool {
        try deps.device.perform(request)
    }
}
```

`Admit.callAsFunction` returns a `Bool`.
[`@SpecObject`](../../Sources/SpecLinkMacros/SpecLinkMacros.swift) adds
dependencies, initializers and an entry probe. The generated
`GateBinding.check` calls the handwritten [`evaluateOutcome`](Sources/Demo/Support.swift).
It fixes the target before invoking `Admit`, checks entry and produces the
verdict from sensor readings. `TicketDevice` requires a target before it
can perform the command.

From a throwing `@MainActor` function in the demo target, try a jammed latch.

```swift
let request = TicketRequest(scope: "trial", presentedAt: 99)
let turnstile = TicketDevice(.jam)
let report = try GateBinding.check(request, using: turnstile)
// report.returned == true, report.verdict == .violated(.blocked)
```

## What produces the call?

1. The SwiftPM [build tool plugin](Plugins/OutcomeGeneration/plugin.swift)
   runs [OutcomeGenerator](Sources/OutcomeGenerator/emit.swift) on the
   [bindings sidecar](bindings.json) and two passports. It checks digests,
   criterion and probe IDs, element roles and Swift anchor language.
2. The sidecar names two Swift types per binding. The owner receives the
   call and the device implements [OutcomeDevice](Sources/Demo/Support.swift),
   including its `Request` and `Reason` types. The binding ID supplies the
   namespace (`gate-binding` → `GateBinding`, `resume-position` → `ResumePosition`).
3. The generator connects these types in `Outcome.generated.swift` under
   the build scratch directory. It emits the site, dependency type and
   `check` method. The device author supplies the target rule, sensor
   and comparison.

Both passports stay unchanged. Each sidecar row has seven fields. Five
select the profile, passport digest, criterion, binding and probe. Two
name Swift types, down from five in V1. Each adapter still needs an
`@SpecObject` owner, an `OutcomeDevice` conformance and a typed `check` call.

The [TicketGate](../TicketGate/passport.json) L6 probe references
`GateKit.resultingState`. The sidecar connects a separate local model,
`TicketDevice`. The generator cannot discover that declaration from the
passport. The [player](../PlayerResume/passport.json) presentation probe
is L7 and the passport requires L8.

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

## Read the result

**Turnstile.** An expired ticket can produce `deny` while the controller
receives `admit`. The interlock keeps the latch closed. The effect is
`met` even though decision transfer failed. Conversely, opening and then
relocking before return violates the rule. The device records the first
reaction as it happens. This tests only part of `ticket-expiry`.

**Live video.** [VideoDevice.perform](Sources/Demo/Video.swift) sends
`Ready` with the fixed target, then returns `true` before receiving a
[PlayerResume](../PlayerResume/README.md) response. The wrapper runs
outside the player. Even with the feature off, it records one entry.
The [journal reader](Sources/Demo/VideoObservations.swift) checks the
actual `play` count and receipt separately. With the feature off it
expects zero calls and no receipt or frames.

**[V4 results](../../.specgraph-workspace/docs/reviews/spec-object-outcome.md).**
At `c6fb577`, the local checks covered 16 gate cases, four numeric limits
and seven [typed video sequences](Sources/Demo/VideoSequenceControls.swift).
Two live runs, including a clean clone, produced identical generated Swift
and normalized readings. In each run, 19 of 20 launches reached `play` and
18 had an observed first frame. Three readers shared the trusted journal
and agreed on 12 met, 6 violated, 1 unavailable and 1 unknown.
Findings remain `provider_reported` with admission `not_evaluated`.
