# 0012 · Where did playback resume in each build?

**Historical proposal.** References to 0052 below mean the
[adopted revision](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml).
After the [ownership split](../0052-client-boundary.md), [Player](https://github.com/0al-spec/Player)
owns `PLAYER-SPEC-0001` and [current 0052](../../specs/nodes/SPECLINK-SPEC-0052.yaml)
covers the SDK comparison.

The original proposal extends [Executable Intent](0010-executable-intent.md) to two builds in one
isolated channel. The [adoption record](../reviews/player-resume-adoption.md)
traces the [original draft](../drafts/0012/SPECLINK-SPEC-0052.yaml) to
the node at `outlined`. The [pilot report](../reviews/player-resume-pilot.md)
retains its original draft binding and local observation limits.

A viewer returns to a saved video at 42 seconds. The [SpecScope example][player]
shows the value passed to `play`. Build A could show the right frame while B
starts from the beginning, even if both pass the same argument test. The
[release question][release] is which properties of each delivered build
the observations support. These are proposed controls, separate from run results.

## Choose the expected position before calling resume

For `player.resume.preserves-position`, compare the media time of the first
frame shown after resume with the position expected for that video. A
difference of at most 0.5 seconds in either direction meets the criterion.
The tolerance measures distance along the video. Startup latency is a
separate question.

At app session start every video has unknown player time. Once playback
establishes a position, prefer that position for the same video until the
session ends. Switching videos changes which position applies. Starting a
new session makes all previous player positions ineligible. The pilot
assumes a known API position. It leaves missing API state open.

| State before resume, with API position 42 s | Expected media time |
| --- | ---: |
| This video has never played in this session (`.unknownTime`) | 42 s |
| This video last played at 10 s in this session | 10 s |
| This video has a known position of zero in this session | 0 s |
| Only a different video has a position of 10 s | 42 s |
| A previous session has a position of 10 s for this video | 42 s |

Fix each expectation from the fixture history before calling the player.
Check each against an independently observed first frame. For the session
control, establish 10 seconds for the original video, then resume a
different video at 42 seconds. Exit the first process. In a second process
resume the original video with the same API position of 42 seconds. Bind
both launches to independently observed process and session identities.
The second process should show a first frame within tolerance of 42 seconds.

At 10 fps, present first frames at 41.5 and 42.5 seconds to check the
inclusive limits around 42 seconds. Present 41.4 and 42.6 seconds to
check both violations. Separately test the numeric comparator with 41.499
and 42.501 seconds against 42, and with 42 against 10. All three
comparisons should fail. These numeric inputs supply no frame observations.

## Observe the first presentation

[0050](../../specs/nodes/SPECLINK-SPEC-0050.yaml) separates an independent
rule from the argument and return. [0051](../../specs/nodes/SPECLINK-SPEC-0051.yaml)
links a selection to a particular call. Use those distinctions here. The
caller or the player may resolve the effective position. The product
criterion leaves that choice open.

Each row below expects 42 seconds. In the zero-argument controls the test
deliberately replaces the argument with zero. The player can restore 42
seconds only when it already knows that position for this video in the
current session. With unknown time it leaves the argument alone.

| API | Player history | Actual argument | First frame shown | Outcome for this attempt |
| ---: | --- | ---: | ---: | --- |
| 42 s | Unknown | 42 s | 42 s | Meets the criterion. |
| 42 s | Unknown | 42 s | 0 s | Violates it, even if a later frame shows 42 s. |
| 42 s | Unknown | 0 s | 0 s | Violates it. The player has no position to restore. |
| 42 s | Known 42 s | 0 s | 42 s | Meets it. Keep the changed input visible. |
| 17 s | Known 42 s | 0 s | 42 s | Meets it. The current session takes precedence. |
| 42 s | Unknown | 42 s | Unobserved | Unknown. The call remains observable. |

Observe the argument at entry to `play`. Independently obtain the video and
media time from the first presented frame for that resume attempt. For
example, read a marker from the presented image and confirm presentation of
that same image at the display surface. Seeking, decoding, queuing a buffer
or returning from `play` alone cannot establish presentation. State where
the observer stops. A simulated surface supports a simulation claim only.
A presentation signal alone cannot establish what a person saw.

Record the requested video and the displayed video separately. If this
operation shows a different video at 42 seconds, the outcome violates the
criterion. A frame from another operation at 42 seconds yields a scope
mismatch. It supplies no outcome for this attempt. If the first frame
record is missing, leave the result unknown. Never substitute the first
surviving sample for an unobserved first frame.

## Read the report by release

1. Pin the [criterion mapping](../../specs/nodes/SPECLINK-SPEC-0030.yaml)
   to the draft digest and zero-based pointer below. Start with each build's
   declared FeaturePassport properties. Include `player.resume.handles-expired-token`
   as a [coverage control][control] with no observations. Keep its row even in an
   empty journal. The pilot defines no token policy.
2. Record source, toolchain, configuration, selected tests and tested artifact.
   Track the final artifact through delivery to the active executable. Keep
   the input and output identities if packaging changes it. A test result
   applies to the tested build and case only.
3. Join observations within the selected build, configuration, activation,
   launch, session, requested video and attempt. Show test results, delivery, availability,
   execution, effect, outcome and admission separately. Link each result or
   gap back to the criterion. Identify the last supported step and the first
   missing or contradictory one.
4. Compare enabled A and B with the same saved position. Inject the wrong
   first frame in B. Separately confirm B with resume disabled, lose a frame
   observation on enabled B and supply A's journal for B. Report confirmed
   unavailability, an unknown outcome and a scope mismatch respectively.
   Silence alone supplies no cause and says nothing about usage.
5. Activate A again and confirm which artifact ran. Require new observations
   under that activation. Preserve the earlier A and B results. Replay the
   comparison from retained inputs and check that it yields the same findings
   without adding attempts.

Keep only permitted projections, such as synthetic media positions, local
references and artifact digests. The pilot trusts the local observers.
Matching values establish neither origin nor causation. The findings stay
`provider_reported` with [admission](../../specs/nodes/SPECLINK-SPEC-0033.yaml)
`not_evaluated`. No production exposure or population rate follows from
these runs.

## Draft review

Only `SPECLINK-SPEC-0052#/acceptance/0` names the playback promise. The
remaining checks concern the pilot. Scenario IDs start with `SPECLINK-RESUME-0052-`.

| Pointer | Scenario suffixes | Question |
| --- | --- | --- |
| `/acceptance/0` | `UNKNOWN`, `KNOWN`, `SCOPE`, `BOUNDARY` | Which position governs and how close is close enough? |
| `/acceptance/1` | `REGRESSION`, `RECOVERY` | Can an argument and a presentation disagree in both directions? |
| `/acceptance/2` | `OFF`, `FOREIGN` | Was this build active and the feature available? |
| `/acceptance/3` | `LOSS`, `INVENTORY` | Which obligations still lack observations? |
| `/acceptance/4` | `ROLLBACK`, `REPLAY` | Can a reviewer reproduce the comparison without reusing an earlier attempt? |

[player]: https://github.com/0al-spec/SpecScope/blob/7a21d00764942415daf8621076d035029188f30f/README.md#L119-L152
[control]: https://github.com/0al-spec/SpecScope/blob/7a21d00764942415daf8621076d035029188f30f/README.md#L439-L445
[release]: https://github.com/0al-spec/SpecScope/blob/7a21d00764942415daf8621076d035029188f30f/README.md#L805-L833
