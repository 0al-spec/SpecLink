# M5 graph adoption and M6 scope

The owner confirmed adoption of [M5](../../specs/nodes/SPECLINK-SPEC-0044.yaml)
and requested work on [M6](../drafts/0008/SPECLINK-SPEC-0045.yaml). The local
SpecDraft sketch `speclink` at `0f0c3d13c5104b2fb564faa62ce14770` records
the proposed action and reply (`m5-adopt-proposal` → `m5-adopt`). The owner
timestamp below is the capture time of that reply.

## Source history

[Commit 7e601c0](https://github.com/0al-spec/SpecLink/commit/7e601c00aafb1e72485a86b548809122d6c9899e)
introduced the draft at `2026-12-26T15:56:36Z`. [PR #37](https://github.com/0al-spec/SpecLink/pull/37)
documents independent review of the cascade, duplicate IDs and shared declaration
controls. The draft stayed byte-identical through merge. The PR gives no
separate timestamp or formal decision for that source review. The first column
below reconstructs its scope from the PR. The current check compared the
pinned draft to the canonical node after the owner's instruction.

## Transition records

The first two transitions refer to the [proposal](https://github.com/0al-spec/SpecLink/blob/6e4f01aa9c877b0926edd7e8fb99d973b5528075/.specgraph-workspace/docs/proposals/0008-architecture-and-measurements.md)
and [source draft](https://github.com/0al-spec/SpecLink/blob/6e4f01aa9c877b0926edd7e8fb99d973b5528075/.specgraph-workspace/docs/drafts/0008/SPECLINK-SPEC-0044.yaml)
at the merge of [#37](https://github.com/0al-spec/SpecLink/pull/37). The
source draft SHA-256 is `7620dd9799f52ec8ea302f450cbb4752dc27f0b7d6e6a3d0463df521605a8a6f`.
The third transition concerns the single-run section of [proposal 0008](../proposals/0008-architecture-and-measurements.md) in this change.

| Field | M5 source review | M5 graph confirmation | M6 source review |
| --- | --- | --- | --- |
| `record_id` | `speclink-review-0044` | `speclink-adopt-0044` | `speclink-review-0045` |
| `transition_identifier` | `speclink-review-0044-v1` | `speclink-adopt-0044-v1` | `speclink-review-0045-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` | `proposal -> spec_draft` |
| `gate_type` | `review` | `confirmation` | `review` |
| `reviewer_or_decider` | Independent reviewer documented in #37 | SpecLink project owner | Codex, source reviewer |
| `decision_timestamp` | Unrecorded in #37 | `2026-12-26T18:27:35.550Z` | Pending review |
| `outcome` | Controls incorporated in #37 | `confirmed` | Draft prepared for review |
| `rationale` | The pinned address distinguishes elements even at a shared declaration and rejects stale inputs. | Adopt the static binding under Product integration and begin single-run measurement. | The draft separates reconstruction from direct observation and preserves losses even when counts agree. |
| `source_ref` | 0008 at `6e4f01a` | 0044 draft at `6e4f01a` | 0008, M6 in this change |
| `target_ref` | 0044 draft at `6e4f01a` | [0044 canonical](../../specs/nodes/SPECLINK-SPEC-0044.yaml) | [0045 draft](../drafts/0008/SPECLINK-SPEC-0045.yaml) |

## Scope and limits

The [original draft](../drafts/0008/SPECLINK-SPEC-0044.yaml) stays intact.
The node preserves its parent 0029, all context links, seven ordered criteria
and nine native scenarios. It enters `outlined` with `gate_state: none`.
The targeted Supervisor dry run limits refinement to that YAML file. Seven
criteria exceed the effective `atomicity_max_acceptance` of five. The dry run made no
split decision. This adoption leaves the threshold unchanged.

M6 proposes a sibling under 0029 with 0044 as a prerequisite. Its five criteria
and seven scenarios remain outside both the canonical graph and the historical
draft preview. Source review covers the mapping from proposal to draft only.
Neither transition to a draft establishes an implementation result. No node
advances to `reviewed` here. Evidence admission remains `not_evaluated`.
