# What did the generated calls observe?

Both builds accepted 42 seconds at `play`. A showed the requested video
at 42 seconds. B showed zero first and 42 later. The same public
`try player.resume()` reported `.met` for A and `.violated(.position)`
for B. In a separate recovery case, the actual argument changed to zero
but the player restored 42 seconds from this session. The report kept
both the changed transfer and the correct first frame.

## Checks against [draft 0054](../drafts/0014/SPECLINK-SPEC-0054.yaml)

The [experiment](../../../Experiments/OutcomeGeneration/README.md#run-from-the-repository-root)
used `41c958a1a4e7583eb704291e935525eb32528615` on macOS arm64 with
Swift 6.4 and default SwiftBuild. One local and two live runs, including
a fresh shallow clone, agreed on the external client and shared controls.
The [proposal](../proposals/0014-generic-outcome.md) remains pre-canonical.

| Pointer | Observation |
| --- | --- |
| `/acceptance/0` | An external client called `Admit(request)` and `player.resume()` on configured models. A jam gave `.sent(true)` and `.violated(.blocked)`. Twenty negative compile fixtures failed as expected, including direct commands and caller-supplied readings. |
| `/acceptance/1` | The same generator and evaluator handled `PrintDesk.submit` with a typed ink receipt. Controls rejected 123 invalid inputs, including a substituted criterion or probe. Swift rejected a wrong reply type and missing `Dependencies`. |
| `/acceptance/2` | All 40 live calls recorded one entry each, with distinct launch and entry operation IDs. The driver rejected an old capture for an identical request. A fresh activation of A restored the correct start. |
| `/acceptance/3` | A known 10 s or zero took priority over the saved 42 s for the same video in this session. Otherwise the saved position applied. Live offsets of ±500 ms met the limit and ±600 ms violated it. Numeric controls rejected ±501 ms. Another video at 42 s violated the rule. |
| `/acceptance/4` | Disabled B issued no play command and returned `.unavailable`. Losing the first record left `.unknown` despite a later match. The harness rejected 16 invalid synthetic journals. |

A [separate program](../../../Experiments/OutcomeGeneration/Proof/Combined.swift)
combined all three models. Three accepted commands produced three
violations — a blocked gate, a wrong playback position and wrong ink.

## Where the check runs

The author supplies the passport mapping, adapter, target rule, sensor
and typed report. SwiftPM runs the [generator](../../../Experiments/OutcomeGeneration/Sources/OutcomeGenerator/emit.swift)
to connect types and emit synchronous methods. `@SpecObject` supplies
dependencies and instruments entry. The shared evaluator fixes the target
before the command. It rejected a manual entry without source information
after invocation. This protects the report and cannot undo the command.

The package driver calls `player.resume()` with a live adapter. It checks
the echoed launch value before archiving the player projection. The
[Metal observer](../../../Experiments/PlayerResume/Sources/PlayerResume/Presentation.swift)
links a synthetic frame marker to the presentation of that drawable.
The local collector and sensors are trusted. Correlation does not
authenticate the source. These `provider_reported` results concern a
local adapter outside the player binary. Admission remains `not_evaluated`.

## Reproducibility

Each live run launched 20 players. Nineteen reached `play` and 18 had an
observed first frame. Twelve met the target, five missed the position
and one showed the wrong video. One was unavailable and one unknown.
All report fields for each attempt matched across runs after removing
local identifiers.

The generated `Outcome.generated.swift` files were byte-identical within
each configuration across the three runs (six gate and player copies,
three printer copies and three combined copies). In a separate control,
substituting `Entry.swift` from #79 stopped both modes before the Swift
build because the source no longer matched the passport.

FeaturePassport `d41deca2cd548d21a8599fd6532dac493697b10e` resolved
all seven [draft passport 0.1.1](../../../Experiments/PlayerResume/passport.json)
anchors at `0e1f36d3fe0b766c91ca1788a0bc0898603e944f`. The report and
plan listed 65 and 74 source paths with 14 in common. All 125 distinct
files and the separately checked TicketGate passport matched their digests.

Replay reproduced each run's findings. The 20 position attempts matched
[#79](automatic-admit.md) and the [first pilot](player-resume-pilot.md)
byte for byte after removing only attempt, operation and session IDs
and encoding the rows in replay order as compact, key-sorted JSON with
a final newline. SHA-256 was
`40dd082ba25fe4950e2dd4b200dcddc30c0698b378b07e29f0b558b0843d48f3`.
Offline controls rejected 37 archive substitutions per live run and 21
for the original draft archive. A separate standalone PlayerResume run
matched all 20 normalized rows and rejected the same 37 substitutions
without a `launch` field or any calls to the generated method.
