# Can a Swift author describe an effect once?

**Research protocol.** Starting from SpecLink `3f8b23b`, compare explicit
[OutcomeCheck](../../../Sources/SpecLinkRuntime/OutcomeCheck.swift) calls
with generated Swift for two models. Can a developer keep the domain code
and its sensor while the tools connect a FeaturePassport criterion to a
typed check? Keep the [M10](../../specs/nodes/SPECLINK-SPEC-0050.yaml)
question about decision transfer separate from the observed outcome.

## Follow one promise

1. Name the intended effect, pin the criterion revision and select the
   passport binding. Inspect which declarations and ports come from
   [`@SpecObject`](../../../Experiments/SpecObjectFlow/README.md) and which
   calls the generator emits. Challenge a stale or ambiguous binding.
2. Before invoking the operation, fix the target from independent inputs
   and reserve its scope. Change the decision, argument and return in
   separate controls. None may rewrite the expected effect.
3. A trusted sensor supplies the observed value, scope and first or later
   slot at the effect boundary. Keep the actual call and the sensor reading
   separately inspectable. A successful return cannot supply a missing frame
   or latch reading.

## Cases to distinguish

| Model | Control | Expected observation or finding |
| --- | --- | --- |
| [Turnstile](../../../Examples/RuntimeClient/Run.swift) | Both unlock requests succeed. Jam one latch, then clear it. | Open first meets the target. Locked first violates it even after recovery. |
| [Player](../../specs/nodes/SPECLINK-SPEC-0052.yaml) | Use the known position for this video in this session, including zero. Otherwise use the API position. | Check video identity and the first frame within ±500 ms inclusive. Test both limits and ±501 ms numerically. |
| Player | Expect 42 s. Pass 42 and show 0. Then pass 0 with 42 known and restore 42. | The first outcome violates the criterion. The second meets it despite the changed argument. |
| Both | Drop the first observation but retain a matching later one. Separately confirm disablement with no observations. | Return `unknown` for loss and `unavailable` for confirmed disablement. |
| Both | Supply a foreign scope, duplicate first, first after later or observations while disabled. | Reject the journal before applying the domain rule. Preserve the specific error. |

## Compare the work

Use the same fixtures and expected findings on both paths. Check the actual
calls, outcomes, violation reasons and errors. Record any gaps. A modeled
frame exercises the rule. The [earlier Metal trial](player-resume-outcome.md)
has its own observations and cannot supply a new presentation.

Count repeated facts and manual steps across Swift, passport, mapping,
tests and build scripts. Identify who supplies the target, comparison rule,
sensor and provider. Repeat generation with unchanged inputs and record
remaining human and agent decisions. Count a saving only if the same
controls still expose failures. Keep local findings `provider_reported`
with admission `not_evaluated`. This protocol changes no graph status.
