# M14 · Did rollback restore the first frame?

**Yes, on this Mac.** A1 started at 42 seconds. B1 received the same
command and its playback clock advanced, but the first frame showed
zero. The later correction to 42 seconds came too late. After rollback,
a fresh observation of the original A binary showed 42 seconds first.

On 2 January 2027 the [DeliveryLevels pilot][pilot] ran on macOS with
Apple Swift 6.4 at [`4deab182`][source]. Five activations produced four
player processes and three executions of the enabled playback path.
The pilot ran its own `PlayerResume` executable. The separate `Current`
example supplied no evidence for this run.

## What changed between activations?

Each process started without playback history. The target was fixed at
42 seconds before launch. [0052][52] `/acceptance/0` requires the requested
video within ±500 ms inclusive. The regression check at `/acceptance/1`
compares the play argument and first presentation independently.

| Activation | Decision / play (s) | Clock advancing | First / later (s) | Last supported pilot level | Outcome |
| --- | --- | --- | --- | --- | --- |
| `releaseOnly` (A) | — | — | — | L3 analogue | Unknown, no launch |
| `A1` | 42 / 42 | Yes | 42 / — | L8 | Matched |
| `B-off` | — | — | — | L4 analogue | Unavailable, outcome unevaluated |
| `B1` | 42 / 42 | Yes | 0 / 42 | L7 | Violated |
| `A2` | 42 / 42 | Yes | 42 / — | L8 | Matched |

For each enabled execution, AppKit drew the Resume button. The pilot
checked its bounds and panel visibility before a programmatic click.
A CoreMedia readback showed the playhead advancing at rate 1. The Metal
presentation callback and decoded marker established the first local
frame. These observations say nothing about a person's attention.

The [passport][passport] still declares `player.first-frame.presented`
at L7. The [M14 policy][policy] uses `enginePlaying` for L7 and compares
the first frame at L8. It leaves the older probe and its history intact.

## Checks against 0060

The table maps observations and controls to [0060][60]. Scenario names
omit `SPECLINK-LIFECYCLE-0060-`. This is a manual comparison with the
criteria. The runner does not execute the YAML steps.

| Criterion | Scenarios | Evidence |
| --- | --- | --- |
| `/acceptance/0` | `RELEASE` | Passport 0.1.1 links the position criterion to `resume-position`. Both release builds used one source revision. B added `-Xswiftc -DREGRESS_START`. Both installed digests matched their respective artifacts without transformation. The isolated channel recorded the local audience, flags and rollout intervals. Reading A without a launch left L4 unknown. The expired-token criterion stopped at L0 in all five activations. |
| `/acceptance/1` | `GAP`, `POLICY` | Removing exposure from A1 left the enabled flag and L6–L8 matches visible. The ordered chain stopped at L4. Explicitly excluding L5 yielded L0–L4 and L6–L8. Restoring the original exposure under the required policy reproduced the original Swift report byte for byte. |
| `/acceptance/2` | `OFF`, `ROLLBACK` | B-off confirmed disablement with no play call. B1 reached L7 but violated L8. The first four intervals closed. A2 reused A's bytes with fresh activation, session and operation identities. Crossed builds, foreign operations and stale A1 evidence were rejected. |
| `/acceptance/3` | `ROLLBACK` | Offline replay reproduced the complete report and controls byte for byte, retaining all five activations without launching the player. |

## Controls and replay

The additional A1 check above used the Swift reader directly. The
collector's own controls used B1. With required exposure missing, L5
was the first gap and the L8 violation remained visible. Excluding L5
left L8 as the first failure. Removing the first observation left the
outcome unknown despite the later match. Keeping only the playback
command and preceding evidence stopped the chain at L6.

An isolated copy with an empty `PATH` used the trusted reader, scripts,
pinned inputs and projection, without Git or the player. Substituting A1's
run for A2 failed the original digest check. Recomputing the digest still
failed because the session was reused.

| Artifact | SHA-256 |
| --- | --- |
| Installed A | `4eb0bc2e411e9bc62069e0f7ecf746d69324ae858fc9606bd23efd73eeb48239` |
| Installed B | `77129ee137e0d1e1c2566da6e6d450a34300d7993a68c035cb6c10fd8ebcd9a3` |
| Release build of `delivery-report` | `b24a7dda2ea2ef832802923164a88507996669cea4aed1d5e9dd220a04b68011` |
| Captured projection | `38859778a32a06c10dc5ca4ed207410e1eacccbd0b04ad5dc6b4b1d0abc45309` |
| Collector report including derived controls | `fe43e4411a56451155a305a3a3b44b6d3275aed21385e25ee3b9675c94092eb8` |

The pilot retains the private projection for at most one day. This review
retains only aggregate findings and digests. A digest cannot reconstruct
the original run. The [pilot instructions][pilot] describe a new collection.

Separately, 7 Swift tests and 8 synthetic Python tests passed locally.
This review includes no hosted Linux result. All findings remain
`provider_reported`. L3 and L4 are isolated analogues. The report leaves
tests, production coverage and [admission][33] at `not_evaluated`.

[pilot]: ../../../Experiments/DeliveryLevels/README.md
[source]: https://github.com/0al-spec/SpecLink/tree/4deab182e82dffffd1e31e188ca41b5160dbe2be/Experiments/DeliveryLevels
[passport]: ../../../Experiments/PlayerResume/passport.json
[policy]: ../../../Experiments/DeliveryLevels/policy.json
[52]: https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml
[60]: ../../specs/nodes/SPECLINK-SPEC-0060.yaml
[33]: ../../specs/nodes/SPECLINK-SPEC-0033.yaml
