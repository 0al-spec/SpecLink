# 0016 · Did resume improve, or did the requirement get easier?

**Proposed design for review.** Keep [0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml)
as written. [Draft 0056](../drafts/0016/SPECLINK-SPEC-0056.yaml) describes a
local review of one edit. [The design check](../reviews/semantic-diff.md)
records the available observations and the limits of the current tools.

## What a reviewer should see

> **The proposed wording permits a wrong start.**
>
> The viewer asked to resume this video at 42 s. Playback started at 0 s
> and jumped to 42 s. The existing rule rejects that start. The proposed
> rule accepts it. Both answers describe the same playback.
>
> **Still open.** Was a visible restart followed by a correction intended?
> The existing first-frame check and its regression scenario still protect
> the start. Keep them visible for review.

| | Existing promise | Hypothetical edit |
| --- | --- | --- |
| Which presentation counts? | The first one after resume | At least one during the same attempt |
| Required video | Requested video | Same |
| Expected media time | Known position of that video in this app session, otherwise the saved API position | Same |
| Tolerance | 500 ms inclusive | Same |
| One playback, first 0 s and later 42 s | Violated | Would meet the edited rule |

SpecDraft records the original rule and the request for a comparison
separately. The edit changes whether a visible restart counts as success.
It changes no frame. The owner has not approved a change to playback.

## Which statement changed?

Start at the [adopted product criterion](../reviews/player-resume-adoption.md),
`SPECLINK-SPEC-0052#/acceptance/0`, and its passport identity
`player.resume.preserves-position`. In the example the player has no known
position for this video in this session. Fix the target at 42,000 ms from
the API **before** the decision. A known zero would take precedence.

Use these two readings of the presentation rule. Both use the same
bounded pilot attempt, from resume entry through its synchronous return.
Keep the actual order of presentation, independent of media position.

- **First.** Inspect the first presented frame of this operation, even
  when it shows the wrong video. It must match the requested video and
  fall within the tolerance.
- **Any.** At least one frame presented by this operation must satisfy
  that same match. This is the proposed alternative for the comparison.

On complete, enabled attempts with a presentation, every matching first
frame is itself a matching frame. The reverse implication fails on
`[0 s, 42 s]`. This establishes strict weakening **of this rule**. It
does not require a search over all possible videos. A few agreeing tests
alone could never establish equivalence.

The [scenario map](../../../Examples/PlayerResume/scenarios.json) gives a
second reason to read beyond the edited line.

| Declaration or attempt | What the reviewer must preserve |
| --- | --- |
| `/acceptance/0` | Product promise and independent choice of the target |
| `/acceptance/1` and `SPECLINK-RESUME-0052-REGRESSION` | A later correct frame cannot repair a wrong start. The argument to `play` is observed separately. |
| `/acceptance/3` and `SPECLINK-RESUME-0052-LOSS` | Losing the first observation leaves the original result unknown. |
| `/acceptance/4` and `SPECLINK-RESUME-0052-ROLLBACK` | One `regression` attempt contributes here and to `REGRESSION`. Count it once. |

A change to the first clause alone leaves stronger checks in force.
On the same playback, the new wording permits the start while the existing
regression check still flags it. Show both answers. Leave the effect on
the whole specification and the owner's intent open.
If the author explicitly intends the weaker promise, review the affected
checks and their target expectations separately. Never rewrite them to
make the proposal pass.

## How the comparison works

### 1. Keep four questions separate

| Question | Evidence to show |
| --- | --- |
| Did the author change the intent? | The attributable decision and its scope. Without a new decision, show the proposed edit as unconfirmed. |
| What does each rule require? | Both source excerpts, their pinned addresses, the changed condition and its justification. |
| Did the implementation change? | Source and build identities, feature configuration and observed commands. A wording edit says nothing about a deployed binary. |
| What was observed? | The selected attempt, ordered presentation facts, omissions, verdict under the original rule and a separately labelled counterfactual. |

