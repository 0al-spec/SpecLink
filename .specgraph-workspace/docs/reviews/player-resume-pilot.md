# Player.resume() · Two builds on one Mac

**A resumed at 42 s. Enabled B first showed 0 s, then 42 s.**
Both received 42 s at `play`. Both passed `testPolicy` and `testDelivery`.
The tests covered selection and call delivery. The first presentation
exposed B's deliberate `REGRESS_START` fault. Reapplying A under a new
activation restored the expected start without erasing B's result.

This [local experiment](../../../Experiments/PlayerResume/README.md) exercises
[proposal 0012](../proposals/0012-player-resume.md) and the
[0052 draft](../drafts/0012/SPECLINK-SPEC-0052.yaml). The findings are
`provider_reported` with admission `not_evaluated`. They confer no
canonical status or release approval.

## First collection

One local channel retained four activations and 20 attempts. Times below
are media seconds. For `player.resume.preserves-position`, the expected
position came from the same video's known position in the current app
session, including zero, or from the API when unknown. Only the first
frame of the requested video within ±0.5 s inclusive met the criterion.

| Activation | Attempt | Expected | At `play` | First | Later | Outcome |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| A enabled | `reference` | 42 | 42 | 42 | — | Met |
| B disabled | `flag-off` | 42 | — | — | — | Unavailable by configuration |
| B enabled | `regression` | 42 | 42 | 0 | 42 | Violated |
| B enabled | `no-witness` | 42 | 42 | Missing | 42 | Unknown. The recorder withheld the first observation. |
| A reactivated | `restored` | 42 | 42 | 42 | — | Met on a fresh launch |

### Scenario coverage

Pointers refer to `/acceptance/` in the draft. Scenario names omit
`SPECLINK-RESUME-0052-`. Only pointer 0 carries the product promise.

| Pointer | Scenario | Cases and findings |
| ---: | --- | --- |
| 0 | UNKNOWN | `unknown-time` showed 42 and `other-api` showed 17. In `cold` the forced zero appeared first with no known position to restore, violating the 42 s expectation. |
| 0 | KNOWN | `known-ten` and `known-zero` showed 10 and 0. In `wrong-source` the selection used API 42 despite known 10. The input and frame followed that wrong decision. |
| 0 | SCOPE | `other-video` paused the first clip at 10 and showed the second at 42. In a new process, `new-session` showed the original at 42. |
| 0 | BOUNDARY | `minus-limit` and `plus-limit` met at 41.5 and 42.5. `minus-outside` and `plus-outside` violated at 41.4 and 42.6. Separate numeric checks rejected 41.499 and 42.501 against 42. |
| 1 | REGRESSION | Compare `reference` and `regression` above. In `wrong-video` the selected operation showed the other clip at 42, also a violation. |
| 1 | RECOVERY | In `recovery` and `recovery-17` the player knew 42 and restored it despite forced input 0 and API values 42 and 17 respectively. Compare `cold`. |
| 2 | OFF | `flag-off` confirmed B's installation and disabled state. `resume` returned disabled before `play` or presentation. |
| 2 | FOREIGN | In-memory controls rejected A's journal for B and a frame from another operation in B. Neither supplied a playback verdict for the selected attempt. |
| 3 | LOSS | In `no-witness`, evidence reached `play`. A later 42 could not fill the first-frame gap. |
| 3 | INVENTORY | All four activations retained `player.resume.handles-expired-token` with no tests or observations. Usage and outcome remain unknown. |
| 4 | ROLLBACK | `restored` used the original A artifact under a new activation. A control rejected the first activation's journal. |
| 4 | REPLAY | Replay reproduced the JSON report byte for byte without launching either executable. |

## Evidence boundary

The anchor check resolved all seven declarations in the
[draft passport](../../../Experiments/PlayerResume/passport.json). The client explicitly calls `Selection.deliver`.
The adapter uses `DecisionFlow.observe` and `DecisionRecording`. The pilot
does not exercise M10 macro generation. Diagnostic `TracePins` scope the
local call. The host separately checks the installed binary, plan, activation
and child launch.

The observer decoded clip identity and media time from drawable pixels for
two synthetic 10 fps clips. It required the same drawable's Metal presentation
callback and positive presentation time. This establishes local presentation
under trusted instrumentation. Viewer attention and production use remain unknown.

The controls rejected 19 in-memory substitutions. A separate operator check
on an isolated copy reproduced the JSON with both binaries at mode `0600`
and `PATH` pointing to a private directory with no CLI tools. The local log
records nine rejected archive changes and rejection of a missing seal.
The seal checks local integrity and provides no independent attestation.

A second clean collection produced different binaries and 65 fresh identities.
All 20 attempt records matched after excluding identifiers. Each run had
12 met, 6 violated, 1 unavailable and 1 unknown, including injected faults.
Each replay exactly matched its own report. The second report's SHA-256 was
`07238ad99ee547fd3e50207336276009869b67649b185081e0015dec78007e36`.

## First collection identifiers

Build and scripts `62d43dfcc7978d1e40411aedc12091c9b6bb1532`, Swift anchors
`e9d188e5a9b879f4e326ce2c09a84d3f969758bd`, Apple Swift 6.4 on arm64 macOS.

| Artifact | SHA-256 |
| --- | --- |
| Draft | `c392903558d408269866bc6bd5f5114904af391a56603b0842733d5d9c715664` |
| Passport | `81c43cf5640d7618acbee010b0e1beb086629c3ec094619bd23beeef3f598ce1` |
| Plan | `40c4022625c31952bd1ee6fd6e0e35b8c8334bf6e91421267ee660e345dba116` |
| Installed A | `6645e00dc555b0656f90341ba5449db5af54ddba313835676ed090b9a51a0c2b` |
| Installed B | `150683e28b85e8cffc58c203008b1c37dd4c70c79ec056e8e2490474d8e3cf67` |
| JSON report and replay | `63028868ca6eac1151947fab8ba6f34d9cd5035c6d06b6054792c366589a5e2a` |
| Seal | `3034010cb2be1dd6050d6da6f26018be15e8e5eead507656ed3410a952923e77` |
