# Generate an `@SpecObject` command and check its first effect

## Inspect a binding from the repository root

On macOS 15+ with Swift 6.4, run the generator directly. Use a temporary
directory outside the checkout for the build and cache.

```sh
pkg="$PWD/Experiments/OutcomeGeneration"
base="$(mktemp -d)"
swift run --package-path "$pkg" --scratch-path "$base/explain" \
  --cache-path "$base/cache" --disable-experimental-prebuilts --force-resolved-versions \
  OutcomeGenerator --explain "$pkg/bindings.json" "$pkg/contracts.json" \
  "$pkg/../TicketGate/passport.json" "$pkg/../PlayerResume/passport.json"
```

Supply one passport per contract in contract order. `--explain` validates
the inputs and prints deterministic JSON to stdout. It writes no Swift
file and runs no application command.

In `bindings`, find `resume`. Its `command` is `forwarded` and its
`annotation` is `@SpecObject(ResumePosition.perform)`. The `present` probe
has `level` L7 and the passport sets `requiredLevel` L8. `authorSupplies`
lists the calls your code must support. `catalogDigest` identifies the
ordered inputs. Swift still has to check the types.

## Who writes `@SpecObject`?

In the [printer build](Proof/Sources/Driver/Client.swift), the queue
accepts cyan ink but the first sheet comes out magenta. One call
reports both facts.

```swift
import Admission

@MainActor
func printPage() throws {
    let desk = PrintDesk(.residue)
    let report = try desk.submit(PageRequest(ink: .cyan))
    precondition(report.receipt == .queued(.cyan))
    precondition(report.sheets == [.magenta, .cyan])
    precondition(report.verdict == .violated(.wrongInk))
}
```

With `"command": "forwarded"`, the [SwiftPM plugin](Plugins/OutcomeGeneration/plugin.swift)
runs the [generator](Sources/OutcomeGenerator/emit.swift) to write this
internal command in `Outcome.generated.swift`.

```swift
@SpecObject(PrintDelivery.perform)
struct PrintCommand {
    @MainActor
    func callAsFunction(_ request: PrintDevice.Request) throws -> PrintDevice.Reply {
        try deps.device.perform(request)
    }
}
```

Choose `"command": "custom"` to supply your own annotated owner.
The [custom PrintCommand](Proof/Custom/PrintCommand.swift) switches cyan
to magenta before queuing. Its [client](Proof/Custom/Client.swift) gets
`.queued(.magenta)` and `.violated(.wrongInk)`. The target stays cyan.

In both modes the [macro](../../Developer/Sources/SpecLinkMacros/SpecLinkMacros.swift)
supplies dependencies and records entry. The generated method runs the
[evaluator](Sources/Demo/Support.swift), which fixes the target before
the command and checks the first observation afterward. It requires one
entry with the expected operation, site and owner symbol, a nonempty path
and positive line and column numbers. This integrity check trusts the
author. It cannot authenticate the entry's origin. An invalid entry
blocks the report after the command has run.

## Run from the repository root

The full checks also need Git and Python 3.10+. Use fresh work and scratch
directories outside the checkout. The cache can be reused.

```sh
pkg="$PWD/Experiments/OutcomeGeneration"
base="$(mktemp -d)"
python3 -B "$pkg/check.py" --local \
  --work "$base/work" --scratch-path "$base/scratch" --cache-path "$base/cache"
```

The [harness](check.py) tests `Admit(request)`, `player.resume()`,
[both printer modes](third_client.py) and [all three profiles together](Proof/Combined.swift).
In `$base/work/report.json`, check `third.customExecuted` and
`third.wrongReplyRejected`. Swift must reject an incompatible reply
in a separate build.

## Add and run your own profile

1. Put the passport in `Experiments/<Domain>/passport.json`. Add one reviewed
   row to [contracts.json](contracts.json) following the [printer contract](Proof/contracts.json).
   Map the criterion, binding, probe and evidence requirements to the Swift
   owner, device, host and method. Use a unique positive site code,
   passport ID, path and type names. Choose `request` for `submit(request)`
   or `bound` for `player.resume()`.
2. Add a [selection](bindings.json) with exactly two fields, `profile`
   and `passportDigest`. Use the contract's profile name and prefix the
   passport file's SHA-256 with `sha256:`. The [validator](Sources/OutcomeGenerator/Binding.swift)
   rejects extra fields. Rerun `--explain` with the added passport.
3. Implement the [device, host and report](Proof/Sources/Demo/Printer.swift)
   in `Sources/Demo`. The synchronous `@MainActor` call gets a request and
   device from `prepare`. Supply the scope, availability, independent target,
   command, sensor, comparison rule and `Output.init(result:device:)`.
4. Add a call in the [client](Consumer/Sources/Consumer/Client.swift).
   Check a match, a wrong first effect and a missing reading. The main
   harness expects its fixed profiles. Run your extended client directly.

```sh
swift run --package-path "$pkg/Consumer" --scratch-path "$base/extended" \
  --cache-path "$base/cache" --disable-experimental-prebuilts --force-resolved-versions Consumer
```

## Check live playback

Run the original harness with `--live` and a fresh `base` on an unlocked
Mac with a Metal display. The public [Player initializer](Sources/Demo/Player.swift)
selects a simulation. The [driver](Sources/Demo/Video.swift) supplies a live
adapter and checks the fresh launch value echoed by the player.
At the same 42 s input, A must show 42 s first and B must show zero.
Check `transfer` separately. A player that receives zero can still restore
42 s from this session. A later match cannot repair B's wrong first frame.
A missing first reading yields `.unknown`.
Confirmed disablement yields `.unavailable` without a play command.

The [player guide](../PlayerResume/README.md) covers the ±500 ms rule,
replay and trusted local observer. Keep live artifacts private for at most
one day. Local results remain `provider_reported` with
admission `not_evaluated`.
The [experiment](../../.specgraph-workspace/docs/proposals/0015-derive-adapters.md)
leaves the public SpecLink SDK unchanged.

See the [experiment results](../../.specgraph-workspace/docs/reviews/derive-adapters.md)
for the reduction in repeated fields and the two live playback runs.
