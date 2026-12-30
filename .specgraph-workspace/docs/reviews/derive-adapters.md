# What did deriving the command save?

For the gate, player and printer, the author now selects a reviewed
contract with just `profile` and `passportDigest`. SwiftPM generates each
forwarding command. The public client still calls `try Admit(request)`
or `try player.resume()`. Only the first observation slot counts for the effect.

The [experiment](../../../Experiments/OutcomeGeneration/README.md#run-from-the-repository-root)
used `1dc12650a550d637114a426e801af460386567df` on macOS arm64 with Swift 6.4
and default SwiftBuild. Two live runs and one local run agreed on the shared
checks. One live run and the local run used a fresh shallow clone.
[Proposal 0015](../proposals/0015-derive-adapters.md) and
[draft 0055](../drafts/0015/SPECLINK-SPEC-0055.yaml) remain pre-canonical.

| Draft pointer | Observation |
| --- | --- |
| `/acceptance/0` | In the validator matrix, generation and explanation accepted eight valid inputs and rejected the same 171 invalid inputs with matching diagnostics. Ventilation exercised projection only. The player probe stayed at L7 against required L8. |
| `/acceptance/1` | The external client's public API matched [#80](generic-outcome.md). Swift rejected 20 negative client fixtures. The [custom printer](../../../Experiments/OutcomeGeneration/Proof/Custom/PrintCommand.swift) changed cyan to magenta once, returned `.queued(.magenta)` and reported `.violated(.wrongInk)`. A separate incompatible reply failed compilation. |
| `/acceptance/2` | Two `--explain` calls produced identical bytes for each configuration (gate and player, printer, custom printer, all three). The descriptions agreed with the contracts and generated Swift. Changing either the selection or the contract invalidated the old catalog. |
| `/acceptance/3` | A jam returned `.sent(true)` but the closed first reading gave `.violated(.blocked)` despite a later opening. The live player kept the same first-frame rule across rollback. Separate controls rejected 16 invalid journals and offsets of ±501 ms. |
| `/acceptance/4` | Per profile, the contract gained a command mode (17 → 18 fields) and the selection shrank from ten fields to two. Top-level fields fell from 27 to 20, with only `profile` repeated across rows, down from nine repeated fields. |

## What the author still supplies

Each of the three old forwarding commands took seven nonblank Swift lines.
The [generator](../../../Experiments/OutcomeGeneration/Sources/OutcomeGenerator/emit.swift)
now writes those commands using the device's request and reply types.
Custom behavior still needs a handwritten command. Following
[0010](../proposals/0010-executable-intent.md), these counts measure copying.
They say nothing about development speed. Authors still review the passport
mapping, select providers and supply the independent target, observation
scope, sensor, comparison rule and report projection.

The SwiftPM plugin produced five copies of `Outcome.generated.swift` per
run. All 15 matched byte for byte within their configurations. Separate
validation calls generated four additional files per run.
Macro expansion placed the three
forwarded entry sites in `Outcome.generated.swift` and the custom site
in `PrintCommand.swift`.
Source coordinates cannot authenticate the observer.

## Live playback and replay

In each live run, 19 of 20 launches reached `play` and 18 recorded a first
frame. With 42 s at `play`, A showed 42 s first. B showed zero and then 42 s
in the same attempt. A fresh activation of A restored 42 s. Known positions of 10 s
and zero prevailed only for the same video in this session. Live offsets of
±500 ms met the limit and ±600 ms violated it. In each run, twelve calls
met the target, five missed the position and one showed another video.
Disabled playback was unavailable. When the first record was lost, the
result stayed unknown even though a later frame matched the 42 s target.

The attempt records differed only by ID between runs and by ID and
`catalogDigest` compared with #80. All 40 launch IDs and all 40 entry operation
IDs were distinct. Each replay matched its run. Offline controls rejected
37 archive substitutions per run. The [normalized rows](generic-outcome.md#reproducibility) retained SHA-256
`40dd082ba25fe4950e2dd4b200dcddc30c0698b378b07e29f0b558b0843d48f3`.

Each archive seal matched its report. The 67 report and 74 plan hashes
matched all 127 distinct files. The TicketGate passport matched separately.
FeaturePassport
`d41deca2cd548d21a8599fd6532dac493697b10e` resolved all seven player anchors
to the same four blobs as #80.

The runs reproduce a local example. They rely on a trusted adapter and
observer. Replaying a sealed archive cannot authenticate their observations
or authorize release. Findings remain `provider_reported` with admission
`not_evaluated`.
