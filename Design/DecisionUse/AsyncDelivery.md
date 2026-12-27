# M9 · Did the assigned panel apply the decision?

Choose the `apply` criterion in the synthetic [FeaturePassport fixture](../../Tests/SpecLinkTests/ReceiverPlanTests.swift).
Its `panel-write` binding requests `observed_use` through the panel’s effect.
The separate `offer` criterion ends at queue acceptance. Check each job for
one write by its assigned panel and inspect the value that reached the handler.

## Application-owned passports

Use `receiver_write_v1` with `scope` set to `observed_use` and `mapping` set
to `local`. See the [independent SwiftPM client](../../Developer/README.md#follow-an-asynchronous-decision)
and its [fixture builder](../../Examples/Lane/Adoption/delivery_fixture.py).
The profile selects exactly one criterion and one binding with these five
distinct roles. Each role names an application element and its required probe.

| Role | Observe at | Required attributes |
| --- | --- | --- |
| decision | Caller before binding and chosen projection | job, choice, code |
| send | Actual argument and queue return | argument, dispatch, address, generation, accepted, code |
| read | Dequeue before filtering, or a witnessed discard | dispatch, address, generation, read, code, discard, filter |
| entry | Handler input before its guard | read, receiver, code |
| effect | Executed write or guard refusal | write, refusal |

Each element after the first consumes its predecessor. Each has one Swift
anchor at the planned revision and one required
`fp.feature.code_path.executed` probe with `operation_id` and `invocation_id`.
Only unconditional probes apply here. Omit `required_when` or set it to
`always`. The profile cannot resolve external contract mappings.

Choose a fresh run ID per execution and distinct job and dispatch IDs
within the operation. Pin the receiver, generation, code allowlist and policy
before recording. The default example uses `oneWrite`. With
`allowOldRefusal(current:)`, a witnessed refusal also satisfies the plan
when the assigned generation is older than the pinned current generation.
A missing entry or a discard cannot stand in for a refusal.

The application provides a bounded, nonblocking observation sink. Keep a
lost token `unlinked`. Recreating it from a matching value, timestamp or
generation would hide the gap. Derive the actual receiver from the executing
handler. Copying the expected destination into the entry would hide a misroute.
For deferred work carry the read until the handler enters. Call `write()`
after the state change and `refuse()` on the rejecting branch.

The host validates declared anchors, digests and links. The caller must
independently verify the source revision, build and probe placement. The Lane
fixture uses a synthetic revision derived from its source file. A journal
cannot authenticate a producer or attest to a particular build. Keep raw
journals private. Reports release scoped identities and approved projections.
An incomplete trace can retain evidence of an independent mismatch.

## Run the pilot

From the repository root with Swift 6.4, prepare dependencies and run Swift Testing
in [Host](../../Host/Package.swift). The filter selects functions across three files.

```sh
sh Tools/prepare.sh
swift test --package-path Host --traits CoreTracing --disable-experimental-prebuilts --disable-xctest \
  --filter 'receiverTarget|deliveryPilot|twoAcceptedOffers|reverseApplications|distinguishCrossedOffers|countInvocations|locateSubstitution|recorderLoss'
```

## Follow two jobs

1. Pin the plan digest before replay. [ReceiverPlan](../../Sources/SpecEvidence/ReceiverPlan.swift)
   checks the passport digest, binding, Swift anchors and five required probes
   before reading events. Give each job a distinct ID and dispatch reference.
2. In the [stream trial](../../Tests/SpecLinkTests/ReceiverStreamTests.swift),
   the worker chooses `failed` for two generation 17 jobs assigned to different panels.
   The caller links each job to its runtime decision before binding. Follow
   the argument reference to the dispatch and address on the actual letter.
3. Both sends return `true`. A separate task reads the letters from `AsyncStream`
   before filtering and invokes the panels in reverse order. Each records its input before the guard.
4. Inspect each job’s `trace` in the [report](../../Sources/SpecEvidence/AsyncDelivery.swift).
   Compare `decision` and `argument`, then match `reads` to `entries` by read ID.
   Check the receiver and effects of each invocation within this run and operation.
   Removing the caller links leaves `missingEvidence` even when both values match.

Each panel starts with one warning. The final phase stays `incomplete` even when
the warning count differs. Use the first mismatch in `findings` to locate the change.

| Trial | Sent | Read | Handler input | Warnings per panel | First mismatch |
| --- | --- | --- | --- | ---: | --- |
| Baseline | failed | failed | failed | 2 | None |
| `beforeSend` | completed | completed | completed | 1 | `argument` |
| `afterRead` | failed | failed | completed | 1 | `entry` |

Both substitutions yield `inconsistent` with one write per job. A lost return adds a gap.
The trace shows approved values as `.observed`. Unknown codes, dispatch references
and panel IDs appear as `.withheld`. With no linked events, scalar fields stay `.absent`
and the read and entry sets stay empty.

## Build negative controls

Use the [journal tests](../../Tests/SpecLinkTests/ReceiverEvidenceTests.swift) to vary
one witness at a time. Distinguish a declined send, discard before read, filtering
after read and guard refusal after entry. Remove the decisive witness and check
`lastLinked` and `findings` for the gap. Replay a generation 16 refusal under
`oneWrite` and `allowOldRefusal(current: 17)`. Only the latter permits it.
Both reports count zero writes. A separate run cannot fill a local gap.
If two observations disagree under one read or invocation ID, the verifier
reports a conflict and leaves the write unattributed.
Compare sends, returns and writes across three recording modes. Dropping a return
sample leaves a gap. Disabling recording skips all projections and emits no events.

The [0049 scenarios](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0049.yaml)
share the prefix `SPECLINK-DELIVERY-0049-`. Check that all 17 functions ran.

| Criterion | Scenario | Swift Testing functions |
| --- | --- | --- |
| `/acceptance/0` | TARGET | `receiverTargetPinsOriginalBytesBeforeReplay`, `receiverTargetRejectsRepinnedAmbiguityAndExternalMapping`, `receiverTargetRejectsUnassignedOrRepeatedDispatches`, `twoAcceptedOffersLeaveThePanelObligationOpen` |
| `/acceptance/1` | ORDER | `reverseApplicationsKeepTheirCallsAcrossJournalPermutation`, `deliveryPilotRejectsForeignReferences`, `deliveryPilotDoesNotAttributeThroughAmbiguousIDs` |
| `/acceptance/1` | SWAP | `distinguishCrossedOffersFromCrossedReceivers`, `deliveryPilotRejectsAmbiguousDispatches` |
| `/acceptance/1` | TWICE | `countInvocationsEvenWhenBothReadsSucceeded` |
| `/acceptance/2` | STOP | `deliveryPilotNeedsTheActualStopWitness` |
| `/acceptance/2` | REFUSAL | `deliveryPilotRefusalDependsOnThePinnedPolicyAndAge` |
| `/acceptance/2` | CONFLICT | `deliveryPilotKeepsExclusiveOutcomesAndUnlinkedCalls`, `deliveryPilotDoesNotAttributeThroughAmbiguousIDs` |
| `/acceptance/2` | EFFECT | `reverseApplicationsKeepTheirCallsAcrossJournalPermutation`, `countInvocationsEvenWhenBothReadsSucceeded`, `deliveryPilotKeepsExclusiveOutcomesAndUnlinkedCalls` |
| `/acceptance/3` | MASK | `locateSubstitutionDespiteIdenticalPhase`, `deliveryPilotReportsOnlyLinkedApprovedFacts` |
| `/acceptance/3` | GAP | `deliveryPilotRetainsSubstitutionAndLossWithoutRepair` |
| `/acceptance/4` | OFF | `recorderLossAndOptOutPreserveQueueBehavior`, `deliveryPilotReportsOnlyLinkedApprovedFacts` |

## Limits

The internal `panel_write_v1` profile assumes a trusted caller, faithful probes
and a single copy of each message. It accepts local bindings only. The synthetic
revision and artifact digest exercise plan validation. Verifying the running
build against source and resolving external bindings remain outside this pilot.
Reports remain `provider_reported` with admission `not_evaluated` regardless of test outcome.
