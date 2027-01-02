# Player.resume() · Comparing Swift and Python on canonical 0052

**Swift and Python agreed on all 20 attempts per run.** Each run covered four activations,
with 12 met, 6 violated, 1 unavailable and 1 unknown, including deliberate faults.
Of 20 player launches per run, 19 reached `play` and 18 had an observed first frame
(one launch had the feature disabled and one lacked the first frame record).

The [original pilot](player-resume-pilot.md) in [#75](https://github.com/0al-spec/SpecLink/pull/75) used draft SHA-256
`c392903558d408269866bc6bd5f5114904af391a56603b0842733d5d9c715664`.
After [#76](https://github.com/0al-spec/SpecLink/pull/76), two format 2 runs bound
`player.resume.preserves-position` to [0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml) at `/acceptance/0`,
SHA-256 `2368547b39286ebc76192e7eb1b3f82c74358ac145f50e72316cf6b8918033bb`.

| Control | What the first frame established |
| --- | --- |
| A then enabled B | Both received 42 s at `play`. A showed 42 s first. B showed 0 s before reaching 42 s, a violation. |
| Recovery | With 42 s known in the current session, A restored 42 s despite input 0. Without that history the same input produced a wrong start. |
| Missing observation | In `no-witness` a later 42 s left the first frame unknown. Explicitly disabled B was unavailable. |
| Rollback | A new activation of the same A binary showed 42 s on a fresh attempt. B's regression stayed visible. |

Each activation retained `player.resume.handles-expired-token` without tests or observations.

## What the comparison checks

The plan fixed the target before launch using the known position for this
video in this app session, including zero, or the API position if unknown.
The [Swift adapter](../../../Experiments/PlayerResume/Sources/ResumeOutcome/main.swift)
used [OutcomeCheck](../../../Sources/SpecLinkRuntime/OutcomeCheck.swift) without seeing Python's verdicts.
Python checked each attempt ID, operation ID and outcome in plan order. Both readers
shared the target and journal, so agreement can hide an incorrect expectation or observer error.
Synthetic clip markers and the Metal callback establish local presentation only.

The [collector](../../../Experiments/PlayerResume/collect.py) invoked the
Swift checker CLI with a synthetic 42 s frame. Offsets of ±500 ms met the
rule and ±501 ms violated it. These probes required no additional player launches.

## Replay and trust

The [offline controls](../../../Experiments/PlayerResume/controls.py) rejected 32 substitutions in R3
and 35 in R4. R4's three additional checks reject an empty checker and either player binary
supplied as the checker.
Separate archive tests confirmed these rejections after recomputing the digests and seal.
The archive cannot authenticate the checker. Replacing it with other nonempty bytes distinct
from both players can still pass if its recorded digest and the local seal change together.

[Replay with pilot.py](../../../Experiments/PlayerResume/README.md#run-once)
recomputed Python results against retained Swift answers without executing
archived binaries. Replay with an empty `PATH` reproduced the JSON byte for byte.

Each run matched all 74 measured inputs at its commit. Runtime sources matched
SDK `d2f1b78d021ed47392e5c1f9238ee489efe5ab6d`. All 130 run, activation,
attempt, session and operation IDs were distinct. All 20 attempt records
matched across runs after excluding local IDs. The node remains `outlined`.
Findings are `provider_reported` with admission `not_evaluated`.

| Run | Source commit | Run and replay JSON SHA-256 |
| --- | --- | --- |
| R3 | `994ae8ae0025e536955ed09797bee18d8a8a6e21` | `5713004ebda7e7d2616e3e68899c2f99cb05c7b40b4f75e8c0bb1ddf9fe2017b` |
| R4 | `46bedd63a4266035fbf6bf9da6a86f570308bee6` | `d3b0e5faa0a10ef179440ff78fbc1f43363b3dd010330aa50d8c61a5e0661fb7` |