SpecDraft retains the author's decisions. SpecGraph supplies revisioned
declarations. FeaturePassport and SpecLink identify the operation, scenario
links and measured facts. HyperReview can present the result alongside its
existing comparison. A person decides whether the change is wanted.

### 2. Resolve both sides before comparing

For each side retain repository, declaration commit, node ID, path and
digest, criterion ID and acceptance pointer, scenario IDs and ordered
steps, passport and mapping pins. The declaration commit may differ from
the execution commit. A stable ID locates a candidate counterpart. Resolve
its meaning at each revision. A moved pointer needs an explicit alignment.
A missing or ambiguous mapping remains open. Never join on a title,
a Swift member name, list order or matching results.

For this paper exercise, the existing side is the pinned node and the
alternative is the **Any** paragraph above. Identify that paragraph by
the proposal revision when reproducing the exercise. There is no second
adopted node. In a future PR, a reviewer must confirm the translation
from both texts into rules. A model may suggest the translation and a
distinguishing example. An unconfirmed interpretation stays a hypothesis.

For this comparison the only changed field is the frame selector. Bind
the target source, requested video, operation boundary and tolerance
before naming that change. If several conditions change, separate them
and check the combined rule too. When neither reading implies the other,
look for a witness in each direction. A search that finds none establishes
only that no difference was found within its stated bounds.

### 3. Evaluate an observation once under each rule

Take one validated trace. Bind its run, artifact, activation, configuration,
session, attempt, operation and requested media to the original recording.
Preserve its original policy and recorded verdict. Evaluate the hypothetical
rule as a separate interpretation, retaining its source and the exact
facts it used. Do not relabel the recording as evidence collected against
a new node or count another execution.

| Ordered observations, target 42 s | First | Any | Reason |
| --- | --- | --- | --- |
| First 42 s | Met | Met | The first frame witnesses both rules. |
| First 0 s, later 42 s | Violated | Met | The late correction distinguishes the promises. |
| First reading lost, later 42 s | Unknown | Met | The later frame witnesses existence only. |
| First 0 s, subsequent observations incomplete | Violated | Unknown | The first reading suffices only for First. |
| Complete window, only 0 s | Violated | Violated | A complete window excludes a later match. |
| Confirmed feature off, no playback | Unavailable | Unavailable | No applicable playback took place. |

A partial trace can supply a positive witness for **Any**. Absence of a
match requires independently established coverage of the whole window to
support a negative answer. A missing first reading always leaves **First**
unknown. A command, receipt or absence of telemetry cannot establish
disablement. Reject a foreign operation, duplicate first slot, reversed
presentation order or inconsistent pins before issuing either finding.

The [history export](../../../Experiments/OutcomeHistory/export.py) carries
the original effect and finding. It cannot establish the late correction.
Read the trusted local journal while retained or report the missing
observation. A future minimal projection would need ordered, scoped frame
readings and an independent completeness statement. Never invent those
fields from a test name or a build flag.

### 4. Keep the existing comparison strict

[HyperReview's revision check][hr] compares **independent executions**
under aligned conditions. A changed node digest still produces
`not_comparable` with no pairs. Two conflicting declarations for the
same ID under one node digest remain invalid. Missing or different
canonical references still suppress the pairs. Never pass the same run
as both inputs.

When both implementation and rule change, use a separate row for each
independently observed attempt and a column for each rule. Moving across
a row isolates the change in interpretation. Moving down a column asks
whether observed behavior differs under the fixed rule, subject to aligned
conditions and available facts. Changing both at once cannot identify a
cause. Leave cells empty with a reason when alignment fails.

A review should expose the rule delta, the distinguishing trace, affected
checks, the first missing fact and the next decision. Retain
`provider_reported`, `bdd_verdict=not_evaluated` and
`admission=not_evaluated`. No graph mutation, test rewrite, release gate,
new rule engine or automatic natural-language proof is proposed here.

[hr]: https://github.com/SoundBlaster/HyperReview/blob/0e94c768c1dceac11dffc2132ec2e897d0059fcf/SPECS/37-outcome-revisions.md#L94-L150
