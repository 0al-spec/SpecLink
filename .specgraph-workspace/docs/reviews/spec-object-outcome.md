# Can a Swift author describe an effect once?

**Historical API.** The V4 prototype in #78 used an explicit
`GateBinding.check` call. See the [current README](../../../Experiments/OutcomeGeneration/README.md)
and [proposal 0013](../proposals/0013-automatic-admit.md) for `Admit(request)`.

**Research protocol.** Starting from SpecLink `3f8b23b`, compare explicit
[OutcomeCheck](../../../Sources/SpecLinkRuntime/OutcomeCheck.swift) calls
with generated Swift for two models. Can a developer keep the domain code
and its sensor while the tools connect a FeaturePassport criterion to a
typed check? Keep the [M10](../../specs/nodes/SPECLINK-SPEC-0050.yaml)
question about decision transfer separate from the observed outcome.

## What the author still supplies

The [client](../../../Experiments/OutcomeGeneration/README.md) derives
namespaces from binding IDs and request and reason types from `OutcomeDevice`.
Each sidecar row now has seven fields, including two Swift names (owner
and device) down from five. Both passports stayed unchanged. Each adapter
still needs `@SpecObject`, an `OutcomeDevice` conformance and a typed `check`
call. The shared [evaluateOutcome](../../../Experiments/OutcomeGeneration/Sources/Demo/Support.swift),
target rules, sensors, comparisons and fixtures remain handwritten.

The generator checks digests, IDs, element roles and Swift anchor language
for two profiles and connects the types. TicketGate's L6 probe points to
`GateKit.resultingState`. Only the sidecar identifies the separate
`TicketDevice` model. The player presentation probe is L7 against an L8
requirement. Findings remain `provider_reported` with admission
`not_evaluated`. No graph status changes.

## What the checks distinguish

**Gate.** Ticket time and expiry fix the target before the decision.
On an expired ticket, changing `deny` to `admit` breaks transfer even if
the interlock keeps the latch closed and the effect is `met`. A momentary
opening violates the rule even if the latch closes before return.

**[Player](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml).** Before launch,
use a known position for this video in this session, including zero.
Otherwise use the API position. Check the video and media time of the
first frame shown, allowing ±500 ms inclusive.

| Live case | Target | `play` argument | First frame | Outcome |
| --- | ---: | ---: | ---: | --- |
| Regression | 42 s (API) | 42 s | 0 s | violated |
| Recovery | 42 s (player) | 0 s | 42 s | met |

## Measured iterations

| Source | Swift names per binding | Gate cases | Numeric video | Typed video sequences | Invalid catalogs rejected | Synthetic video journals rejected |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| V1 `b3081c8` | 5 | 14 | 4 | — | 21 | 3 |
| V2 `ab2b110` | 2 | 15 | 4 | — | 37 | 8 |
| V3 `b0de741` | 2 | 16 | 4 | — | 37 | 8 |
| V4 `c6fb577` | 2 | 16 | 4 | 7 | 37 | 8 |

On fresh gates, explicit and generated paths checked selected and received
commands, Boolean replies and verdicts including reasons or exact errors
against fixtures. V2 also logged the command receipt and tested a stuck
open latch. V3 recorded the transient opening before return. Numeric cases
called the video comparator directly at ±500 and ±501 ms.

V4 added seven [typed video sequences](../../../Experiments/OutcomeGeneration/Sources/Demo/VideoSequenceControls.swift)
outside the live archive. Explicit and generated checks agreed on duplicate
and misordered first readings, foreign first or later readings, a reading while disabled,
a later reading alone (`unknown`) and confirmed disablement (`unavailable`).
The eight rejected synthetic journals tested the wire decoder separately.

**Live playback.** Each series covered four activations and 20 launches.
`VideoDevice.perform` sent `Ready` and returned `true` before the player
responded. The external wrapper recorded one entry even with the feature
off. Separate journal checks covered `play` and its receipt. There were
19 calls and 18 observed first frames per series.

Generated Swift, [explicit Swift](../../../Experiments/PlayerResume/Sources/ResumeOutcome/main.swift)
and Python agreed on attempt, operation and outcome in all 20 cases per series
(12 met, 6 violated, 1 unavailable, 1 unknown). From V2, Python also
checked the generated finding against the frame. V4 found five position
violations and one wrong video per run. All readers shared the journal.
The [earlier trial](player-resume-outcome.md) used its own observations.

**Stale inputs.** V1 accepted an old binary after an owner edit. V2
rejected it in both modes. On incremental rebuilds the generator rejected
a wrong probe and a passport with one extra newline. Swift rejected swapped
owner/device pairs. Restoring inputs reproduced the generated Swift bytes.

Changing only the tolerance to ±499 ms still passed with V2's old
`--demo`. V3 required a fresh build and failed the same edit at the
boundary without writing a report. The unmodified V3 run matched 21
source digests and 74 player plan pins.

## V4 repeatability

Both live runs at `c6fb577`, including a repeat in a clean clone, matched
22 source and 74 plan digests (89 distinct files). In each run, A and B
passed `testPolicy` and `testDelivery`. The expired-token control had zero
observations. Replay returned identical findings, and 35 archive
substitutions per run failed validation.

All 130 run, activation, session, attempt and operation IDs were distinct.
For `observed.json`, keep the 20 position attempts in replay order, remove
only `attempt`, `operation` and `session` from each row and serialize the
array as compact JSON with sorted keys and a trailing newline.

| Byte-identical output | SHA-256 |
| --- | --- |
| `Outcome.generated.swift` (both runs and a local-only build) | `aa15dad78e07b6c82d5deea99f4183c213223ab6af3e3891c32017ef3fb5c2f0` |
| `observed.json` (both live runs) | `40dd082ba25fe4950e2dd4b200dcddc30c0698b378b07e29f0b558b0843d48f3` |
