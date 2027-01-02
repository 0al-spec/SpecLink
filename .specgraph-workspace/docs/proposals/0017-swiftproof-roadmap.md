# 0017 · SwiftProof roadmap · M11–M16

**Accepted · 2 January 2027.** The [adoption record](../reviews/m11-m16-adoption.md)
links the original proposal and six drafts to canonical nodes 0057–0062.
The owner requested implementation of M11–M13. M14–M16 remain planned.

A viewer resumes a video at 42 seconds. The player receives 42, shows
zero, then jumps to 42. A test of the argument passes. What would let
the author spot the regression, keep it out of the next build and tell
whether the fix reached the viewer?

[Executable Intent](0010-executable-intent.md) sets the
[accepted direction](../reviews/m10-adoption.md). At each step compare
the result with both its immediate input and the author's original
obligation. A test may faithfully check an incomplete specification.
SwiftProof is the working name for the Swift tools in this proposal.

The `speclink` SpecDraft sketch records the direction and request at
revision `f3a8c79c1e3e4a3f8b3e780d7e6fe6aa`. The source references are
`roadmap-evidence`, `roadmap-swift`, `roadmap-next`, `roadmap-m11` through
`roadmap-m16`, `roadmap-next-order`, `roadmap-next-cost` and
`roadmap-next-request`. All six nodes entered at `outlined` with
`gate_state: none`. The adoption decision adds no acceptance evidence.

## Where to start

**Implement M11 → M12 → M13 first.** Find a change that matters, make the
actual call observable, then generate a test that would catch the defect.
In parallel, review evidence separately for [0050 · generated dependencies][50],
[0051 · SpecificationTrace][51] and [0052 · Player.resume()][52].
All three are canonical and `outlined` at this writing. Keep their existing
criteria, findings and lifecycle decisions intact.

| Canonical node | Question to answer | Canonical parent |
| --- | --- | --- |
| [0057 · M11 Semantic Diff][57] | Which behavior would become acceptable? | [0030 · Criterion mapping][30] |
| [0058 · M12 SwiftProof Developer Experience][58] | Can I declare a rule once and inspect what the receiver got? | [0050 · Generated dependencies][50] |
| [0059 · M13 Generated Swift Testing cases][59] | Which generated test catches the restart? | [0013 · Typed client bindings][13] |
| [0060 · M14 FeaturePassport L0–L8][60] | Which build ran, and did the viewer get the right start? | [0030 · Criterion mapping][30] |
| [0061 · M15 SpecSpace product lenses][61] | Can I follow that answer back to a specific observation? | [0031 · Product lenses][31] |
| [0062 · M16 SwiftProof SDK][62] | Can another developer reproduce the failure in their own project? | [0034 · SDK readiness][34] |

In the [SpecSpace preview](../../../Tools/README-roadmap.md), follow each
parent to its milestone. In YAML, `refines` points back to that parent.
Only M13 `depends_on` M12 because its generated cases consume the typed
addresses. The implementation order above is a priority. A `relates_to` edge
offers context, for example M11's playback example in 0052. It triggers
no automatic invalidation or lifecycle change.

## M11 · Review the rule before accepting the result

