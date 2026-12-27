# M9 · Async decision delivery

On 2026-12-27 the project owner authorized taking [0049](../../specs/nodes/SPECLINK-SPEC-0049.yaml)
through review with the collected evidence. The [adoption record](m9-adoption.md)
covers the earlier decision to include the node in the graph.

**What the receiver check adds.** A worker chose `failed`, the queue accepted
`failed`, and the consumer read `failed`. In the masked trial the handler
received `completed` and performed one write. The panel still showed
`incomplete`. A check of the queue receipt and final phase would have missed
the substitution. The entry probe exposed it.

## What ran

The starting [SpecLink revision](https://github.com/0al-spec/SpecLink/blob/30e5ee8065783e6fe09bc61050af2997061e7f9e/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0049.yaml)
contains the reviewed implementation and the original five criteria.
The [scenario matrix](https://github.com/0al-spec/SpecLink/blob/30e5ee8065783e6fe09bc61050af2997061e7f9e/Design/DecisionUse/AsyncDelivery.md#build-negative-controls)
maps all 11 scenarios to 17 Swift Testing functions. A focused run repeated
those 17 and 11 public API tests from the earlier 118-test Host run. All 28
names matched the terminal pass events and xUnit results without skips.
These are native tests. No separate Gherkin runner was used.

The two local [BuildHunter trials](https://github.com/SoundBlaster/BuildHunter/blob/db5beddeb2fdd39d538e669ab8e946328fb0a1e8/specs/speclink/receiver/README.md)
used the application's own [FeaturePassport](https://github.com/SoundBlaster/BuildHunter/blob/db5beddeb2fdd39d538e669ab8e946328fb0a1e8/specs/speclink/receiver/passport.json)
and the public SpecLink runtime. The first run passed 202 tests. A repeat
without rebuilding passed 13 selected tests. Each run exercised 16 pairs
of windows through the Debug channel, yielding 32 operation reports.

| Criterion | SpecLink controls | BuildHunter observations |
| --- | --- | --- |
| 0 · TARGET | Reject an ambiguous target or a request for unsupported external mapping before replay. An accepted offer alone leaves the receiver obligation open. | The local `terminal-write` binding selected `active-report-write`. All five anchors resolved. A previous passport failed even with a new digest. |
| 1 · ORDER, SWAP, TWICE | Reverse the application order and shuffle events. Two executions of job A give counts 2 and 0. Repeating a write record leaves counts 1 and 1. | `keys` exposed the crossed dispatches. `cross` exposed the receiver change after reading. The windows used distinct operations. |
| 2 · STOP, REFUSAL, CONFLICT, EFFECT | Distinguish all four stops. A witnessed refusal at generation 16 met the older-job policy at 17. Removing the witness left a gap. Incompatible observations remained conflicting. | A decline, discard and filter stopped at different boundaries. A direct guard rejection remained unlinked. The following current dispatch produced one write. |
| 3 · MASK, GAP | A changed argument and a lost return produced both findings. The contradiction took precedence. A missing argument broke the chain. | `before` changed the send argument. `mask` changed handler input after the read. Both reports counted one write. |
| 4 · OFF | Recording on, losing the return, and recording off produced the same sends, returns and panel states. Projection counts were 6, 6 and 0. | A missing return left a visible write. Disabled recording left an empty journal while the model still ran. |

## Reading the results

Across both runs, 16 reports were `consistent`, 32 were `inconsistent` and
16 were `missing_evidence`. All 64 outcomes and observed write orders matched
the expected controls. Host, installed CLI and DeliveryReader produced the
same bytes for each operation. Supplying 64 journals from the other run
and 64 from the earlier build attributed zero foreign writes.
The application matrix covers one job per operation. The two-job duplicate,
allowed refusal and incompatible-witness controls ran in SpecLink.

The [BuildHunter merge](https://github.com/SoundBlaster/BuildHunter/blob/db5beddeb2fdd39d538e669ab8e946328fb0a1e8/macos/Tests/BuildHunterTests/TerminalReceiverTests.swift#L380-L473)
preserved the tested tree. Its test target used SpecLink `30e5ee80`.
The passport pins the application sources at `549ae268`. The artifact digest
identifies the test bundle executable. The [test recorder](https://github.com/SoundBlaster/BuildHunter/blob/db5beddeb2fdd39d538e669ab8e946328fb0a1e8/macos/Tests/BuildHunterTests/TerminalReceiverTests.swift#L188-L192)
omits attachments in CI. The replay used the original local attachments.
Raw plans, journals and device data remain private.

## Supervisor decisions

[Supervisor 13db85f5](https://github.com/0al-spec/SpecGraph/blob/13db85f5b6af7a7e9d4f07622473b97f4258a2c0/tools/supervisor.py)
ran on an isolated copy of the product graph. The local executor submitted
only `acceptance_evidence` changes. Each proposal reached `review_pending`.
The operator resolved each gate separately under the owner's instruction.
Automatic approval was disabled.

| Transition | Evidence added | Checks | Decision (UTC) |
| --- | --- | ---: | --- |
| `outlined` → `specified` | Controlled examples for each criterion | 8/8 | 17:46:32 · approve |
| `specified` → `linked` | Runtime, reader and missing-link checks | 8/8 | 17:47:02 · approve |
| `linked` → `reviewed` | Consumer replay and negative controls | 8/8 | 17:48:06 · approve |

The final gate is `none`. All five criteria and eleven scenarios retain their
original wording, order and IDs where assigned. The four-child warning on
[0005](../../specs/nodes/SPECLINK-SPEC-0005.yaml) remains open.
Review covers M9 under the declared probes and policies. It grants no
transport guarantee or approval of an application decision. Reports remain
`provider_reported` with admission `not_evaluated`.
