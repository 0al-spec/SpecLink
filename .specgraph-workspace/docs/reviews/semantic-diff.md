# Player.resume() · What could make a regression look fixed?

Design review for [0016](../proposals/0016-semantic-diff.md) and
[pre-canonical 0056](../drafts/0016/SPECLINK-SPEC-0056.yaml).
The numbers below concern the [SpecLink snapshot][sl] and
[HyperReview snapshot][hr]. No application policy or release changed.

## A question that requires real IDs

**Which check catches a correct argument followed by a wrong start?**

1. Resolve the [adopted node][node] at its declaration revision. The
   product promise is `SPECLINK-SPEC-0052#/acceptance/0`.
2. Follow the [reviewed map][map] by passport criterion
   `player.resume.preserves-position`. The attempt named `regression`
   contributes to `SPECLINK-RESUME-0052-REGRESSION` at `/acceptance/1`
   and `SPECLINK-RESUME-0052-ROLLBACK` at `/acceptance/4`.
3. Read the ordered observations within the selected operation. If the
   target and actual input are 42 s but the first frame is 0 s,
   `REGRESSION` exposes the problem. `ROLLBACK` also uses that attempt
   as context. Neither link says that the entire scenario passed.

Filtering the map to `acceptance == "/acceptance/0"` returned four of
twelve declarations and eleven distinct case codes. It missed both
references above and the `LOSS` check. Resolving the passport criterion
first returned twelve declarations across five addresses, with 22 case
links to 19 distinct codes. These are **declarations**. Only an observed
attempt can establish that a case ran. For example, the token criterion
occurs in `INVENTORY` without a directly mapped case.

## What a single trace can establish

Read the original verdict and first presentation from the [pilot][pilot].
For the alternative, check whether a presentation of the requested video
within the same operation falls within 500 ms of its own preselected
target. For 42 s this range runs from 41,500 through 42,500 ms inclusive.
Keep the frame order, even when the media clock moves backwards.
An unknown first reading cannot be reconstructed from
a later callback. A callback from a different operation is invalid input.

I ran the [live experiment][live] on macOS from a clean checkout of
`84733dc6`. The experiment pins its runtime dependency at `d2f1b78d`.
The generated call launched 20 local players across A, disabled B, enabled
B and a new activation of A. There were 19 calls to `play`. The launch
guard rejected a stale capture. Offline replay matched the original
answer and the existing controls rejected all 37 modified inputs.
The [Metal probe][probe] observes a presented drawable. It cannot attest
to human perception or production exposure.

| Recorded First | Hypothetical Any | Attempts | Reason |
| --- | --- | ---: | --- |
| Met | Met | 12 | The first frame already qualifies. |
| Violated | Met | 1 | `regression` shows 0 s and later 42 s. |
| Unknown | Met | 1 | `no-witness` has no first reading and later shows 42 s. |
| Violated | Unknown | 5 | The first frame fails and the journal cannot certify the absence of later matches. |
| Unavailable | Unavailable | 1 | `flag-off` records a disabled feature without a play command. |

**Two additional successes would appear without changing playback.** In
both cases the target and argument were 42 s. The five unresolved windows
are `cold`, `wrong-source`, `wrong-video`, `plus-outside` and `minus-outside`.
For `wrong-video` even a reading of 42 s fails the media check.

To repeat the exercise, run the documented live check with empty work
and scratch directories. Use its validated archive for [replay][pilot]
and the [history export][history]. Check the pins before reading the
journal. Join a replay attempt to its recording by session, attempt and
operation within that run. Require the expected slot and operation for
each reading and increasing presentation timestamps. Recompute First
and check agreement with every recorded answer. Apply Any to those same
ordered readings. Return unknown if no matching frame is visible and
coverage is unproven. Use all attempts, including the control `other-api`
that has no scenario link.

The [scenario catalog][history] had 12 declarations with 50 steps.
The export had 22 direct links to 19 distinct attempts. The three
scenarios `FOREIGN`, `INVENTORY` and `REPLAY` have no direct attempt links.
The export alone omits the later frame. Keep raw recordings private and
respect the pilot's retention limit. The table reports aggregates only.
The local result remains `provider_reported`. Both `bdd_verdict` and
`admission` stay `not_evaluated`.