[The original pilot](../reviews/player-resume-pilot.md) observed the
restart. [Draft 0056](../drafts/0016/SPECLINK-SPEC-0056.yaml) explores
one hypothetical selector change in [proposal 0016](0016-semantic-diff.md).
The [HyperReview #84 pilot](https://github.com/SoundBlaster/HyperReview/blob/3c8cacfcd227ed072c95aad12d473102487d3939/SPECS/38-player-semantic-diff.md)
already searches one recorded experiment offline. It compares two
hand-selected readings, *First* and *Any*, with the same target and
tolerance. History alone cannot establish a later correction after a
wrong start. A retained journal can supply that witness, but the pilot
cannot establish complete coverage. It neither generates tests nor runs
the player.

M11 would detect changes to other conditions, search across authorized
records and generate a missing check. Start with the author's exact words
in SpecDraft. Keep the proposed interpretation beside them. A model can
suggest a reading and a counterexample. Only the owner can confirm the
meaning and decide to change the obligation.

For each revision, resolve the SpecGraph node and digest, acceptance
pointer, passport criterion and ordered BDD steps. Flag an ambiguous
mapping or a changed condition behind the same ID. For
`player.resume.preserves-position`, compare the following examples
within the same video, session and bounded attempt. Each row changes
only the named conditions. These are review controls.

| Hypothesis | Example | Existing 0052 | Hypothetical reading |
| --- | --- | --- | --- |
| Accept any matching frame | Target 42 s, first 0 s, later 42 s | Violated | Met |
| Accept any exact match | Target 42 s, only 41.5 s shown | Met at the inclusive limit | Violated |
| Prefer saved time over known player time | Known zero, saved 42 s, first 0 s | Met | Violated |
| Accept any matching frame | Target 42 s, first observation lost, later 42 s | Unknown | Met |

With the same tolerance every valid first frame witnesses a match.
The restart disproves the converse. Requiring an exact match as well
changes the answer in both directions across the first two examples.
A matching later frame cannot repair the original finding. A negative
answer for *any* requires coverage of the whole window. The unchanged
`/acceptance/1` and `REGRESSION` scenario still protect the first frame.

Search authorized, scoped attempts before generating examples. Count an
attempt once across all scenario links. If only the exported verdict
survives, [the later frame may be unavailable](../reviews/semantic-diff.md).
Show the gap. A bounded search with no witness leaves equivalence open.

Suppose known and saved positions agree in every retained attempt.
Generate a minimal Swift example with known zero and saved 42 seconds.
Fix both expectations before execution. After review, run it once and
observe the first frame independently. If it shows zero, the original
rule holds and the proposed priority would fail. Keep earlier results
and add exactly one attempt. This single targeted run extends 0056.
M13 handles repeatable generation for a whole test plan.

For M11, extend the HyperReview report to show the changed words,
affected checks, trace, alternative result and
owner question together. Place each independent execution on its own
row and each reading in its own column. Across a row the behavior is
fixed. Down a column compare only aligned executions. Keep the recorded
verdict. Ordinary Outcome comparison with different node digests still
returns `not_comparable` and no pairs. A replay adds no execution.

## M12 · Write the Swift rule once

Use [M10's parcel](0010-executable-intent.md#check-the-rule-separately-from-the-handoff)
to compare an explicit client with a generated one. The author supplies
the rule, the binding behavior and the renderer. The composition root
injects the template reader. The binding object alone receives that port.
Resolve typed Swift addresses from pinned SpecGraph and Ontology declarations
through the passport mapping. Connect `@SpecObject`, the SpecificationCore
predicate and `DecisionFlow` without copying IDs or assembling samples in
application code. On first integration count copied IDs and manually
assembled observed calls across the generated client. Both targets are zero.

**Inspect** should trace a binding from the criterion to the Swift role,
port, projection and test. **Explain** should show how an express choice
became a standard job despite a final `EXPRESS` mark. The application
provides a witness at renderer entry, before a template can mask the input.
A missing sample leaves a gap. Compare fault detection with the explicit
client in the same recording mode. Preserve domain behavior in all modes.
Neither a lost input nor disabled recording rules out substitution.
A stale address blocks generation. Keep
the [generated-call experiment](../reviews/generic-outcome.md) and the
[public client trial](../reviews/automatic-admit.md) as controls for
drafts 0054 and 0053. Their results cover the tested clients only.

## M13 · Make the restart a permanent test

Today [GenerateSpecScenarios](../../../Developer/README.md#generate-test-keys-for-a-specobject)
generates typed keys from existing BDD declarations and checks their
bindings. The [Player tests](../../../Examples/PlayerResume/Tests/PlayerResumeTests/PlayerResumeTests.swift)
use those keys in `@Test(.verifies(...))`. The author writes the test
bodies and assertions.

[SpecLink #82](https://github.com/0al-spec/SpecLink/pull/82) explores
command generation for draft 0055. A reviewed contract selects a generated
`@SpecObject` that forwards a typed request or a custom command supplied
by the author. The scenario reader checks the binding in either mode.

M13 would generate executable Swift Testing cases from a reviewed case
inventory, pinned criteria and ordered BDD steps. Reuse M12's typed
binding mechanism from the parcel example in a separate Player client.
Keep the expected value independent of the player, its argument and
the recorded outcome.

Exercise both inclusive limits, a different video, a lost first observation
and the two frame orders `[0, 42]` and `[42, 0]`. Run the approved example
against the reference and a deliberately weakened implementation.
The latter should fail the restart test. Drop that test from generation,
then filter it from execution in a separate run. The first run must name
the omission. The second must report `no_result`. Neither can claim
coverage from the other passing cases.

Keep the test count and IDs unchanged, then omit or reorder a `Then`
step. Report the scenario ID and first differing step pointer against the
pinned declaration. Bind each result to its revision, case, test target,
build and run. A passing result from the old revision or the control
build cannot cover the new assertion or the mutant.

## M14 · Follow one release through rollback

Use the [proposed FeaturePassport levels][levels] as questions. L3 and
L4 require production. An isolated release and launch exercise local
analogues only. Start from the full property inventory, including
`player.resume.handles-expired-token` with no observations. Follow
[linked delivery signals][signals] for the selected target. A CI observer
can inspect an artifact without witnessing anyone run it.

| Levels | Required distinction |
| --- | --- |
| L0 specified, L1 implemented | Which versioned criterion maps to which source declaration? |
| L2 built, L3 released | Which artifact and configuration did the build produce? Which transformation and rollout put it in production? |
| L4 running, L5 exposed | Which activation ran in production? Which audience saw the feature under which flags and in which interval? |
| L6 executed, L7 effect committed | Did the path run? Did an independent witness see the playback engine enter the playing state? |
| L8 outcome completed | Did the first frame show the requested video within tolerance? |

Count only successful applicable levels in sequence under the pinned
policy. Mark an explicitly excluded L5 inapplicable. Where exposure is
required, an enabled flag alone leaves a gap. Retain later observations.
An accepted command alone cannot establish L7. A wrong first frame leaves
L8 unmet even if playback started. Confirmed disablement makes playback unavailable.
Rollback closes B's active interval. Require fresh observations for the
new activation of A and retain both earlier results. A pilot cannot
establish production reach or decide [admission][33].

## M15 · Follow the same criterion in SpecSpace

[SpecSpace #468](https://github.com/0al-spec/SpecSpace/pull/468) records
a proposal. The local roadmap preview shows graph relationships only.
For the proposed product views, pin the revision, criterion, build,
configuration, activation and operation wherever applicable.

Follow **Intent** to the original first-frame promise, **Implementation**
to the selected Swift declaration, **Verification** to the passing argument
test and **Delivery** to the activated artifact. **Runtime** shows what
the receiver got. **Outcome** shows the wrong start or the first missing
observation. **Quality** keeps [SIB][32] tied to its source revision.
An uncollected metric stays unavailable. Compare a human view and an
agent read under the same permissions. Both should cite the same scoped
sources, disclose the same gaps and leave restricted values private.

## M16 · Hand the kit to a second developer

Give another developer a pinned SwiftPM distribution, a supported toolchain
matrix, DocC instructions and an optional agent skill. Start outside this
repository. Separate runtime dependencies from build plugins and macros.
Identify executable tools and their trust requirements before use.
Bind a new operation through the public API, replay the retained match,
substitution and loss, then perform a fresh run. Compare stable findings
and check that the new identities belong only to that run.

Try a compatible upgrade and an unsupported catalog version. The latter
should explain how to recover. Keep provenance, licenses,
[third-party notices](../../../THIRD-PARTY-NOTICES.md) and permission to
publish visible even after a successful installation.

## How to tell whether this helped

Compare the explicit and generated paths on the same fixtures and pins.
Measure initial setup, one rule change and an unchanged repeat separately.
Include mappings, build setup, tests and review in the accounting.

| Measure | What to record |
| --- | --- |
| Author effort | Meaning decisions, manual actions, repeated declarations and transfers between tools. |
| Agent effort | New judgments, repeated operations, model calls and input/output tokens. Mark unavailable counts explicitly. |
| Generation | Generated bindings and tests divided by their respective planned totals. List unsupported items and manual additions. |
| Detection | Seeded defects caught out of those exercised, escaped defects, false alarms on valid controls and unsupported successes on missing or contradictory evidence. |

Require zero unsupported successes on the negative controls. A shorter
workflow earns credit only if it preserves detection. Replay unchanged
inputs with zero manual transfers and zero model calls. Compare findings,
gaps and links against the original evidence without counting new runs.
Use direct Swift checks and scoped observations first. A separate proof
engine is optional. Local reports remain `provider_reported` with
`bdd_verdict` and `admission` at `not_evaluated`.

[13]: ../../specs/nodes/SPECLINK-SPEC-0013.yaml
[30]: ../../specs/nodes/SPECLINK-SPEC-0030.yaml
[31]: ../../specs/nodes/SPECLINK-SPEC-0031.yaml
[32]: ../../specs/nodes/SPECLINK-SPEC-0032.yaml
[33]: ../../specs/nodes/SPECLINK-SPEC-0033.yaml
[34]: ../../specs/nodes/SPECLINK-SPEC-0034.yaml
[50]: ../../specs/nodes/SPECLINK-SPEC-0050.yaml
[51]: ../../specs/nodes/SPECLINK-SPEC-0051.yaml
[52]: https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml
[57]: ../../specs/nodes/SPECLINK-SPEC-0057.yaml
[58]: ../../specs/nodes/SPECLINK-SPEC-0058.yaml
[59]: ../../specs/nodes/SPECLINK-SPEC-0059.yaml
[60]: ../../specs/nodes/SPECLINK-SPEC-0060.yaml
[61]: ../../specs/nodes/SPECLINK-SPEC-0061.yaml
[62]: ../../specs/nodes/SPECLINK-SPEC-0062.yaml
[levels]: https://github.com/0al-spec/FeaturePassport/blob/d41deca2cd548d21a8599fd6532dac493697b10e/docs/proposals/0001_feature_runtime_evidence_layer.md
[signals]: https://github.com/0al-spec/FeaturePassport/blob/d41deca2cd548d21a8599fd6532dac493697b10e/docs/contracts/linked-delivery-signals-v1.md
