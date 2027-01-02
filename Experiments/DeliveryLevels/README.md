# M14 · Did rollback fix the first frame?

The pilot requests `clip-a` at 42 seconds. In the planned regression,
B receives 42 and its playback clock advances, yet the first frame shows
zero. A later frame returns to within 500 ms of 42 s. **B can reach L7
and still violate L8.** After switching back to A, which observation
tells us whether the first frame is correct again?

This [0060 pilot][60] runs its own `PlayerResume` executable in one
isolated channel on a Mac. It does not run `Current` from the [Player
example][model]. The comparison below uses `player.resume.preserves-position`
from the [frozen 0052 fixture][52]. The separate [Player](https://github.com/0al-spec/Player)
project owns `PLAYER-SPEC-0001#/acceptance/0`. These measurements cover
the SpecLink fixture.

| Activation | What to look for | Expected reading |
| --- | --- | --- |
| `releaseOnly` | Inspect the released bytes without launching the player | L3 analogue, L4 unknown |
| `A1` | A shows 42 s first | L8 matched |
| `B-off` | The running build confirms the flag is off | Unavailable, outcome unevaluated |
| `B1` | B starts at zero despite the correct command | L7 matched, L8 violated |
| `A2` | The same A artifact runs under a new activation | Only a fresh first frame can establish L8 |

Close each previous rollout interval when the channel switches. Keep its
findings. Reject a journal from another build or an earlier activation,
even when its times match. Replaying A1 cannot supply A2's observation.

The [local M14 review](../../.specgraph-workspace/docs/reviews/m14-delivery-levels.md) compares the five activations and the offline replay.

## Milestone handoff

On 2 January 2027 the owner accepted the **local M14 result** measured
at [`4deab182`](https://github.com/0al-spec/SpecLink/commit/4deab182e82dffffd1e31e188ca41b5160dbe2be).
[PR #98](https://github.com/0al-spec/SpecLink/pull/98) merged at
[`6410120`](https://github.com/0al-spec/SpecLink/commit/6410120683996709c126d11c5a16552777c83239).
SpecDraft `speclink` records `roadmap-m14-accepted` at revision
`8ee3c4f227b04cfba33fa67537197316`. [0060][60] remains `outlined`.
Admission stays `not_evaluated`.

The separate [M15 pilot](Lenses.md) adds a build-specific argument test
and seven read-only lenses for the same criterion. M16 remains planned.

## Read one report

The [collector](pilot.py) returns `digest`, `provenance`, `report`,
`scenarios` and `derivedControls`. In `provenance`, follow the passport
ID and version, criterion and `resume-position` binding to the
`Player.resume(run:present:)` source anchor. Its historical revision
identifies the declaration. Each activation’s `scope.source` identifies
the commit built for this run. Both configurations use `-c release`.
B adds `-Xswiftc -DREGRESS_START`. Compare `provenance.configurations`
with each activation’s `flags`, then `scope.build` with `installed`.
The [installer](collect.py) copies the executable unchanged.

Start with every criterion in the [fixture passport][passport] for each
activation. `player.resume.handles-expired-token` stays visible at L0 with
a gap at L1. Absence of observations says nothing about token handling.

| Level | Local evidence and limits |
| --- | --- |
| L0 specified | Criterion in the pinned passport version. |
| L1 implemented | Reviewed implementation binding plus the producer's source revision. The Swift reader does not inspect Git. |
| L2 built | Build record for that source, configuration and artifact digest. |
| L3 released | Delivery of the selected bytes to the isolated channel, including the transformation and rollout interval. |
| L4 running | Launch of the selected build under this activation. Reading installed bytes alone stops at L3. |
| L5 exposed | AppKit draws the Resume button. The pilot verifies its bounds and the panel’s visibility before calling `performClick(nil)` once. An enabled flag alone leaves exposure unknown. |
| L6 executed | Both `execution` (the decision in the linked trace) and `command` (the argument at play entry) belong to the operation. This level does not require equal values. |
| L7 effect committed | A separate read of the CoreMedia timebase checks that the playback clock advances before presentation. A command receipt alone cannot establish this. |
| L8 outcome completed | The first Metal presentation callback and decoded marker identify the video and media time. A different clip or an out-of-range first frame violates the criterion. A missing first observation stays unknown. |

The [button click](Sources/PlayerResume/Engine.swift) is programmatic.
The pilot measures neither human input nor attention. If the enabled
panel or button cannot be confirmed visible, the pilot skips the click.
Only launch and flag observations remain. The attempt ID scopes them
without a resume receipt. L5 is the first gap, and both availability and
outcome stay `unknown`. In `B-off`, the disabled guard runs without a
play call. Availability is `unavailable` and outcome is `not_evaluated`.

The [player adapter](Sources/PlayerResume/Entry.swift)
checks the decision, input and output links before exporting the two L6
observations. For L7 the CoreMedia rate must be 1 and the playhead must
advance beyond the seek position. An unreadable clock or a timeout leaves
L7 `unknown`. A rejected clock start yields `engineFailed` and L7 `violated`.

[0052][52] `/acceptance/0` uses this video's known position in the
current session, including zero. Each live attempt starts a fresh process
without history, so the independently fixed API target is 42,000 ms.
The inclusive interval is 41,500–42,500 ms. The restart above exercises
`/acceptance/1`. A later correction cannot change the first slot.

In `report.activations[].criteria[]`, read `levels` for individual findings
and `matched` for the ordered chain of successful applicable levels. `firstGap` locates the first missing or
failed requirement. With required exposure missing, the chain stops at
the L4 analogue even if L6–L8 have observations. Only a policy explicitly
excluding L5 lets the chain continue without crediting L5.

## Reproduce from the repository root

Use a checkout with committed inputs, Swift 6.4, Python 3.9+, Git and
an interactive macOS desktop with an unlocked Metal display. Set `work`,
`scratch` and `cache` to absolute paths outside the checkout. Keep each
path outside the other two. The first two must not exist yet.
The cache can be shared.

```sh
commit=$(git rev-parse HEAD)
python3 -B Experiments/DeliveryLevels/pilot.py collect \
  --work "$work" --scratch-path "$scratch" --cache-path "$cache" --source "$commit"
```

Inspect `scenarios` for `firstGap`, `outcome` and `asPlanned` per activation.
The collector retains valid histories that differ from the plan. For
example, a missing first frame in B1 yields `unknown` even when the later frame is present. A false
`asPlanned` records the discrepancy. Keep only `projection.json` inside
`$work/evidence` and save the JSON output’s `digest` separately. For replay,
set `digest` to that exact value including the `sha256:` prefix. Use the
retained projection and the trusted reader from the same build.

```sh
reporter="$scratch/reporter/delivery-report"
python3 -B Experiments/DeliveryLevels/pilot.py replay \
  --evidence "$work/evidence" --digest "$digest" --reporter "$reporter"
```

Replay uses the matching checkout and trusted reader without launching the
player. Keep the evidence private for at most one day. The [Swift reader](Sources/DeliveryReport/Driver.swift)
takes a projection, passport and policy in that order. A successful exit
means it could evaluate the input. Inspect each criterion for violations.

On Linux, `client-delivery-levels` builds the reader and runs Swift tests
and synthetic collection and replay checks. It does not launch AppKit or
Metal. To run the synthetic checks with the local reader, use

```sh
python3 -B Experiments/DeliveryLevels/test_pilot.py --reporter "$reporter"
```

Read `derivedControls` as variations on the captured history. For the
planned B1 run, `missingExposure` opens a gap at L5 and `excludedExposure`
marks it inapplicable. `missingFirst` leaves L8 unknown even with a later
frame. `commandOnly` retains the L6 pair and leaves L7 unknown. Expect
rejection for `staleA1`, `crossedBuild` and `foreignOperation`. These
controls add no independent playback observations.

## Authority

The [proposed levels][levels] require production at L3 and L4. Both are
`pilot_analogue` here. Following the [linked delivery signals][signals]
distinction, a CI observer reading an artifact cannot establish a launch
on the target. The [report](Sources/DeliveryLevels/Report.swift) is local
and `provider_reported`. Tests, production coverage and [admission][33]
remain `not_evaluated` in it.

The [earlier pilot][pilot] keeps passport `0.1.1` and its original
`player.first-frame.presented` probe at L7. M14 [pins its own interpretation](policy.json)
of the observations. It requires `enginePlaying` for L7 and compares the
first frame at L8. Historical presentations cannot supply the missing
clock observation. The [Player model][model] and [M13 tests][tests] do
not supply runtime evidence for this rollout.

[60]: ../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0060.yaml
[52]: ../PlayerResume/Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml
[33]: ../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0033.yaml
[passport]: ../PlayerResume/passport.json
[pilot]: ../PlayerResume/README.md
[model]: ../../Examples/PlayerResume/README.md
[tests]: ../GeneratedPlayerTests/README.md
[levels]: https://github.com/0al-spec/FeaturePassport/blob/05d67e706951cdeb48f5d05f14d450fa8f4ef8b7/docs/proposals/0001_feature_runtime_evidence_layer.md
[signals]: https://github.com/0al-spec/FeaturePassport/blob/05d67e706951cdeb48f5d05f14d450fa8f4ef8b7/docs/contracts/linked-delivery-signals-v1.md
