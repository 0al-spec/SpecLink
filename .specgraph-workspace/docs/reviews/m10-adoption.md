# M10 · Executable Intent and graph adoption

The SpecLink owner accepted [Executable Intent — From Intent to Outcome][proposal]
as the project's architectural direction and confirmed graph adoption of
[0050](../../specs/nodes/SPECLINK-SPEC-0050.yaml) at `2026-12-28T20:39:33Z`.
The local SpecDraft sketch `speclink` recorded the exchange
(`m10-adopt-offer` → `m10-adopt`) in revision `f825ea4418fd4df08675288f73536938`
at `2026-12-28T20:43:47.314133Z`.

SpecLink will check each transformation against both the preceding
representation and the original obligation. Its first step is to generate
the dependencies and observations for one synchronous Swift operation.
The wider architecture guides integration. Other projects retain authority
over their contracts, rollout and evidence policies.

## Source history

[#51](https://github.com/0al-spec/SpecLink/pull/51) preserved the architecture
and its first specification. The [current proposal](../proposals/0010-executable-intent.md)
updates its opening status and links. The draft remains unchanged.
These SHA-256 digests identify the original source bytes at
`54a7fcfb9dc0f32d54c01bf7333fb4cec12f9402`.

| Source | SHA-256 |
| --- | --- |
| [Proposal 0010][proposal] | `14d365b34de14375be2dc6a454a16fd65726ab6ae348a849761cb2cd4a0be310` |
| [0050 draft][draft] | `26f219aa6fe6f9db84726fbbfaa2d40f6a71e11e36d37e44f0cb452646321e56` |

## Transition records

Under [SG-SPEC-0051](https://github.com/0al-spec/SpecGraph/blob/a10a598a865a1e19c9487f464f0d846d8232d236/specs/nodes/SG-SPEC-0051.yaml#L112-L156),
the independent source review established the draft's ingress. The owner's
earlier confirmation took effect only after that review. The table preserves
the original decision times.

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0050` | `speclink-adopt-0050` |
| `transition_identifier` | `speclink-source-review-0050-v1` | `speclink-adopt-0050-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2026-12-28T20:41:12Z` | `2026-12-28T20:39:33Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | The draft preserves the proposal’s first synchronous slice. It assigns the read port to the binding object, checks the decision rule independently of handoff and return, distinguishes witnessed refusal from missing evidence, and requires a repeatable comparison of author and agent work. | Make the first operation under the accepted architecture traceable in the graph so further automation can be checked against the same failure controls. |
| `source_ref` | [Proposal 0010][proposal] | [0050 draft][draft] |
| `target_ref` | [0050 draft][draft] | [0050 canonical](../../specs/nodes/SPECLINK-SPEC-0050.yaml) |

## Scope and authority

M10 refines [0013](../../specs/nodes/SPECLINK-SPEC-0013.yaml) because the
new obligation concerns generated bindings in the client's own Swift target.
It narrows the read port to the binding object and connects the typed stages
to the observed call. The other six links provide context. The draft
declares no work-order dependencies.

The graph grows from 49 to 50 nodes. The [Supervisor](https://github.com/0al-spec/SpecGraph/tree/a10a598a865a1e19c9487f464f0d846d8232d236)
overlays before and after adoption retain the same two
`refinement_fan_out_pressure` signals. [0005](../../specs/nodes/SPECLINK-SPEC-0005.yaml)
still has four direct children and [0029](../../specs/nodes/SPECLINK-SPEC-0029.yaml)
has seven. The direct child count for 0013 rises from zero to one.
Targeted observations show no signal on 0013 or 0050. Structural thresholds
remain unchanged.

0050 retains all five ordered criteria and fifteen BDD scenarios verbatim.
It enters at `outlined` with `gate_state: none`. The historical preview stays
unchanged. The [implementation merge](https://github.com/0al-spec/SpecLink/pull/52)
does not advance this node's lifecycle. Adoption adds no acceptance evidence.
Findings remain `provider_reported` with admission `not_evaluated`.

[proposal]: https://github.com/0al-spec/SpecLink/blob/54a7fcfb9dc0f32d54c01bf7333fb4cec12f9402/.specgraph-workspace/docs/proposals/0010-executable-intent.md
[draft]: https://github.com/0al-spec/SpecLink/blob/54a7fcfb9dc0f32d54c01bf7333fb4cec12f9402/.specgraph-workspace/docs/drafts/0010/SPECLINK-SPEC-0050.yaml
