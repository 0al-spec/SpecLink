# Which part of the gate uses the ticket decision?

A ticket expires at 100. Presenting it at 99 should open the gate. Presenting
it at 100 or later should leave the gate closed. The fixture models the state
returned by the controller. There is no hardware sensor.

Read [TicketGate.swift](Sources/GateKit/TicketGate.swift) from top to bottom.
The decision uses the two times on the ticket. `@SpecObject(GateSpec.prepare)`
supplies the binding with an injected sign reader. A command carries both the
decision and the sign text. Two optional declarations make the remaining
role assignments visible at their definitions.

```swift
@Consumes(GateSpec.consumerRole, input: \GateCommand.access)
func driveGate(_ command: GateCommand) -> GateMotion {
    command.access == .admit ? .unlock : .lock
}

@Produces(GateSpec.outputRole)
func resultingState(_ motion: GateMotion) -> GateState {
    motion == .unlock ? .open : .closed
}
```

## What the checks establish

| Question | Where to look |
| --- | --- |
| Which functions and field should be used? | The [passport](passport.json) anchors the Swift symbols. The [plan](plan.json) assigns the roles. The [mapping](mapping.json) selects the input member and the binding owner. |
| Do the declarations agree? | With the local v7 owner profile, `spec-index` checks the named functions and the direct key path during adapter generation, snapshot capture and report replay. The snapshot lists any explicit declarations under `explicitRoles`. |
| What ran? | [GateDemo.swift](Sources/GateKit/GateDemo.swift) calls the generated `GateSpecFlow.observe` with recording enabled. It checks the choice, the value projected at consumer entry and the output, including their event links and operation and invocation identities. Entry into the binding is recorded separately at site 29. |
| Was closure required at 100? | [GateTests.swift](Tests/GateChecks/GateTests.swift) independently expects `.closed` in `closesAtExpiry`. The test is linked to `ticket-expiry` through `GateSpec.expiry`. |

Swift checks the role stage and the key path. The indexer compares them to
the local inputs. The two peer macros add no calls or probes. A declared key
path identifies the value observed at entry. It cannot establish which field
the body actually reads. Keep an independent expectation for the result.

## Replay

Use Swift 6.4 on macOS 15 or later and Python 3.10+. From the repository root,
choose new external paths for `WORK` and `SCRATCH` and a SwiftPM cache outside
the checkout. The cache can be shared.

```sh
python3 -B Experiments/TicketGate/check.py "$WORK" \
  --scratch-path "$SCRATCH" --cache-path "$CACHE"
```

The [driver](check.py) builds the Developer tools, stages independent clients
and generates the catalog and adapter in each copy. The local revision in
`source-lock.json` identifies the fixture inputs and binding. Record the
SpecLink commit separately when comparing experiments.

Open `$WORK/both/Experiments/TicketGate` to inspect the generated Swift,
`observations.txt`, and the `bound` and `filtered` snapshots, xUnit files and
reports. Compare with `plain`, `consumes` and `produces`. Each variant must
produce the same observations. The driver verifies the embedded catalog
digest in each generated adapter, then compares every other byte.

| Presented at | Decision | Consumer input | Model output |
| ---: | --- | --- | --- |
| 99 | admit (2) | admit (2) | open (20) |
| 100 | deny (1) | deny (1) | closed (10) |
| 101 | deny (1) | deny (1) | closed (10) |

## Change one thing at a time

- Rebind the observed member to `alternate`, a second property of type
  `Access`. Rebuild the local inputs. The plain variant still runs.
  `@Consumes` detects the disagreement with `access` before generation.
- Select another function of the same signature, `otherState`. The plain
  variant still runs. `@Produces` detects that the annotated function is
  still `resultingState`.
- Keep both declarations and change the output function to always return
  `.open`. The declarations still agree. The linked test fails.
- Select only `opensBeforeExpiry`. It passes, leaving `no_result` for the
  unexecuted expiry criterion.

Use a marker when an accidental reassignment should require an explicit
source edit. Omitting a marker leaves that role under catalog control.
Changing both the declaration and its inputs together still requires review.
Local reports keep `admission` at `not_evaluated`.
