# TicketGate · local selection handoff

Run with Swift 6.4 from this directory.

```sh
swift test -j 3 --force-resolved-versions
swift test --package-path TicketGate -j 3 --force-resolved-versions
swift test --package-path DecisionGate -j 3 --force-resolved-versions
```

The adapter tests exercise native replay and argument substitution.
The TicketGate client imports the sibling adapter, the root SpecLink runtime and
SpecificationTrace. Only DecisionGate brings in SwiftDecision and
SpecificationCore with Tracing. Both exercise the real DecisionFlow recorder.

A GateRun freezes a synthetic assignment before execution. For example
`[11: 1, 12: 1]` declares two uses of one invocation, while `[11: 1, 12: 2]`
declares two attempts in the same operation. UUID pins for the run, build,
passport, plan and operation are local fixtures. The owner closes the session
after the last intended call. Use one producer key per attempt.

```swift
let run = GateRun()
let selected = run.operation.producer(at: 1).choose({ Access.deny }, project: { $0.rawValue })
let gate = selected.deliver(to: run.use(11), through: binding, bind: Command.init,
                            consume: controller, onAbstention: { .closed })
let view = run.operation.close()
```

The engine client passes its invocation into `choice`, then maps the whole
DecisionResult. The engine supplies the actual rule reference separately
from the resolution's predecessor. Review requires the same completed
evaluation in the declared invocation. A missing required reference yields
`unknownRule`. A conflicting one yields `invalidRule`. A plain selection
uses `RuleBasis.plain`.

The carrier binds the projected selection to the actual resolution across
suspension. A native offer captures that carrier and the
runtime's typed decision, input and return references. The journal owns its
acceptance and loss accounting. `Handoff.review` checks the diagnostic
association. `GateJournal.check` reads only accepted native samples and the
independent gate table. A linked call can still violate the table.

The `fanout` test prints four JSON lines. In all four, the controller
receives the selected denial. The journal evaluates its return independently.

| Resolution | Site | Consumer | Observed return |
| --- | --- | --- | --- |
| 1 · accepted | 11 | Strict controller | Closed as required |
| 1 · accepted | 12 | Ignores the decision | Open despite denial |
| 2 · fallback | 11 | Strict controller | Closed as required |
| 2 · fallback | 12 | Ignores the decision | Open despite denial |

Policy and origin are local sequence numbers within each operation. The
choice is the native decision event ID. Codes denote decision, command and
return in order. Deny is 1, allow is 2, closed is 10 and open is 20. Local
findings are `provider_reported` with admission `not_evaluated`. The observation
ends at the controller return.