The first-frame rule and the proposed alternative are different even
when every build and test ID is unchanged. The second reading is a manual
counterfactual. It has no authority to replace the original finding.
A complete negative for the alternative needs a reviewed observation
boundary. A return from `play` cannot certify complete sensor coverage.

## Can one word always explain the change?

As a separate design control, enumerate complete windows of one or two
presentations. Each slot contains either the requested video or a
different video and one of 0, 41,499, 41,500, 42,000, 42,500 or 42,501 ms.
Hold the target at 42,000 ms. There are 12 single frames and 144 ordered
pairs, including repeated frames. These 156 synthetic windows are separate
from the live attempts. There is neither observation loss nor disablement
in this control.

Compare First with each candidate. Count each window once.

| Candidate | Both accept | Only First accepts | Only candidate accepts | Both reject |
| --- | ---: | ---: | ---: | ---: |
| Any, same 500 ms tolerance | 39 | 0 | 27 | 90 |
| Any, exact target required | 15 | 24 | 9 | 108 |

For the first row, three possible first frames qualify. The other nine
can each be followed by any of the three qualifying frames. This gives
27 examples that distinguish the rules. The implication in [0016](../proposals/0016-semantic-diff.md)
explains why the reverse count is zero even outside this finite sample.

The second row changes two conditions. A single frame at 41,500 ms
satisfies First and fails exact matching. An initial frame at zero followed
by one at 42,000 ms does the opposite. The edit admits some previously
rejected starts and rejects some previously allowed starts. A net pass
count would conceal one direction. A finite table and two concrete
witnesses suffice here.

## What works with the existing graph

At the pinned SpecLink snapshot the graph contained 52 nodes and 160 declared
edges. A read-only [recursive SQLite query][sql] checked these questions
over a local projection of the YAML nodes. The keys were node IDs and
the traversal used set union to avoid repeated paths.

| Question | Direction and edge kind | Result |
| --- | --- | --- |
| Which broader requirements give 0052 context? | Child to parent, only `refines` | 0030 → 0029 → 0016 |
| Which other nodes does 0052 cite as related? | One outgoing `relates_to` step | 0031, 0033, 0042, 0050 and 0051 |
| Which nodes transitively depend on 0052? | Reverse `depends_on` from 0052 | None declared |
| Does the same query find a real dependency chain? | Reverse `depends_on` from 0048 | 0044 → 0045 → 0046 → 0047 |
| What happens if every outgoing edge is traversed? | All three kinds, excluding the starting node | 39 reachable nodes. Reachability alone says nothing about invalidated results. |

To repeat the count, expand each ID in `refines`, `depends_on` and
`relates_to` from the [52 node files][nodes] to a labelled edge from the
declaring node to the target. Expect 51, 20 and 89 edges respectively
and no missing endpoints. For the map counts expand each row's
`criteria` and `cases`, keeping rows with empty case lists. Group by
scenario ID and count distinct case codes separately. No traversal infers
that every related node needs retesting.

The Supervisor's read-only health observation for 0052 returned a
one-node refinement subtree. The separate [retained evidence lookup][lookup]
expects the selected project at the Git root. At this snapshot it rejected
the nested project directory. At the repository root it could not load
the pinned root-level project file. This is a lookup limitation. The
local player captures are a different artifact family from workflow 0234
terminals. No conclusion about absence of evidence follows.

## When to try rules

The useful lesson from the [symbolic question answering study][study] is
to expose actual instances and relations to the query writer. Start with
a read-only inventory of valid scoped IDs, available fact types and the
source of each fact. Ask the model for a constrained question. Reject
unknown IDs or an ambiguous scope before running it. A deterministic
evaluator should return the observations used and the first missing
input. Even a checkable derivation can rest on a mistaken translation or
an incomplete source.

