# 0013 · Does an ordinary Admit call check the outcome?

**Proposed local experiment.** In the [generation trial](../reviews/spec-object-outcome.md),
the author had to choose a separate check method. The [draft](../drafts/0013/SPECLINK-SPEC-0053.yaml)
moves that responsibility behind the public call. Inject the gate once at
the application boundary and bind the resulting callable locally as `Admit`.
This requires no mutable singleton. In a throwing Swift function the caller writes

```swift
let report = try Admit(request)
```

Keep the verdict separate from command status. With the gate disabled,
the command is not sent and there is no reply. A sent command can return
`false` even when the latch opens as intended. Keep the raw `@SpecObject`
operation internal. Test the public interface from a separate Swift
client with ordinary imports and no test privileges.

## What distinguishes a checked call?

For this model the latch should open only for a ticket presented strictly
before expiry. Fix the target before choosing a command. Record the first
latch response during the command, even if the latch changes again before
return. A trusted local sensor assigns the attempt and order.

| Case | Decision → controller | First response → later | Effect |
| --- | --- | --- | --- |
| Valid ticket, jam | admit → admit | closed → open | violated |
| Injected early denial at 99, expires at 100 | deny → deny (reply `true`) | closed | `.violated(.blocked)` |
| Expired ticket, fast relock | deny → deny | open → closed | violated |
| Expired ticket, changed input | deny → admit | closed | met, transfer failed |
| Valid ticket, lost first reading | admit → admit | missing → open | unknown |

[M10](../../specs/nodes/SPECLINK-SPEC-0050.yaml) motivates the independent
transfer control. [0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml) supplies
the precedent for a first effect that a later match cannot repair. This
experiment checks one Swift model. The [TicketGate passport](../../../Experiments/TicketGate/passport.json)
points to a separate implementation. No result establishes full
`ticket-expiry` coverage, physical access or release admission.

## Draft review

| Pointer | Scenario suffixes | Question |
| --- | --- | --- |
| `/acceptance/0` | `CALL`, `ACCESS` | Can an ordinary client accidentally invoke the raw operation? |
| `/acceptance/1` | `REPEAT`, `PROVIDER` | Are attempts isolated and does the configured dependency matter? |
| `/acceptance/2` | `JAM`, `RELOCK`, `EARLY` | Does the first reaction meet the independent target? |
| `/acceptance/3` | `LOSS`, `OFF`, `INVALID` | Can the client distinguish missing evidence, disablement and errors? |
| `/acceptance/4` | `TRANSFER`, `REPLY` | Can a correct effect coexist with a bad handoff or changed receipt? |
