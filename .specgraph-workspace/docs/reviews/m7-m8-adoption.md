# M7 and M8 graph adoption

The owner confirmed both specifications in one reply at `2026-12-26T21:54:34Z`.
The local SpecDraft sketch `speclink` at `5cba3e9fb2d64b1db3d6da50645504e0`
recorded the exchange (`m7-m8-adopt-proposal` → `m7-m8-adopt`) at
`2026-12-26T21:56:34.204067Z`. Both confirmations use the reply time.

## Source history

The original drafts remain intact. The SHA-256 digests below identify their
bytes at `64cb12c2f3d80ed110367c7d05eb623f679e88cf`.

| Source | SHA-256 |
| --- | --- |
| [M7 draft](https://github.com/0al-spec/SpecLink/blob/64cb12c2f3d80ed110367c7d05eb623f679e88cf/.specgraph-workspace/docs/drafts/0008/SPECLINK-SPEC-0046.yaml) · [#39](https://github.com/0al-spec/SpecLink/pull/39) | `db50a200cdb3278e07b8125ce5a88ba505ffff0952194ebbac2983417975ebdd` |
| [M8 draft](https://github.com/0al-spec/SpecLink/blob/64cb12c2f3d80ed110367c7d05eb623f679e88cf/.specgraph-workspace/docs/drafts/0008/SPECLINK-SPEC-0047.yaml) · [#40](https://github.com/0al-spec/SpecLink/pull/40) | `a2bc4a7ca7014dc8c34b142c61b2c1cd6d446bde7d6d25349ef05fb6092e22b9` |

## Transition records

Under [SG-SPEC-0051](https://github.com/0al-spec/SpecGraph/blob/13db85f5b6af7a7e9d4f07622473b97f4258a2c0/specs/nodes/SG-SPEC-0051.yaml#L112-L156),
the independent reviewer traced both drafts to the M5–M8 sequence in
proposal 0008. The [M6 record](m6-adoption.md) documents M7 preparation.
The decisions below approve the existing drafts for this adoption at the
time of source review. The earlier local YAML files were preparatory.
The owner's prior confirmation took effect after both source approvals.

| Field | M7 source review | M8 source review |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0046` | `speclink-source-review-0047` |
| `transition_identifier` | `speclink-source-review-0046-v1` | `speclink-source-review-0047-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `proposal -> spec_draft` |
| `gate_type` | `review` | `review` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | Independent Codex reviewer (Astra) |
| `decision_timestamp` | `2026-12-26T21:58:45Z` | `2026-12-26T21:58:45Z` |
| `outcome` | `approved` | `approved` |
| `rationale` | The draft uses M6 observations and a repeated baseline to isolate one PlaneGate change and track its effects through ColorPlateaus. | The draft combines the M7 comparison with the 0030 mapping and requires a separate owner policy and holdout before evaluating one criterion. |
| `source_ref` | [Proposal 0008](https://github.com/0al-spec/SpecLink/blob/64cb12c2f3d80ed110367c7d05eb623f679e88cf/.specgraph-workspace/docs/proposals/0008-architecture-and-measurements.md) | [Proposal 0008](https://github.com/0al-spec/SpecLink/blob/64cb12c2f3d80ed110367c7d05eb623f679e88cf/.specgraph-workspace/docs/proposals/0008-architecture-and-measurements.md) |
| `target_ref` | [0046 draft](https://github.com/0al-spec/SpecLink/blob/64cb12c2f3d80ed110367c7d05eb623f679e88cf/.specgraph-workspace/docs/drafts/0008/SPECLINK-SPEC-0046.yaml) | [0047 draft](https://github.com/0al-spec/SpecLink/blob/64cb12c2f3d80ed110367c7d05eb623f679e88cf/.specgraph-workspace/docs/drafts/0008/SPECLINK-SPEC-0047.yaml) |

| Field | M7 graph confirmation | M8 graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-adopt-0046` | `speclink-adopt-0047` |
| `transition_identifier` | `speclink-adopt-0046-v1` | `speclink-adopt-0047-v1` |
| `promotion_edge` | `spec_draft -> canonical_artifact` | `spec_draft -> canonical_artifact` |
| `gate_type` | `confirmation` | `confirmation` |
| `reviewer_or_decider` | SpecLink project owner | SpecLink project owner |
| `decision_timestamp` | `2026-12-26T21:54:34Z` | `2026-12-26T21:54:34Z` |
| `outcome` | `confirmed` | `confirmed` |
| `rationale` | Compare a single threshold change against a repeated baseline at two outputs. | Evaluate one mapped criterion on a held-out comparison under a separate owner policy. |
| `source_ref` | [0046 draft](https://github.com/0al-spec/SpecLink/blob/64cb12c2f3d80ed110367c7d05eb623f679e88cf/.specgraph-workspace/docs/drafts/0008/SPECLINK-SPEC-0046.yaml) | [0047 draft](https://github.com/0al-spec/SpecLink/blob/64cb12c2f3d80ed110367c7d05eb623f679e88cf/.specgraph-workspace/docs/drafts/0008/SPECLINK-SPEC-0047.yaml) |
| `target_ref` | [0046 canonical](../../specs/nodes/SPECLINK-SPEC-0046.yaml) | [0047 canonical](../../specs/nodes/SPECLINK-SPEC-0047.yaml) |

## Scope and authority

Both nodes refine 0029 and enter the graph at `outlined` with `gate_state: none`.
M7 depends on 0045. M8 depends on 0046 and 0030. The only input change
redirects M8 from the 0046 draft to the canonical node. Each retains five
ordered criteria and nine scenarios. [Proposal 0008](../proposals/0008-architecture-and-measurements.md#structure-at-adoption)
records the structural warning and the alternative considered.

The graph grows from 45 to 47 nodes. The historical draft preview stays
unchanged. The owner adopted the specifications only. Neither node advances
to `reviewed`. MarkerMap thresholds and product acceptance remain open.
Evidence admission remains `not_evaluated`.
