# SwiftProof · Adoption of M11–M16

The SpecLink owner accepted [roadmap 0017][proposal] and the six
specifications for inclusion in the graph at `2027-01-02T01:02:56Z`.
**Implementation is authorized for M11–M13 only.** M14–M16 remain
planned work. Each specification enters at `outlined` with `gate_state: none`.

The `speclink` SpecDraft sketch preserves the original priorities at
`f3a8c79c1e3e4a3f8b3e780d7e6fe6aa`. The owner confirmed the roadmap in
one reply to `roadmap-0017-offer` (revision `8476c4d249554899a5c2e97de49eb296`).
SpecDraft recorded `roadmap-0017-accepted` in revision
`fd028eafac2140a3bbd002d16abdffb0` at `2027-01-02T01:08:17.485847Z`.
The confirmation records below use the time of the reply.

## Source history

[PR #88](https://github.com/0al-spec/SpecLink/pull/88) preserved the
proposal and six drafts at `1b51ddcbe7452e006cd060ec2b0da3a3fc01e254`.
The [current roadmap](../proposals/0017-swiftproof-roadmap.md) links to
the canonical nodes. These SHA-256 digests identify the reviewed sources.
All six draft files remain unchanged.

| Source | SHA-256 at the merge |
| --- | --- |
| [Proposal 0017][proposal] | `c1bf304015b992cbff72c8853ad51e927dbeceb49d40b987ec4d6f74f140de0b` |
| [M11 · 0057][d0057] | `7bf27bcaf662fac91e39ac826135dba2a2cb172317a7737795c33fe951f2a588` |
| [M12 · 0058][d0058] | `844e334846de8ae9e90c76eced49afcb5805d512a7ddfc89609813b2b5783b79` |
| [M13 · 0059][d0059] | `380fac7410a55be992515166b25280233cb282a792149d4c3ac9475f23febd5a` |
| [M14 · 0060][d0060] | `0fff03502416aea71d29dbba8eff4b406266fa0ad9e6a00ae178d81a7bb3cec6` |
| [M15 · 0061][d0061] | `c7cd545c9cfe2d6b05f0aec8e4725f82dc0d2e4c9d0f923b5bb7df2161e39b7a` |
| [M16 · 0062][d0062] | `f48456e467e696ffc55334f347c6853dbf2646f2457d3788bdd2597a0eb3bdb4` |

## Transition records

Under [SG-SPEC-0051](https://github.com/0al-spec/SpecGraph/blob/838df80d7bb69d67b57023cdd406dfe55d2f2c89/specs/nodes/SG-SPEC-0051.yaml#L112-L159),
the independent reviewer traced the six drafts to the intent and
priorities recorded in 0017. Each source approval established the
draft's eligibility before the owner's earlier confirmation took
effect. Both columns preserve the original decision times.

### M11 · [0057][n0057]

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0057` | `speclink-adopt-0057` |
| `transition_identifier` | `speclink-source-review-0057-v1` | `speclink-adopt-0057-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2027-01-02T01:06:20Z` | `2027-01-02T01:02:56Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | Separates original observations, hypothetical readings and one fresh Swift witness. | Show which behavior a rule change permits and which test can distinguish it. |
| `source_ref` | [Proposal 0017][proposal] | [0057 draft][d0057] |
| `target_ref` | [0057 draft][d0057] | [0057 canonical][n0057] |

### M12 · [0058][n0058]

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0058` | `speclink-adopt-0058` |
| `transition_identifier` | `speclink-source-review-0058-v1` | `speclink-adopt-0058-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2027-01-02T01:06:20Z` | `2027-01-02T01:02:56Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | Preserves typed, scoped wiring and independent observation at the consumer. | Let a Swift developer inspect the actual handoff without repeating the binding. |
| `source_ref` | [Proposal 0017][proposal] | [0058 draft][d0058] |
| `target_ref` | [0058 draft][d0058] | [0058 canonical][n0058] |

### M13 · [0059][n0059]

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0059` | `speclink-adopt-0059` |
| `transition_identifier` | `speclink-source-review-0059-v1` | `speclink-adopt-0059-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2027-01-02T01:06:20Z` | `2027-01-02T01:02:56Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | Requires ordered BDD assertions, independent expectations and actual test runs. | Catch known defects with generated cases and expose omitted checks. |
| `source_ref` | [Proposal 0017][proposal] | [0059 draft][d0059] |
| `target_ref` | [0059 draft][d0059] | [0059 canonical][n0059] |

### M14 · [0060][n0060]

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0060` | `speclink-adopt-0060` |
| `transition_identifier` | `speclink-source-review-0060-v1` | `speclink-adopt-0060-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2027-01-02T01:06:20Z` | `2027-01-02T01:02:56Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | Separates rollout policy, exposure, effect, outcome and rollback. | Track which outcome a specific activation supports. |
| `source_ref` | [Proposal 0017][proposal] | [0060 draft][d0060] |
| `target_ref` | [0060 draft][d0060] | [0060 canonical][n0060] |

### M15 · [0061][n0061]

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0061` | `speclink-adopt-0061` |
| `transition_identifier` | `speclink-source-review-0061-v1` | `speclink-adopt-0061-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2027-01-02T01:06:20Z` | `2027-01-02T01:02:56Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | Preserves scope and access across human and agent views. | Follow one criterion across views without losing gaps or provenance. |
| `source_ref` | [Proposal 0017][proposal] | [0061 draft][d0061] |
| `target_ref` | [0061 draft][d0061] | [0061 canonical][n0061] |

### M16 · [0062][n0062]

| Field | Source review | Graph confirmation |
| --- | --- | --- |
| `transition_record_id` | `speclink-source-review-0062` | `speclink-adopt-0062` |
| `transition_identifier` | `speclink-source-review-0062-v1` | `speclink-adopt-0062-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Independent Codex reviewer (Astra) | SpecLink project owner |
| `decision_timestamp` | `2027-01-02T01:06:20Z` | `2027-01-02T01:02:56Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | Requires independent SDK use, replay and explicit trust decisions. | Give a second developer a reproducible path from installation to a diagnosed failure. |
| `source_ref` | [Proposal 0017][proposal] | [0062 draft][d0062] |
| `target_ref` | [0062 draft][d0062] | [0062 canonical][n0062] |

## Scope and authority

The graph grows from 52 to 58 nodes. The six additions preserve all 25
acceptance criteria and 31 BDD scenarios in order, including the original
step text. All 21 edges carry over. Six `refines` links identify parents
and fourteen `relates_to` links provide context. The only `depends_on`
link runs from [0059][n0059] to [0058][n0058] for typed Swift bindings.

[Supervisor](https://github.com/0al-spec/SpecGraph/tree/eab36877a4d131f89b170b9d3918cc6043f7da88)
checked separate snapshots of the 0016 subtree before and after adoption.
Both passed `product_workspace` validation with zero findings. In both
snapshots the selection preview chose 0004 and reported no missing
dependencies, missing inputs or pending gates. Both graph health overlays
showed `refinement_fan_out_pressure` on 0005, 0029 and 0039. The six
additions introduced no new signal.

The accepted roadmap prioritizes M11 → M12 → M13. Their implementation
and review require separate evidence. This decision leaves 0050–0052
unchanged and transfers no pilot results. It adds no acceptance evidence,
grants no release approval and leaves admission `not_evaluated`.

[proposal]: https://github.com/0al-spec/SpecLink/blob/1b51ddcbe7452e006cd060ec2b0da3a3fc01e254/.specgraph-workspace/docs/proposals/0017-swiftproof-roadmap.md
[d0057]: https://github.com/0al-spec/SpecLink/blob/1b51ddcbe7452e006cd060ec2b0da3a3fc01e254/.specgraph-workspace/docs/drafts/0017/SPECLINK-SPEC-0057.yaml
[n0057]: ../../specs/nodes/SPECLINK-SPEC-0057.yaml
[d0058]: https://github.com/0al-spec/SpecLink/blob/1b51ddcbe7452e006cd060ec2b0da3a3fc01e254/.specgraph-workspace/docs/drafts/0017/SPECLINK-SPEC-0058.yaml
[n0058]: ../../specs/nodes/SPECLINK-SPEC-0058.yaml
[d0059]: https://github.com/0al-spec/SpecLink/blob/1b51ddcbe7452e006cd060ec2b0da3a3fc01e254/.specgraph-workspace/docs/drafts/0017/SPECLINK-SPEC-0059.yaml
[n0059]: ../../specs/nodes/SPECLINK-SPEC-0059.yaml
[d0060]: https://github.com/0al-spec/SpecLink/blob/1b51ddcbe7452e006cd060ec2b0da3a3fc01e254/.specgraph-workspace/docs/drafts/0017/SPECLINK-SPEC-0060.yaml
[n0060]: ../../specs/nodes/SPECLINK-SPEC-0060.yaml
[d0061]: https://github.com/0al-spec/SpecLink/blob/1b51ddcbe7452e006cd060ec2b0da3a3fc01e254/.specgraph-workspace/docs/drafts/0017/SPECLINK-SPEC-0061.yaml
[n0061]: ../../specs/nodes/SPECLINK-SPEC-0061.yaml
[d0062]: https://github.com/0al-spec/SpecLink/blob/1b51ddcbe7452e006cd060ec2b0da3a3fc01e254/.specgraph-workspace/docs/drafts/0017/SPECLINK-SPEC-0062.yaml
[n0062]: ../../specs/nodes/SPECLINK-SPEC-0062.yaml
