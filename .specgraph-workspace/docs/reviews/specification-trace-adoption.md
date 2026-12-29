# SpecificationTrace · Adoption of 0051

The owner accepted [proposal 0011][proposal] and the [0051 draft][draft]
for inclusion in the SpecLink graph. The [canonical node][node] concerns
the observable path from a producer to a consumer. It keeps the original
five acceptance criteria and fifteen native scenarios in their original
order, including the change of origin between equal decisions.

The local SpecDraft sketch `speclink` records the proposal to adopt and
the owner's confirmation (`swiftproof-trace-adopt-offer` →
`swiftproof-trace-adopt`) at revision `9d83c61de3f84eaa8c46f035f12092ed`.
The separate choice of [public repository](https://github.com/SoundBlaster/SpecificationTrace)
is recorded by `swiftproof-trace-repo` at `562c9d0dab9340e2b4a5076d43369d2f`.

## Source history

[PR #63](https://github.com/0al-spec/SpecLink/pull/63) preserved the two
inputs at merge commit `083653e69226b79791388dc7efe4e48f8fc3afa5`. The
[current proposal](../proposals/0011-specification-trace.md) points to
the adopted node. The original draft stays unchanged.

| Source | SHA-256 at adoption |
| --- | --- |
| [0011][proposal] | `198429693c8b4b4b6915d04128f8a974d9298826f944897d630f5385f6381bd4` |
| [0051][draft] | `af98ae4e3a36f3e9aa4b23bb4cb62950f2142e50ef9351ad062b924aa5acdfac` |

## Transition records

Following [SG-SPEC-0051](https://github.com/0al-spec/SpecGraph/blob/a10a598a865a1e19c9487f464f0d846d8232d236/specs/nodes/SG-SPEC-0051.yaml#L112-L156),
the independent review established the draft's ingress before applying the
owner's earlier confirmation. The times below preserve decision order.

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0051` | `speclink-adopt-0051` |
| `transition_identifier` | `speclink-source-review-0051-v1` | `speclink-adopt-0051-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2026-12-29T14:59:19Z` | `2026-12-29T14:55:27Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | The draft preserves the independent client trial. It follows the rule actually used, the carried selection and each declared consumer. It covers swapped origins, masked input changes and diagnostic loss independent of the journal. | Adopt the shared tracing architecture and its first consumer check so the extraction can be tested with both libraries and the gate client. |
| `source_ref` | [0011][proposal] | [0051 draft][draft] |
| `target_ref` | [0051 draft][draft] | [0051 canonical][node] |

## Topology and verification boundary

0051 refines [0039 · Inspect an operation](../../specs/nodes/SPECLINK-SPEC-0039.yaml).
The six `relates_to` edges provide context. There is no work-order dependency
on OpenTelemetry, a macro experiment or queue delivery.

The [Supervisor](https://github.com/0al-spec/SpecGraph/tree/a10a598a865a1e19c9487f464f0d846d8232d236)
comparison moves from 50 to 51 nodes. 0051 has no local signal. Its parent
0039 gains a fourth child, triggering `refinement_fan_out_pressure`
(`broad_hub_missing_cluster`). The two existing signals on 0005 and 0029
remain. Review whether local tracing and trace export warrant an intermediate
group before adding another diagnostics child. This adoption keeps the
approved parent and the original thresholds.

The node enters at `outlined` with `gate_state: none`. A targeted dry run
selects 0051. The transition records authorize inclusion in the graph.
Library changes, review of a working implementation and release decisions
are separate. No acceptance evidence is added. Local findings remain
`provider_reported` with admission `not_evaluated`.

[proposal]: https://github.com/0al-spec/SpecLink/blob/083653e69226b79791388dc7efe4e48f8fc3afa5/.specgraph-workspace/docs/proposals/0011-specification-trace.md
[draft]: https://github.com/0al-spec/SpecLink/blob/083653e69226b79791388dc7efe4e48f8fc3afa5/.specgraph-workspace/docs/drafts/0011/SPECLINK-SPEC-0051.yaml
[node]: ../../specs/nodes/SPECLINK-SPEC-0051.yaml
