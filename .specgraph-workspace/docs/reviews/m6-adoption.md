# M6 graph adoption and M7 scope

The owner accepted [M6](../../specs/nodes/SPECLINK-SPEC-0045.yaml) and
requested work on [M7](../drafts/0008/SPECLINK-SPEC-0046.yaml). The local
SpecDraft sketch `speclink` at `73fb6fdbe066479abdb956bddb853bd4`
records the exchange (`m6-adopt-proposal` → `m6-adopt`). The confirmation
timestamp records capture of the owner's reply.

## Source history

The [M5 record](m5-adoption.md) identifies the M6 source review as pending.
The [original draft](../drafts/0008/SPECLINK-SPEC-0045.yaml) matches the
[pinned source](https://github.com/0al-spec/SpecLink/blob/c2de6ee9f636d62a9caf8195929bfe1a1c014480/.specgraph-workspace/docs/drafts/0008/SPECLINK-SPEC-0045.yaml)
from [PR #38](https://github.com/0al-spec/SpecLink/pull/38), SHA-256
`66985b44b5d61603972f96513e62adc80641b63d8fe00b133175000c66d45e18`.
The parity check compared the source to the adopted node after confirmation.
It preserves the parent 0029, prerequisite 0044, context link 0032, inputs,
objective, scope, five ordered criteria and seven scenarios.

## Transition records

| Field | M6 graph confirmation | M7 source review |
| --- | --- | --- |
| `record_id` | `speclink-adopt-0045` | `speclink-review-0046` |
| `transition_identifier` | `speclink-adopt-0045-v1` | `speclink-review-0046-v1` |
| `promotion_edge` | `spec_draft -> canonical_artifact` | `proposal -> spec_draft` |
| `gate_type` | `confirmation` | `review` |
| `reviewer_or_decider` | SpecLink project owner | Codex, source reviewer |
| `decision_timestamp` | `2026-12-26T19:54:59.597470Z` | `2026-12-26T19:58:33Z` |
| `outcome` | `confirmed` | Draft prepared for owner review |
| `rationale` | Adopt single-run measurement and start the controlled comparison. | Fix the executable and fitted plane to isolate the final residual limits. Require repeatability and monotonicity at the gate while permitting downstream losses. |
| `source_ref` | 0045 draft at `c2de6ee` | [0008, M7](../proposals/0008-architecture-and-measurements.md) in this change |
| `target_ref` | [0045 canonical](../../specs/nodes/SPECLINK-SPEC-0045.yaml) | [0046 draft](../drafts/0008/SPECLINK-SPEC-0046.yaml) |

## Authority

M6 enters the graph at `outlined` with `gate_state: none`. The targeted
Supervisor dry run selects only its YAML. M7 proposes another child of 0029
depending on 0045. Its five criteria and nine scenarios remain outside the
canonical graph and historical draft preview. The source review covers the
comparison design. Neither transition establishes a lifecycle review,
execution result or policy verdict. Admission remains `not_evaluated`.
