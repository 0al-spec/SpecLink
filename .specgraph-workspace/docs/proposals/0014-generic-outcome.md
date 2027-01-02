# 0014 · Can one generator check both Admit and Player.resume()?

**Proposed local experiment.** The [Admit trial](../reviews/automatic-admit.md)
gave a Swift client a checked call. Its generator knew the gate's names and
types. [Draft 0054](../drafts/0014/SPECLINK-SPEC-0054.yaml) asks whether an
ordinary client can use two call shapes with the same mechanism.

```swift
let gateReport = try Admit(request)
let playbackReport = try player.resume()
```

Configure dependencies once at the application boundary. Support a
synchronous operation with one typed request, either supplied at the
call or bound to the receiver. Each invocation returns a typed report
or throws. The caller supplies no check, probe, reading or verdict.

## What changes for a new domain?

For Admit, Player.resume and PrintDesk.submit, generate the binding from
a validated passport and a typed declaration. Each call must enter its
actual `@SpecObject` once at the declared site. Check that the criterion
and observation point belong to that binding. Substitute each separately
while keeping the passport digest and Swift types valid. Both substitutions
must fail, as must a binding with an incompatible type.

The adapter supplies the independent target, command, trusted observer
and comparison rule. Keep domain names, types and policies out of the
generator and shared evaluator. Add PrintDesk.submit with a non-Boolean
command reply and exercise a match and a violation without editing either
shared component. List the authoring work that remains.

## What makes playback evidence count?

Use the same public `try player.resume()` to launch the existing
[PlayerResume builds](../../../Experiments/PlayerResume/README.md) A and B.
Fix the target before the decision. In both builds observe 42 seconds at
the actual `play` entry. Capture the first frame shown for that call before
returning its report. Require both live cases below. Numeric comparisons
and synthetic journals are separate controls and cannot replace either run.

Before each launch, Swift creates a fresh `launch` value. The player
process returns it with its capture. Reject a mismatched value or a prior
capture even for an identical request. This links local observations to
an attempt without authenticating their source.

Apply [0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml) to the first
presented frame. For the requested video, a known position in this app
session wins, including zero. Otherwise use the saved API position. Check
the displayed video separately and allow ±500 ms of media time inclusive.

| Target | Actual `play` input | First frame shown | Expected outcome |
| --- | --- | --- | --- |
| Live A, 42 s from API | 42 s | Same video at 42 s | Met |
| Live B, 42 s from API | 42 s | Same video at 0 s | Violated despite faithful transfer |
| 42 s known in session | 0 s | Same video at 42 s | Met despite the changed input |
| 42 s from API | 42 s | Another video at 42 s | Violated within this operation |

The [M10 distinction](../../specs/nodes/SPECLINK-SPEC-0050.yaml) between
decision and transfer still applies. The observer covers local presentation
of synthetic media. An external adapter establishes neither SDK integration
inside the player nor what a person saw. This experiment makes no claim
about arbitrary Swift signatures, full ticket policy or release admission.

## Draft review

| Pointer | Scenario suffixes | Question |
| --- | --- | --- |
| `/acceptance/0` | `CLIENT`, `GATE` | Can an ordinary client call both operations without a manual check? |
| `/acceptance/1` | `THIRD`, `BINDING` | Can the mechanism accept a new domain and refuse bad wiring? |
| `/acceptance/2` | `ATTEMPT`, `LIVE` | Does this call own the observations it evaluates? |
| `/acceptance/3` | `SOURCE`, `LIMIT`, `TRANSFER` | Does the first shown frame meet the independent target? |
| `/acceptance/4` | `OFF`, `LOSS`, `INVALID` | Can a client distinguish disablement, missing evidence and invalid input? |
