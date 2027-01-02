# M15 · Why did the argument test pass when playback restarted?

**The argument test passed on binary B. The separate B1 operation violated the first-frame rule.**
The operation requested 42 seconds, playback advanced and the first frame
of the requested video showed zero. A later frame at 42 seconds could not
repair that observation.

On 2 January 2027 the [local pilot][guide] ran on macOS arm64 with Swift 6.4
at [80be0e9385e41993bf68203cf7763a2371cf0281][source]. The inspector and
agent read the same `local-reviewer-v1` projection of [0052][52]
`/acceptance/0`, criterion `player.resume.preserves-position`, declaration
revision `3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8`.

| Activation | Evidence in projection order |
| --- | --- |
| releaseOnly | A reached the L3 pilot analogue. L4 was unknown. |
| A1 | Decision, play input and first frame agreed at 42 s. L8 matched. |
| B-off | The flag was off. L5 was unavailable and Outcome was unevaluated. |
| B1 | Decision and play input agreed at 42 s. L7 matched and L8 was the first failure. |
| A2 | The A1 build returned with a fresh operation. The first frame matched at 42 s. |

## Manual comparison with [0061][61]

| Criterion | Local evidence and limits |
| --- | --- |
| `/acceptance/0` · SWITCH | The reviewer opened all seven lenses on B1. Verification through Runtime kept the same selection. Intent retained the first-frame boundary and inclusive ±500 ms tolerance. Implementation and Delivery identified the source, build, configuration and activation. |
| `/acceptance/1` · SWITCH and ROLLBACK | Each installed binary passed a separate `PlayerResume.verifyResumeArgument` check ending at play input. Runtime and Outcome exposed the B1 mismatch at `/activations/3`. The expired-token obligation remained unverified. The adopted rule governed this run. |
| `/acceptance/2` · QUALITY | SIB was uncollected throughout. [Swift fixtures][tests] exercise a measured zero on A and exclude it on B even at the same source revision. The fixture retains B1’s violated outcome. |
| `/acceptance/3` · PARITY and ROLLBACK | Sources showed the pinned projection. The inspector and structured read agreed on B1, the releaseOnly and B-off gaps and the fresh A2 selection. Switching to A2 dropped the B1 operation. The separate input-gap control was entirely synthetic. Both readers used only the scoped file. |

The review leaves 0061 at `outlined`. Findings are `provider_reported` in isolation.
Production coverage and admission remain `not_evaluated`. This comparison
does not execute the YAML or establish a public release.

## Local browser check

An external automation script checked SpecSpace at
`e29e09cb556fc02d982134cc4f6b0e8468906042` locally, outside CI. It compared
all 35 activation and lens pairs (5 × 7) against each of two files, the
captured projection and a separate synthetic control. Switching lenses
preserved the selection and viewport. Changing `node_sha256` in an
intercepted response blocked findings in the inspector.

In the synthetic control, removing the B1 command left L6 unknown and
L8 violated. Removing the first frame on A2 left L8 unknown even with a
later frame at 42 seconds. Separate gallery examples show a proposed edit
without authority to change the rule and synthetic SIB measurements.

## Reproduction boundary

The collected projection and offline replay were byte-identical. The
remaining digests below are references recorded in that projection.

| SHA-256 scope | Digest |
| --- | --- |
| Scoped file and replay | `b9bcdc7d43ad1d909f51715d4348aff70e0f28b71f8d1a34e1591970582390e1` |
| Rollout | `099b35bf8525f4f7bcc52a3a13c9d067e7d832feef7a240863b1826496feb779` |
| Argument checks | `bd69eff2448bbd450d435496c01b14619793c2e93cc2b0e9165350c6707bdf0b` |
| Policy | `75c152daf8827a3539f865f406ad489a859349de6942a20aeaa042a7232f5e5c` |

Local checks passed for 10 Swift tests, 19 Python tests and 23 planner
tests. The separate Current example covered five cases and two bindings.
Private inputs are retained locally for at most one day.
The digests cannot reconstruct the run. A fresh collection produces its own evidence.

[61]: ../../specs/nodes/SPECLINK-SPEC-0061.yaml
[52]: https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml
[guide]: ../../../Experiments/DeliveryLevels/Lenses.md
[tests]: ../../../Experiments/DeliveryLevels/Tests/DeliveryLevelsTests/LensTests.swift
[source]: https://github.com/0al-spec/SpecLink/tree/80be0e9385e41993bf68203cf7763a2371cf0281/Experiments/DeliveryLevels
