# Player.resume() · Adoption of 0052

The owner confirmed inclusion of [0052][node] in the SpecLink graph.
The playback criterion at `/acceptance/0` concerns the first frame shown
for the requested video. A correct argument to `play` can precede a wrong
start. A player that knows the position in the current session can recover
it even when the argument changes. The other four criteria govern the pilot.

## Source history

[PR #75](https://github.com/0al-spec/SpecLink/pull/75) preserved the
[proposal][proposal] and [draft][draft] at merge commit
`5353c838c10d0da97686b4df0875754c5ec2e892`. The [current proposal](../proposals/0012-player-resume.md)
links to the adopted node. The original draft remains unchanged. The
owner's decision and the proposal it addressed remain in local SpecDraft
history.

| Source | SHA-256 at the merge |
| --- | --- |
| [Proposal 0012][proposal] | `6acfc1d5d5861ec88331d5c110ea251caa8365856cadc31ce2788c6c17698603` |
| [0052 draft][draft] | `c392903558d408269866bc6bd5f5114904af391a56603b0842733d5d9c715664` |

## Transition records

[SG-SPEC-0051](https://github.com/0al-spec/SpecGraph/blob/a10a598a865a1e19c9487f464f0d846d8232d236/specs/nodes/SG-SPEC-0051.yaml#L112-L156)
requires an approved source review before applying the owner's earlier
confirmation. The table records each decision at its original time.

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0052` | `speclink-adopt-0052` |
| `transition_identifier` | `speclink-source-review-0052-v1` | `speclink-adopt-0052-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2026-12-30T12:50:57Z` | `2026-12-30T12:45:42Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | The draft fixes an independent expectation before resume. A known position, including zero, applies only to this video in this app session. Otherwise the saved API position applies. The first frame shown determines the outcome within an inclusive 500 ms tolerance. The draft distinguishes the play argument, later frames, lost observations, disabled access and foreign evidence across activations and rollback. | Give the first-frame criterion a canonical address while preserving the original two-build experiment and its scope. |
| `source_ref` | [Proposal 0012][proposal] | [0052 draft][draft] |
| `target_ref` | [0052 draft][draft] | [0052 canonical][node] |

## Structure and authority

0052 refines [0030 · FeaturePassport → criterion](../../specs/nodes/SPECLINK-SPEC-0030.yaml).
It applies one criterion mapping across builds, feature configurations and
a rollback. The five `relates_to` edges supply context. The draft declares
no work-order dependencies.

Before and after inclusion, [Supervisor](https://github.com/0al-spec/SpecGraph/tree/a10a598a865a1e19c9487f464f0d846d8232d236)
reported `refinement_fan_out_pressure` on 0005, 0029 and 0039. The graph
grew from 51 to 52 nodes. The new node is the first child of 0030.
Neither 0030 nor 0052 raised a signal. A targeted dry run selected 0052
at `outlined` with `gate_state: none`.

All five criteria and twelve BDD scenarios retain their draft text and
order. The [pilot report](player-resume-pilot.md) remains bound to the
draft digest. A shared pointer does not transfer that report to the new
revision. Adoption adds no acceptance evidence, changes no admission
policy and grants no release approval. Local findings stay
`provider_reported` with admission `not_evaluated`.

[proposal]: https://github.com/0al-spec/SpecLink/blob/5353c838c10d0da97686b4df0875754c5ec2e892/.specgraph-workspace/docs/proposals/0012-player-resume.md
[draft]: https://github.com/0al-spec/SpecLink/blob/5353c838c10d0da97686b4df0875754c5ec2e892/.specgraph-workspace/docs/drafts/0012/SPECLINK-SPEC-0052.yaml
[node]: https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml
