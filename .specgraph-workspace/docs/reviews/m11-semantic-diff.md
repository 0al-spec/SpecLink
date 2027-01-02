# M11 · Would a later correction hide a restart?

The player received **42 seconds**, showed **zero**, then reached **42**.
[0052][52] counts the first frame, so this start violated the requirement.
Counting *any* matching frame would accept that same playback.
The question for the owner is whether a visible restart should be allowed.
The recording and its verdict remain unchanged.

This review follows [0017][17] and [0057][57] using
[HyperReview #86](https://github.com/SoundBlaster/HyperReview/pull/86)
at [`5ef1150e`][hr]. The comparisons below use manually aligned rules
for `player.resume.preserves-position`. They leave the adopted rule in force.

## Two executions, four aligned activations

On macOS with Apple Swift 6.4, [OutcomeGeneration][live] ran with `--live`
at [`4ffe6841`][base] and independently at [`7c57a933`][head]. Each run
had its own Swift catalog and history. Of 20 generated calls per run, one
was disabled and 19 reached `play`. Eighteen had an observed first frame.
One lost the first reading but retained a later match.

[`outcome-diff`][diff] returned `comparable`. Each row compares the selected
attempts of the two runs. The rollback has a fresh activation.

| Activation | `4ffe6841` | `7c57a933` |
| --- | --- | --- |
| A | 42 s · met | 42 s · met |
| B disabled | unavailable | unavailable |
| B enabled | 0 s · violated | 0 s · violated |
| A after rollback | 42 s · met | 42 s · met |

The restart occurred on both revisions. The comparison found no new
regression in these four pairs. The declared expired-token property
remained unobserved in both runs.

## What changed under another reading?

[`semantic-diff`][guide] evaluated the `7c57a933` observations again.
It kept the video, session, operation and observation window fixed.
The following pointers belong to 0057. Scenario names omit the prefix
`SPECLINK-DIFF-0057-`.

| Criterion and scenarios | Finding |
| --- | --- |
| `/acceptance/0` · `SOURCE` | The review resolved 0052 `/acceptance/0`, the passport criterion and the [scenario bindings][map]. It showed the changed clause beside the original under the same ID. [Controls][controls] rejected ambiguous bindings and altered steps. The proposed readings still need an owner decision. |
| `/acceptance/1` · `RESTART` | Every matching first frame witnesses *Any*. The reverse fails on the restart. This was the only observed `violated` → `met` selector change. The [regression check][52] at `/acceptance/1` still rejects it. Its `REGRESSION` and `ROLLBACK` links count as one attempt. |
| `/acceptance/1` · `COMBINED` | Exact *First* rejected both `minus-limit` and `plus-limit`, where ±500 ms had passed. For *Any exact*, two **synthetic closed windows** distinguish both directions. A single 41.5 s frame meets only the original rule. Zero followed by 42 s meets only *Any exact*. Neither control adds an execution. |
| `/acceptance/2` · `LOSS` | Without the journal, the recorded violation stands and *Any* is unknown for the restart. When the first reading is lost, a later matching frame supports *Any* alone. The live journal cannot exclude a match throughout the window. |
| `/acceptance/2` · `PRIORITY` and `EXECUTE` | The complete archive already distinguishes position priority. Only the restricted search below requested a new example. One reviewed Swift run added a single independent observation. |
| `/acceptance/3` · `RUNS` | [Comparison controls][guards] returned `not_comparable` with no pairs for a changed node digest. Reusing the same execution was rejected. Evaluating another reading supplies no second run. |

Seven public sources matched their pinned Git bytes by SHA-256.
The [four excerpts][sources] matched their source lines. The local
[projector][intent] checked five citations using a trusted SpecGraph
reader at `eab36877`. The private wording
and revision history stay local. Attribution establishes who proposed
a reading. It grants no authority to change 0052.

## Why run one more example?

The full search already found `known-zero` and other distinguishing cases.
For the missing-example control, only `recovery` entered the local priority
search. Both the saved and known positions were 42 s, so this selection
could not distinguish them. HyperReview produced `resume-priority.swift`
as `unexecuted` and retained the complete original comparison.

The operator reviewed the Swift example before running [ResumePriority][probe]
at [`d5752766`][runner]. The SHA-256 of `resume-priority.swift` was
`35832c3c0286073baa35168d58843c967c16e2a58f14f1cde6daa05bc88b3b2b`.
The runner and 84 measured sources were checked. The plan fixed both
expectations before launch. A preceding pause established zero for this
video in the same session. The saved API position was 42,000 ms.
The [Metal observer][observer] read a zero marker on the first presented
drawable after the pause. The same observation met the adopted target
and violated the hypothetical saved-first rule.

All 20 original rows remained intact. With the separate attempt, the
review counted 19 observed first frames, one missing first reading and
one disabled attempt. Repeating the CLI comparison with identical inputs
produced byte-identical JSON and Markdown without relaunching the player.

## Repeat the check

1. Collect two [live runs][live]. Export [histories][history] with separate
   catalog and scenario pins. Use [`outcome-diff`][diff] for the pair.
2. Run [`semantic-diff`][guide] on the second export with and without
   `--journal-root`. Search the full archive first. With the journal,
   add `--position-attempt "$RECOVERY_SHA256"` using the full `attempts[].attempt`
   value for `recovery` from that report.
3. Follow [ResumePriority][probe] to inspect the generated source, retain
   its reviewed digest and run it once. Repeat the same selection with
   `--witness`, `--witness-sha256` and `--reviewed-example-sha256`.
   Keep run artifacts private under the [one-day retention limit][history].

The 12 [offline controls][offline] and 591 HyperReview tests with Hypercode
passed. These counts describe test executions. The local presentation
observer and provider remain trusted inputs. The search covers the supplied
attempts and explicit controls. It cannot establish general equivalence or
what a viewer perceived. Findings remain `provider_reported` with
`bdd_verdict` and `admission` at `not_evaluated`.

[52]: https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml
[57]: ../../specs/nodes/SPECLINK-SPEC-0057.yaml
[17]: ../proposals/0017-swiftproof-roadmap.md
[live]: ../../../Experiments/OutcomeGeneration/README.md#check-live-playback
[intent]: ../../../Experiments/ResumePriority/intent.py
[history]: ../../../Experiments/OutcomeHistory/README.md#export
[map]: ../../../Examples/PlayerResume/scenarios.json
[probe]: ../../../Experiments/ResumePriority/README.md
[offline]: ../../../Experiments/ResumePriority/test_m11.py
[observer]: ../../../Experiments/PlayerResume/Sources/PlayerResume/Presentation.swift
[base]: https://github.com/0al-spec/SpecLink/tree/4ffe6841ffa9d938ad9f2e2f0db928aad9808e14
[head]: https://github.com/0al-spec/SpecLink/tree/7c57a933dcb72e5b8d43c8cbbb02f7fbe2e42252
[runner]: https://github.com/0al-spec/SpecLink/blob/d57527668664b2a4289314f650e4c5aa7e492fde/Experiments/ResumePriority/m11.py
[hr]: https://github.com/SoundBlaster/HyperReview/tree/5ef1150e93da9caf94c7cacf62c80bf3656624fc
[sources]: https://github.com/SoundBlaster/HyperReview/blob/5ef1150e93da9caf94c7cacf62c80bf3656624fc/hyperreview/resume_readings.py#L250-L265
[guide]: https://github.com/SoundBlaster/HyperReview/blob/5ef1150e93da9caf94c7cacf62c80bf3656624fc/SPECS/38-player-semantic-diff.md
[diff]: https://github.com/SoundBlaster/HyperReview/blob/5ef1150e93da9caf94c7cacf62c80bf3656624fc/SPECS/37-outcome-revisions.md
[controls]: https://github.com/SoundBlaster/HyperReview/blob/5ef1150e93da9caf94c7cacf62c80bf3656624fc/tests/test_semantic_diff.py
[guards]: https://github.com/SoundBlaster/HyperReview/blob/5ef1150e93da9caf94c7cacf62c80bf3656624fc/tests/test_outcome_scenarios.py
