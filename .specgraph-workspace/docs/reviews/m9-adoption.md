# M9 graph adoption

The SpecLink owner confirmed adoption of [0049](../../specs/nodes/SPECLINK-SPEC-0049.yaml)
and authorized implementation at `2026-12-27T13:33:56.194Z`.
The local SpecDraft sketch `speclink` at `2c7f5d2db55448748b864fc68385d3a2`
recorded the exchange (`m9-adopt-offer` → `m9-adopt`) at
`2026-12-27T13:37:48.088588Z`.

## Source history

[Proposal 0009](../proposals/0009-async-decision-delivery.md) traces the
question of receiver identity to two local trials. [#46](https://github.com/0al-spec/SpecLink/pull/46)
preserved the proposal and draft before graph adoption. The SHA-256 digests
identify the original bytes at `bad52caccb56a37a45c103d76c218b9fe72753d4`.

| Source | SHA-256 |
| --- | --- |
| [Proposal 0009][proposal] | `fa8ca5db30ff2aec6278211c4ac4c190aed7e4c0b40af4d4fccdc777ec7212d7` |
| [0049 draft][draft] | `e121d9c27da436084fa9b20dd9919a8d9b7660853c80e7574c4835dadf2592d8` |

## Transition records

Under [SG-SPEC-0051](https://github.com/0al-spec/SpecGraph/blob/13db85f5b6af7a7e9d4f07622473b97f4258a2c0/specs/nodes/SG-SPEC-0051.yaml#L112-L156),
the earlier YAML was preparatory. The independent source review established
the draft’s ingress. Only then did the owner’s earlier confirmation take
effect. Each timestamp below records the original decision.

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0049` | `speclink-adopt-0049` |
| `transition_identifier` | `speclink-source-review-0049-v1` | `speclink-adopt-0049-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2026-12-27T13:35:29Z` | `2026-12-27T13:33:56.194Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | The draft preserves proposal 0009’s caller-pinned receiver obligation, follows each actual dispatch to a witnessed effect or refusal, and separates observed mismatches from missing links without inferring delivery from a receipt or final phase. | Establish the receiver obligation in the graph so implementation can check each queued decision through the intended receiver. |
| `source_ref` | [Proposal 0009][proposal] | [0049 draft][draft] |
| `target_ref` | [0049 draft][draft] | [0049 canonical](../../specs/nodes/SPECLINK-SPEC-0049.yaml) |

## Scope and authority

The graph grows from 48 to 49 nodes. M9 refines 0005 directly and has no
work-order dependencies. [Proposal 0009](../proposals/0009-async-decision-delivery.md#structure-at-adoption)
records the open `refinement_fan_out_pressure` warning and the alternative
under 0042. The original draft and historical preview remain intact.

0049 retains all five ordered criteria and eleven BDD scenarios verbatim.
It enters at `outlined` with `gate_state: none`. Adoption supplies no
acceptance evidence and grants no subsequent lifecycle transition.
Findings remain `provider_reported` with admission `not_evaluated`.

[proposal]: https://github.com/0al-spec/SpecLink/blob/bad52caccb56a37a45c103d76c218b9fe72753d4/.specgraph-workspace/docs/proposals/0009-async-decision-delivery.md
[draft]: https://github.com/0al-spec/SpecLink/blob/bad52caccb56a37a45c103d76c218b9fe72753d4/.specgraph-workspace/docs/drafts/0009/SPECLINK-SPEC-0049.yaml
