# M5–M8 · Evidence and lifecycle review

The [replay at 9a09264](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Proof/REPLAY.md) passed **44 of 44 discovered XCTest methods**.
The [updated plan](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Proof/README.md) binds 22 claims through four
FeaturePassports to [five reviewed declarations at e6f4550](https://github.com/0al-spec/SpecLink/tree/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes).
M5 shares one passport across 0044 and 0048. All 22 claims and their
selector sets match the pre-split plan. Independent review matched all
**34 BDD scenarios** to Swift checks or local trials. No Gherkin suite ran.

| Scope | Acceptance items | Public observations | Separate local trials |
| --- | ---: | ---: | ---: |
| Public checks only | 20 | 20 | 0 |
| Mixed scope, 0046 `/acceptance/2` | 1 | 1 | 1 |
| Local only, 0044 `/acceptance/3` | 1 | 0 | 1 |
| **Total** | **22** | **21** | **2** |

Each discovered method had one successful xUnit case and one matching log
entry. A filtered run produced no report. The public report records 21
`observed_pass` rows and flags two gaps for local checks. Both passed separately, with the
mixed claim counted once. Evidence remains `provider_reported` and
admission `not_evaluated`.

An independent check matched the local supplement to this run, binary,
mapping, report and both gaps. It rejected the pre-split supplement despite
an identical binary. The run ID, mapping, report and gaps differed.

## Owner decision and M5 pointer changes

The project owner approved the M5 split and authorized the lifecycle steps
through `reviewed` for 0030, 0048 and 0044–0047. The decision covers the
criterion mapping and verification mechanisms. Product acceptance and
thresholds remain outside its scope.

The [original 0044](https://github.com/0al-spec/SpecLink/blob/bfcb21253948c80d921bc3ad1d8f713c8eefa8eb/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0044.yaml)
had seven criteria. Supervisor stopped at `split_required` because the
limit is five. [Parent 0044](../../specs/nodes/SPECLINK-SPEC-0044.yaml)
retains four criteria for Swift binding and snapshot checks. It depends on
[child 0048](../../specs/nodes/SPECLINK-SPEC-0048.yaml), which resolves
selectors and effective HCS properties under three criteria. All seven
criteria retain their original wording.

The initial split left all nine M5 scenarios on the parent. The reviewed
version keeps four on the parent and moves five to the child. All nine keep
their original IDs and steps, including the `SPECLINK-MAP-0044` prefix.
Together with seven M6, nine M7 and nine M8 scenarios, that preserves all 34.

| Original address at `bfcb212` | Obligation | Reviewed address at `e6f4550` |
| --- | --- | --- |
| `SPECLINK-SPEC-0044#/acceptance/0` | `same-address` | `SPECLINK-SPEC-0048#/acceptance/0` |
| `SPECLINK-SPEC-0044#/acceptance/1` | `selector-errors` | `SPECLINK-SPEC-0048#/acceptance/1` |
| `SPECLINK-SPEC-0044#/acceptance/2` | `local-declaration` | `SPECLINK-SPEC-0044#/acceptance/0` |
| `SPECLINK-SPEC-0044#/acceptance/3` | `stale-inputs` | `SPECLINK-SPEC-0044#/acceptance/1` |
| `SPECLINK-SPEC-0044#/acceptance/4` | `static-report` | `SPECLINK-SPEC-0044#/acceptance/2` |
| `SPECLINK-SPEC-0044#/acceptance/5` | `effective-source` | `SPECLINK-SPEC-0048#/acceptance/2` |
| `SPECLINK-SPEC-0044#/acceptance/6` | `private-map` | `SPECLINK-SPEC-0044#/acceptance/3` |

The [current M5 mapping](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Proof/M5/mapping.json)
uses both node ID and pointer. At 0044 `/acceptance/0`, the
[old mapping](https://github.com/0al-spec/SpecLink/blob/06b1578b895c9d97032648c45819b45eb5007c7d/Experiments/ArchitectureBinding/Proof/M5/mapping.json)
selected an address. The same pointer now checks a Swift declaration.
Historical observations retain their original revision and address.

## Lifecycle transitions

[Supervisor 13db85f5](https://github.com/0al-spec/SpecGraph/blob/13db85f5b6af7a7e9d4f07622473b97f4258a2c0/tools/supervisor.py)
recorded eight successful checks for each transition.
All 18 candidates in the table reached `review_pending` and received separate
`approve` decisions. Automatic approval was off. All six final exports matched
their corresponding declarations at `e6f4550` byte for byte.

| Reviewed node | `outlined` → `specified` | `specified` → `linked` | `linked` → `reviewed` | Final gate |
| --- | ---: | ---: | ---: | --- |
| [0030 · FeaturePassport mapping](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0030.yaml) | 8/8 | 8/8 | 8/8 | `none` |
| [0048 · M5 · Address and HCS resolution](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0048.yaml) | 8/8 | 8/8 | 8/8 | `none` |
| [0044 · M5 · Swift binding](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0044.yaml) | 8/8 | 8/8 | 8/8 | `none` |
| [0045 · M6 · Single-run measurement](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0045.yaml) | 8/8 | 8/8 | 8/8 | `none` |
| [0046 · M7 · Paired comparison](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0046.yaml) | 8/8 | 8/8 | 8/8 | `none` |
| [0047 · M8 · Policy evaluation](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0047.yaml) | 8/8 | 8/8 | 8/8 | `none` |

Two earlier attempts to link 0048 left it at `specified`. The first candidate
failed semantic grounding for `/acceptance/2`. Its evidence named the check
but omitted the expected HCS behavior. The executor blocked a retry without
a new candidate. A separate corrected candidate specified that a qualified
rule overrides both source and symbol and that missing properties or a
different source must stop binding without fallback. Only that approved
transition counts in the table.

All 18 runs recorded the optional `ontology_supervisor_semantic_gate`
as `unavailable` because the saved report was missing. Supervisor continued
under `soft_review_evidence`. No ontology decision followed.

<details>
<summary>Supervisor run IDs for the split and 18 approved transitions</summary>

The split ran separately as `20261227T064601Z-SPECLINK-SPEC-0044-662c9246`.

| Node | To `specified` | To `linked` | To `reviewed` |
| --- | --- | --- | --- |
| 0030 | `20261226T224331Z-SPECLINK-SPEC-0030-8538c67d` | `20261227T064835Z-SPECLINK-SPEC-0030-532bafe3` | `20261227T064852Z-SPECLINK-SPEC-0030-115b4898` |
| 0048 | `20261227T064921Z-SPECLINK-SPEC-0048-66a6b4fe` | `20261227T065053Z-SPECLINK-SPEC-0048-540e6d1d` | `20261227T065102Z-SPECLINK-SPEC-0048-a6cc0686` |
| 0044 | `20261227T065130Z-SPECLINK-SPEC-0044-a61dea10` | `20261227T065156Z-SPECLINK-SPEC-0044-e5394882` | `20261227T065206Z-SPECLINK-SPEC-0044-4054fbe0` |
| 0045 | `20261227T065216Z-SPECLINK-SPEC-0045-0e1bf04d` | `20261227T065227Z-SPECLINK-SPEC-0045-5b560121` | `20261227T065237Z-SPECLINK-SPEC-0045-be03c042` |
| 0046 | `20261227T065246Z-SPECLINK-SPEC-0046-6ea3bd76` | `20261227T065256Z-SPECLINK-SPEC-0046-7984b595` | `20261227T065306Z-SPECLINK-SPEC-0046-f737a638` |
| 0047 | `20261227T065314Z-SPECLINK-SPEC-0047-16d993f1` | `20261227T065324Z-SPECLINK-SPEC-0047-b5a1f142` | `20261227T065334Z-SPECLINK-SPEC-0047-499f4088` |

</details>

## [0030 · One criterion mapping](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0030.yaml)

The [M8 mapping](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Proof/M8/mapping.json#L8) links `selected-report`
through `bind-selected-report` to `SPECLINK-SPEC-0047#/acceptance/1`.
Its operation is `M8.evaluate` and its report kind is `criterion_evaluation`.
All seven selectors, including `testPinnedExampleAndShareableFields`,
contributed to **one** `observed_pass` row in XCTest scope. This example
reuses an M8 observation and adds no item to the totals.

The [mapping controls](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Tools/test-architecture-mapping.py#L65-L126)
cover missing revisions, changed destinations and combined or missing
claims. A reviewer still assesses meaning and authority.

## Scenario matches

Read N as the zero-based `/acceptance/N` at `e6f4550`. M5 also names
the node. BDD names show the suffix after each prefix, with a dash for
the base scenario. Public selectors start with `ArchitectureBindingTests.`.
One method may cover parts of several scenarios.

### M5 · [Address resolution](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0048.yaml) and [Swift binding](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0044.yaml)

`SPECLINK-MAP-0044` · [BindingTests](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/BindingTests.swift)

| BDD | Node / N | XCTest method or local trial | Observation |
| --- | --- | --- | --- |
| — | 0048 / 0 | `BindingTests/testAddressAndStaticReport` | Bare and qualified PlaneGate selectors identified the same element and Swift declaration. |
| `SELECTOR` | 0048 / 1 | `BindingTests/testUniquenessBeforeFollowingProperties` | The bare name was ambiguous. The direct-child selector and #gate agreed. An absent name was missing. |
| `SOURCE` | 0044 / 0 | `BindingTests/testLocalBindingsOnly` | Comments and strings yielded no local binding. Two declarations were ambiguous. Invalid Swift was rejected. |
| `STALE` | 0044 / 1 | `BindingTests/testStaleInputs` | Changing HC, HCS or Swift bytes independently invalidated its pin. |
| `STATIC` | 0044 / 2 | `BindingTests/testAddressAndStaticReport` | The encoded address, three digests, location and context matched. The Hypercode revision agreed with the lock. |
| `DUPLICATE` | 0048 / 1 | `BindingTests/testUniquenessBeforeFollowingProperties` | Duplicate IDs produced HC3001 even for a unique name. |
| `OVERRIDE` | 0048 / 2 | `BindingTests/testEffectiveCascadeAndNoFallback` | The qualified HCS rule supplied both winning properties. |
| `INCOMPLETE` | 0048 / 2 | `BindingTests/testEffectiveCascadeAndNoFallback`<br>`BindingTests/testPathEscape` | Missing properties, a different file and path escape stopped binding. |
| `MARKERMAP` | 0044 / 3 | Local selector trial | Three selectors found two elements sharing one declaration. The child differed from both parent addresses. |

### [M6 · 0045 · Measure one run](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0045.yaml)

`SPECLINK-MEASURE-0045` · [ObservationTests](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/ObservationTests.swift) · [SummaryTests](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/SummaryTests.swift)

| BDD | N | XCTest method or local trial | Observation |
| --- | --- | --- | --- |
| `BINDING` | 0 | `ObservationTests/testReplayPreservesIdentityThroughEqualCounts`<br>`ObservationTests/testChangedMapStopsMeasurementWithOriginalPin`<br>`ObservationTests/testRefuseInconsistentInput` | Changing the element, editing the pinned map or supplying an invalid digest stopped measurement. |
| `DIRECT` | 1 | `ObservationTests/testDirectRequiresBothReferences` | A direct pair required both operation and invocation. A reconstruction rejected either reference. |
| `REPLAY` | 2 | `ObservationTests/testReplayPreservesIdentityThroughEqualCounts` | Equal counts hid A lost and D gained. Reconstructed loss was 1/3. |
| `MATCHES` | 2 | `ObservationTests/testDuplicateAndUnmatchedDoNotImplyBackground` | One duplicate and one unmatched point left coverage unchanged. Neither supplied a background label. |
| `BACKGROUND` | 3 | `ObservationTests/testOnlyExplicitLabelsCountEvenWhenMatchingIsWrong` | Only two input points were labelled. Removal was 1/2. |
| `GAPS` | 3 | `ObservationTests/testMissingAndEmptyBoundaries`<br>`SummaryTests/testObservationSummaryDistinguishesMissingAndEmpty`<br>`SummaryTests/testPartialOriginWithholdsUnobservedChangesAndRetainsCompleteCounts` | An absent exit left loss unknown. An observed empty exit lost 1/1. Complete observations remained available. |
| `LOCAL` | 4 | `SummaryTests/testObservationSummarySeparatesOriginsAndPoolsCaseLocalCounts`<br>`SummaryTests/testObservationSummaryDistinguishesMissingAndEmpty` | The labelled fixture kept origins separate and reported 3/4 background removal for reconstructed cases. In the separate local replay, direct observations lacked labels and the summary reported `missing_labels`. |

### [M7 · 0046 · Compare a repeated baseline with a variant](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0046.yaml)

`SPECLINK-COMPARE-0046` · [ComparisonTests](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/ComparisonTests.swift) · [SummaryTests](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/SummaryTests.swift)

| BDD | N | XCTest method or local trial | Observation |
| --- | --- | --- | --- |
| `REPEAT` | 1 | `ComparisonTests/testRepeatAndGateCompareIDsEvenWhenCountsMatch`<br>`ComparisonTests/testRepeatRejectsSwappedDuplicateButAcceptsReordering` | Reordering passed. Swapping a point for a duplicate covering the same end failed. |
| `CONTEXT` | 1 | `ComparisonTests/testAnnotationAndMissingBoundariesWithholdBothDeltas`<br>`ComparisonTests/testFixedContextAndCaseInputs`<br>`ComparisonTests/testOriginsAndIndependentReplays` | Annotation drift or an omitted case withheld both comparisons. |
| `FIT` | 1, 2 | `ComparisonTests/testFixedContextAndCaseInputs`<br>Local 1.25× replay | Mode and fit changes blocked comparison. The local replay kept samples, initialization and plane fixed. |
| `MONOTONIC` | 2 | `ComparisonTests/testMonotonicityIsCheckedAtPlaneGateOnly`<br>`ComparisonTests/testRepeatAndGateCompareIDsEvenWhenCountsMatch`<br>Local 1.25× replay | At 1.25× the gate could not lose a survivor. At 0.8× it could not admit a new one. Downstream losses were allowed. |
| `PAIR` | 0 | `ComparisonTests/testPairedDirectObservationsRequireDistinctBoundariesAndOrigin`<br>`ComparisonTests/testInvalidFilterOutputsAndDirectReferences`<br>`ComparisonTests/testOriginsAndIndependentReplays` | Repeated boundary names, reused direct pairs, foreign points and mixed origins blocked comparison. |
| `RECOVERY` | 3 | `ComparisonTests/testRecoveryAtPlaneGateOnly` | B returned at PlaneGate only. Final coverage remained A. |
| `EXCHANGE` | 3 | `ComparisonTests/testExchangeAtColorPlateaus`<br>`ComparisonTests/testPerCaseOutputSwapsAndPooledBackground` | At ColorPlateaus, B replaced A with no change in total count. |
| `EXTRAS` | 3 | `ComparisonTests/testExtraDuplicateAndUnmatchedWithoutBackgroundLabels`<br>`ComparisonTests/testMissingLabelsAndEmptyOutputs` | Two extra points added one duplicate and one unmatched point at both outputs. Removal remained unavailable. |
| `LOCAL` | 4 | `SummaryTests/testComparisonSummaryPublishesBothAggregatesAndRemovalFractions`<br>`SummaryTests/testIncompatibleComparisonSummaryWithholdsDetailsAndCounts` | The summary retained 2/2 and 1/2 removal. An incompatible comparison omitted both counts and details. |

The local replay used tuning cases. It measured points at PlaneGate and
ColorPlateaus. It cannot establish a device run, a better imported grid
or fewer manual corrections.

### [M8 · 0047 · Evaluate a diagnostic criterion](https://github.com/0al-spec/SpecLink/blob/e6f4550247af7e3ca8f62f4610b63defc7d3c153/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0047.yaml)

`SPECLINK-POLICY-0047` · [EvaluationTests](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/EvaluationTests.swift)

| BDD | N | XCTest method or local trial | Observation |
| --- | --- | --- | --- |
| `TARGET` | 0 | `EvaluationTests/testReviewAnchorsAndOneCriterion`<br>`EvaluationTests/testContextDriftAndDirectObservation` | Only the selected obligation was evaluated. An extra obligation or a changed target was rejected. |
| `PINS` | 0, 3 | `EvaluationTests/testIndependentPinsAffectTheReferenceWithoutDisclosure`<br>`EvaluationTests/testMissingPolicyIncompatibleComparisonOrUnavailableRates` | Changed pins or a missing policy withheld the result without exposing the pins. |
| `REPLAY` | 1, 3 | `EvaluationTests/testStaleBindingStopsReplayBeforeEvaluation`<br>`EvaluationTests/testContextDriftAndDirectObservation`<br>`EvaluationTests/testMissingPolicyIncompatibleComparisonOrUnavailableRates` | Changed link, repeat or metric and reconstructed inputs blocked a verdict. Stale Swift stopped replay. |
| `RUN-LINK` | 1 | `EvaluationTests/testOneOperationCannotIdentifyTwoArmsEvenWithDistinctInvocations`<br>`EvaluationTests/testSubstitutingOneCaseOperationAtBothBoundariesWithholdsVerdict` | Arm ID reuse and substitution in only the second case withheld M8 while M7 stayed comparable. |
| `SPLIT` | 1 | `EvaluationTests/testHoldoutRequiresCompleteDeclaredIndependentInputsAndAnnotations` | Overlapping inputs or annotations and a mismatched cohort blocked evaluation. |
| `POOL` | 2 | `EvaluationTests/testPoolCasesBeforeDivisionIncludingExplicitEmptyLabels`<br>`EvaluationTests/testSelectedBoundaryAndImprovedRemovalDespiteExcessLoss` | Pooled loss was 1/4 and removal 2/3. Recoveries did not offset losses. The repeat added no weight. |
| `LIMITS` | 3 | `EvaluationTests/testQuarterAndTwoThirdsLimitsIndependently`<br>`EvaluationTests/testBothLimitsOnInsideOutsideAndNoCompensation` | Both limits were checked below, at and above equality. Each strict tie failed. Large integers retained exact ordering. |
| `GAP` | 3 | `EvaluationTests/testPoolCasesBeforeDivisionIncludingExplicitEmptyLabels`<br>`EvaluationTests/testMissingPolicyIncompatibleComparisonOrUnavailableRates` | Missing labels withheld both goals despite excess loss. Empty sets contributed zero counts. Either zero denominator blocked evaluation. |
| `SCOPE` | 4 | `EvaluationTests/testPinnedExampleAndShareableFields`<br>`EvaluationTests/testIndependentPinsAffectTheReferenceWithoutDisclosure` | Aggregate fields retained trust and admission. Changing an external pin changed the reference without disclosing the pin. |

The separate engineering control returned `met` and the stricter control
returned `unmet` on the same counts. The tuning replay returned `withheld`
for missing policy. These checks have no XCTest run identity and establish
no production operation or product limits.

## Historical checks before the split

The [original replay](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Proof/REPLAY.md)
and [repeat at 06b1578](https://github.com/0al-spec/SpecLink/blob/06b1578b895c9d97032648c45819b45eb5007c7d/Experiments/ArchitectureBinding/Proof/REPLAY.md)
each passed 44 methods against `bfcb212`. A macOS run at
[13eb3c9](https://github.com/0al-spec/SpecLink/blob/13eb3c9d50034fd058ce0a29d998adb46fbae66d/Experiments/ArchitectureBinding/Proof/REPLAY.md#L37-L40)
used a different run ID and reproduced the original mapping and both
aggregate summaries byte for byte.

An earlier macOS control at [9dd4d8d](https://github.com/0al-spec/SpecLink/blob/9dd4d8d2e9e4f34160ee2950c5e885bda46c1ec1/Tools/check-architecture-proof.py#L80-L114)
added a temporary test that threw `XCTSkip`. SwiftPM exited successfully
and xUnit omitted the skip. The verbose log recorded it, so the collector
refused to publish a report. An explicit failure also produced no report.
These isolated controls fall outside the 44-test count.

### Two historical M5 controls for 0030

In a separate synthetic check of the [mapper](https://github.com/0al-spec/SpecLink/blob/06b1578b895c9d97032648c45819b45eb5007c7d/Tools/check-architecture-mapping.py)
at `06b1578`, two pairs used the original 0044 pointers at `bfcb212`.

| Pair | Effect of removing the second row from a simulated collection |
| --- | --- |
| `same-address` /0 and `static-report` /4 | Both used `testAddressAndStaticReport`. The selector set stayed intact, but only /0 remained in the pair. |
| `same-address` /0 and `stale-inputs` /3 | Only /0 remained and the selector set lost `testStaleInputs`. |

The mapper accepted **two** unchanged, reserialized inputs with refreshed
pins. It refused **13** variants with combined, missing or ambiguous
bindings, checks or pointers. The mapper also refused a compound binding
that retained both selectors. These controls tested mapping completeness
and simulated row selection. They executed no XCTest methods and added
no observations to the replay.