**Which attempts passed the right time to `play` and still failed?**
Filter the attempts for `player.resume.preserves-position` where the
received position equals the expected time and First is violated.
Four attempts qualify. One started at zero, one showed another video and
two missed the tolerance by 100 ms. Return the missing first observation
separately. No rule engine was needed to answer this question.

| Work | First choice | What could justify another mechanism? |
| --- | --- | --- |
| Resolve a criterion, join its scenario map, compare pointers, pins, time bounds or first-frame order | Existing readers, typed predicates and ordinary joins | These questions already have direct, bounded checks. |
| Which nodes reference an input, even indirectly? | Edge-specific graph traversal or recursive SQL | A single transitive relation is small enough to inspect directly. |
| Which obligations lose their **last** valid justification across builds, tests, traces and rollbacks? | Compare a scoped inventory against explicit support paths | Try [Datalog with derivations][provenance] when several recursive rules share facts and callers need the reason for each affected obligation. |
| Which combination of session state, delivery order and allowed transitions separates two rules? | Start with the single trace above and a finite table | Try [constraint logic programming][clp] when the task becomes a bounded search for unknown inputs subject to interacting constraints. Replay each proposed witness. |
| Did the owner intend to permit the restart? | Attributed owner review | Derivations can expose the decision. Only the owner can make it. |

### A test for adopting a rules engine

Start with the same pinned facts for both implementations. Keep any
derived relations disposable. Never create a second editable product graph.

- **Two independent supports.** Removing one observation makes its own
  derivation stale. The other remains valid if it still satisfies the
  criterion in the same scope. Two references to one attempt are a
  single observation. A requirement for two complementary observations
  must retain both.
- **No unjustified absence.** If the inventory is incomplete, the answer
  to “did it lose its last support?” stays unknown. Only an explicit
  completeness guarantee licenses a negative conclusion about the inventory.
  Even confirmed loss of support does not establish a product failure.
- **No scope leakage.** Re-activating A requires fresh evidence. Earlier A
  results remain historical. A pass and a failure from different runs do
  not contradict one another. Opposed findings about the same proposition
  in exactly the same scope need both explanations and a review.
- **No circular proof.** A cycle of derived facts with no observed premise
  cannot establish support. Recompute with a changed pin and ensure the
  old derivation no longer counts.

Run these questions with direct readers and explicit graph traversal
first. For a candidate engine compare answers, distinct supporting
observations, replayable derivations, abstentions on missing inputs and
the number of places changed when adding a rule. Require zero unsupported
positive claims on the negative controls. Adopt an engine only if it
preserves those answers and removes demonstrated duplication or enables
a needed search. No Prolog or Datalog benchmark was run here.

[sl]: https://github.com/0al-spec/SpecLink/tree/84733dc68af0ed5b66c8311703adf30ce897f47d
[hr]: https://github.com/SoundBlaster/HyperReview/tree/0e94c768c1dceac11dffc2132ec2e897d0059fcf
[node]: https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml#L22-L38
[map]: ../../../Examples/PlayerResume/scenarios.json
[pilot]: ../../../Experiments/PlayerResume/pilot.py
[live]: ../../../Experiments/OutcomeGeneration/README.md
[probe]: ../../../Experiments/PlayerResume/Sources/PlayerResume/Presentation.swift
[history]: ../../../Experiments/OutcomeHistory/README.md
[nodes]: https://github.com/0al-spec/SpecLink/tree/84733dc68af0ed5b66c8311703adf30ce897f47d/.specgraph-workspace/specs/nodes
[lookup]: https://github.com/0al-spec/SpecGraph/blob/cfb3f5ea02a227ac3b7b7b04a30d7b3734da5639/tools/criterion_evidence_lookup.py#L46-L61
[sql]: https://www.sqlite.org/lang_with.html#recursive_common_table_expressions
[study]: https://www.alphaxiv.org/abs/2612.towards-fully-symbolic-knowledge-representation-and-reasoning-with-llms
[provenance]: https://souffle-lang.github.io/provenance
[clp]: https://www.swi-prolog.org/pldoc/man?section=clpfd
