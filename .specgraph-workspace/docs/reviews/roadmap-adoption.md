# SpecLink roadmap adoption

The project owner confirmed the roadmap structure and directed work to begin on
[M1](../../specs/nodes/SPECLINK-SPEC-0025.yaml) at `2026-12-26T04:01:04Z`.
The decision covers the product graph rooted at [0016](../../specs/nodes/SPECLINK-SPEC-0016.yaml).
It grants no implementation acceptance, evidence admission or release authority.

## Reviewed inputs

All source paths below resolve under `.specgraph-workspace/` at SpecLink
[`76acd98af26a7614c3b3b0a46a92c09e1342da51`](https://github.com/0al-spec/SpecLink/tree/76acd98af26a7614c3b3b0a46a92c09e1342da51/.specgraph-workspace).
Use that revision even when the working roadmap points to canonical nodes.
The [root intent](../../.specgraph/root_intent.md) supplies the shared lineage.
It connects Swift bindings, tests and runtime observations to a precise contract
and keeps missing or conflicting evidence visible.

The current review checked all 43 files against the pinned `docs/drafts` Git tree
`c30434a09b5dfef2fa0218911165fe5a57820d2b`. Each file matched its ID and
source bytes, passed the candidate check and declared `idea` and `pre_canonical`.
All declared inputs resolved at the pin. The drafts contain 130 ordered criteria
and 76 unique native BDD scenarios. The review checked scenario structure only.

## Transition records

Under [SG-SPEC-0051](https://github.com/0al-spec/SpecGraph/blob/a7531de82c0fd30160fd0c08c6c3cb76497c21b1/specs/nodes/SG-SPEC-0051.yaml),
each four-digit suffix `N` in the register below has two records. Read each
column with its register row, substituting the exact suffix including leading
zeros. Ranges are inclusive. This review approves the existing drafts for this
adoption. It makes no claim about approval when they were written.
The owner's earlier instruction took effect after the ingress review.
The initial materialization of all 43 nodes took place at `2026-12-26T04:06:27Z`.

| Field | Ingress | Canonical adoption |
| --- | --- | --- |
| `transition_record_id` | `speclink-review-N` | `speclink-adopt-N` |
| `transition_identifier` | `speclink-review-N-v1` | `speclink-adopt-N-v1` |
| `promotion_edge` | `proposal -> spec_draft` | `spec_draft -> canonical_artifact` |
| `gate_type` | `review` | `confirmation` |
| `reviewer_or_decider` | Codex, source reviewer | SpecLink project owner |
| `decision_timestamp` | `2026-12-26T04:06:00Z` | `2026-12-26T04:01:04Z` |
| `outcome` | `approved` | `confirmed` |
| `rationale` | Register finding for N | Use the confirmed hierarchy as the product plan and start M1. |
| `source_ref` | Register source at the pin | `docs/drafts/SPECLINK-SPEC-N.yaml` at the pin |
| `target_ref` | `docs/drafts/SPECLINK-SPEC-N.yaml` at the pin | `specs/nodes/SPECLINK-SPEC-N.yaml` in this adoption |

For this review the [pinned roadmap](https://github.com/0al-spec/SpecLink/blob/76acd98af26a7614c3b3b0a46a92c09e1342da51/.specgraph-workspace/docs/roadmap.md)
serves as the proposal for its own planning branches. Other inputs in each
draft supply context. Each canonical record takes its source directly from
the corresponding ingress target.

| N | Register source | Register finding |
| --- | --- | --- |
| 0001, 0041 | `docs/proposals/0001-pinned-catalog.md` | The catalog pins the operation. Fixture checks keep filtered tests and malformed results separate from observed calls. |
| 0002 | `docs/proposals/0002-observed-decision.md` | A reported decision requires the selected observation even when the rule factory ran. |
| 0003 | `docs/proposals/0003-selection-use.md` | Ordered attempts determine the first route or an explicit absence. |
| 0004 | `docs/proposals/0004-supervisor-prompt-use.md` | The isolated check stops at the released prompt or refusal. |
| 0005, 0042, 0043 | `docs/proposals/0005-decision-use.md` | The shared contract separates output agreement, observed use and report limits. A local client can still lack an external binding. |
| 0006 | `docs/proposals/0006-speclink-opentelemetry.md` | Diagnostics remain optional and cannot supply missing observations. |
| 0007–0015 | `docs/proposals/0007-core-mvp.md` | The verifier and client trials converge on independent replay while keeping the historical review separate. |
| 0016–0017, 0035–0036 | `docs/roadmap.md` | The root connects the pilots, Core and Swift authoring to the product decisions. |
| 0018–0023, 0037 | `docs/roadmap.md` | Fourteen design findings retain distinct controls for gaps, contradictions and behavior changes. |
| 0024–0028, 0038 | `docs/roadmap.md` | M1 compares declaration styles before later trials introduce generated contracts, observations and safeguards. |
| 0029–0034, 0039–0040 | `docs/roadmap.md` | Product inspection separates runtime and structural signals from admission and distribution decisions. |

## Materialization check

The drafts remain intact. All 43 canonical nodes preserved their IDs, authored
titles, input references, ordered criteria and complete BDD scenarios. Nodes
0002, 0004 and 0006 gained an explicit objective and scope drawn from their
own declarations and proposals. Absent edge lists became empty lists.
The following child-to-parent assignments came from
`docs/roadmap.yaml`, Git blob `c051604509ab6f4eca49cb5436db978be9c208dc`.

| Children | Parent |
| --- | --- |
| 0001, 0002, 0005 | 0017 |
| 0003, 0004 | 0005 |
| 0006 | 0039 |
| 0007 | 0035 |

The reviewed tree has 42 `refines` edges, 15 trial prerequisites in `depends_on`
and 59 contextual `relates_to` links. All targets resolve. Refinements and
prerequisites are each acyclic. Preview labels and review counters stayed out
of the graph. The canonical nodes omit `draft_status`. Node 0025 entered
`specified` and the other 42 entered `outlined`, all with `gate_state: none`.

## Supervisor scope

A Supervisor dry run showed an empty goal when only `specification.objective`
was present. At `2026-12-26T04:07:46Z`, all 43 nodes gained a top-level
`prompt` that repeats the objective and limits refinement to the node's
declared scope and acceptance criteria. Both `outputs` and `allowed_paths`
list only the node's own
`specs/nodes/SPECLINK-SPEC-N.yaml` relative to the product workspace.
These fields grant no authority to edit other nodes, source drafts, Swift code
or tests. Authority to start M1 comes from the owner's instruction.

## Evidence boundary

The [historical Core review](0007-core-mvp/review.md) stays bound to its original
revision. Its partial checks at `0008#/acceptance/1` and `0015#/acceptance/3`
remain open. No historical finding becomes acceptance evidence through adoption.
