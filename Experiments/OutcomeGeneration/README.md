# Check the first effect on an ordinary Swift call

A turnstile can acknowledge an unlock command and stay closed. A player
can accept 42 seconds and show the start of the video. Use the typed
report to inspect the first effect separately from the command reply.

## Call the local models

The [external SwiftPM client](Consumer/Package.swift) imports `Admission`.
Configure dependencies once, then call the action with a request or call
a method on a receiver that already holds its inputs.

```swift
import Admission

@MainActor
func example() throws {
    let Admit = AdmitAction(.jam)
    let player = Player(apiMS: 42_000, history: .current(media: "clip-a", positionMS: 10_000))

    let request = TicketRequest(presentedAt: 99)
    let gate = try Admit(request)
    let playback = try player.resume()

    precondition(gate.receipt == .sent(true) && gate.verdict == .violated(.blocked))
    precondition(playback.expectedMS == 10_000 && playback.verdict == .met)
}
```

The local `Admit` shadows the [normal action](Sources/Demo/Gate.swift).
The ticket expires at 100, so the jam blocks a valid ticket.
The [public Player initializer](Sources/Demo/Player.swift) selects a
simulation. Repeated calls create fresh attempts. The caller never has to
record an event, supply a verdict or remember a second check.

Inspect `transfer` to compare `decision` and `input`, `receipt` for the reply
and `first` for the observation. A later match cannot fix a wrong first
effect. A missing first reading leaves `.unknown`. Confirmed disablement
gives `.unavailable` and `.notSent`, distinct from `.sent(false)`.
[Invalid observations](Consumer/Sources/Consumer/Playback.swift) throw.

## Add a domain

1. Declare the passport, criterion, binding, observation point and Swift
   adapter in [contracts.json](contracts.json). Select them and pin the
   passport digest in [bindings.json](bindings.json). A digest alone cannot
   authorize a different criterion or probe.
2. Implement a host with `prepare`, an internal `@SpecObject` command and an
   [OutcomeDevice](Sources/Demo/Support.swift). Supply the independent target,
   command, sensor, comparison rule and typed report initializer.
3. The [SwiftPM build tool](Plugins/OutcomeGeneration/plugin.swift) runs the
   [generator](Sources/OutcomeGenerator/emit.swift). It [validates the inputs](Sources/OutcomeGenerator/Binding.swift)
   and emits the dependency types and public method in `Outcome.generated.swift`.
   The [macro](../../Sources/SpecLinkMacros/SpecLinkMacros.swift) adds the
   command's dependencies and instruments entry into `callAsFunction`.

The main harness selects the gate and player profiles. The generator
accepts other profiles with the same synchronous `@MainActor` call shapes
(`request` or `bound`). Within one catalog, each passport path and ID
belongs to one profile. Namespace, owner, device and host type names
must all be distinct.

Swift checks the owner's `Dependencies` type and reply at compile time.
The evaluator fixes the target before the decision. After the command
returns, it requires one entry at the declared site with the expected
`source.symbol` and a source location. A missing or mismatched entry
blocks the report. This check cannot undo a command or prevent forgery.

The [printer fixture](Proof/Sources/Demo/Printer.swift) uses the same
generator and evaluator in a [separate build](third_client.py).
[PrintDesk.submit](Proof/Sources/Driver/Client.swift) can return a report
with receipt `.queued(.cyan)` and verdict `.violated(.wrongInk)` when the
tray sensor sees a magenta sheet first.
The [combined client](Proof/Combined.swift) checks three accepted commands
and three violations in one program — a blocked gate, a wrong playback
position and the wrong ink.

## Run from the repository root

Use Swift 6.4, macOS 15 or later and Python 3.10+. Live playback requires
an unlocked Mac with a Metal display. The [lockfile](Package.resolved)
pins the SpecLink runtime to `d2f1b78d021ed47392e5c1f9238ee489efe5ab6d`.
SwiftPM builds the plugin and macro dependencies automatically.

```sh
base="$(mktemp -d)"
python3 -B Experiments/OutcomeGeneration/check.py --live \
  --work "$base/work" --scratch-path "$base/scratch" --cache-path "$base/cache"
```

Use separate paths outside the checkout. Work and scratch must be new.
The cache can be reused. Substitute `--local` for `--live` to skip playback.
Both modes exercise the [binding controls](validator_controls.py), printer
and [public client](public_client.py). Negative compile tests and a public
symbol graph check guard against accidental bypasses. The graph checks
public entries, overload counts and type aliases. Runtime tests exercise
the method bodies.

## What counts as a live frame?

Only the package driver configures a [live player](Sources/Demo/Video.swift).
Its ordinary `try player.resume()` releases the [collector](check.py) to
launch the selected [PlayerResume](../PlayerResume/README.md) process
after fixing the target. The call waits for the capture. The
[journal reader](Sources/Demo/VideoObservations.swift) checks the fresh
`launch` value echoed by the process and links the operation to the attempt.
The live control resubmits an old capture for the same request and
requires a scope error.

For [0052](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml),
prefer a known position for this video in the current app session,
including zero. Otherwise use the saved API position. The [Metal observer](../PlayerResume/Sources/PlayerResume/Presentation.swift)
reads the video and frame marker from the drawable and requires presentation
of that same drawable. Check the first displayed video and media time within
±500 ms inclusive. In the A/B control, `play` receives 42 s in both builds.
Expect A to show 42 s first and B to show 0 s despite correct transfer.
Live mode calls `controls.check_matrix` to check the expected cases.
If all three readers report `unknown` for the B regression, the run still
fails. Numeric controls supply no frame evidence.

Read `$base/work/report.json`. After a live run, check the retained player
archive without launching another player.

```sh
python3 -B Experiments/PlayerResume/pilot.py controls "$base/work/evidence"
python3 -B Experiments/PlayerResume/pilot.py replay "$base/work/evidence"
```

Replay compares Python findings with retained Swift answers in the player
archive. It cannot repeat the live launch check. Keep live artifacts
private for at most one day.

The local collector and sensors are trusted. The launch value correlates
observations without authenticating their source. The gate model covers
only part of [ticket-expiry](../TicketGate/passport.json). The player
adapter runs outside the player binary. The [presentation probe](../PlayerResume/passport.json) is
L7 and the passport requires L8. Findings remain `provider_reported` with
admission `not_evaluated`.

See [proposal 0014](../../.specgraph-workspace/docs/proposals/0014-generic-outcome.md)
and the earlier [generation](../../.specgraph-workspace/docs/reviews/spec-object-outcome.md)
and [Admit](../../.specgraph-workspace/docs/reviews/automatic-admit.md) experiments.
