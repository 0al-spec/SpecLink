# M5–M8 · Evidence and open decisions

The local replay passed **44 of 44 discovered XCTest methods**. Independent
review matched all **34 BDD scenarios** to checks for **22 acceptance items**.
These are matches to Swift tests and local trials. No Gherkin suite ran. Evidence
remains `provider_reported` with admission `not_evaluated`.

The owner still needs to decide how to structure M5 and whether to advance
the 0030 verification plan. Neither decision follows from the test count.

## What the public replay covers

The [replay at f9985f0](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Proof/README.md) used
[declarations at bfcb212](https://github.com/0al-spec/SpecLink/tree/bfcb21253948c80d921bc3ad1d8f713c8eefa8eb/.specgraph-workspace/specs/nodes). The independent check reconciled
the Git tree and 47 recorded source inputs, validated four FeaturePassports
and compared every claim with its original acceptance text. Each discovered
selector had exactly one successful xUnit case and one matching pass in
the XCTest log. A filtered run was refused without a report.

| Scope | Acceptance items | Public observations | Separate local trials |
| --- | ---: | ---: | ---: |
| Public checks only | 20 | 20 | 0 |
| Mixed scope, 0046 /2 | 1 | 1 | 1 |
| Local only, 0044 /6 | 1 | 0 | 1 |
| **Total** | **22** | **21** | **2** |

The public report retains both private trial gaps. A separate local report
matched the same run, binary, report digest and gap records. Both trials
passed. Public checks alone covered the planned scope of 20 items. The
mixed item counts once among the 22. Follow the
[replay commands](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Proof/REPLAY.md) for the public checks and filtered control.
The private inputs stay local.

## Reproducibility and refusal controls

A second macOS run at [13eb3c9](https://github.com/0al-spec/SpecLink/blob/13eb3c9d50034fd058ce0a29d998adb46fbae66d/Experiments/ArchitectureBinding/Proof/REPLAY.md#L37-L40)
passed the same 44 selectors under a different run ID. The mapping and
the M6 and M7 aggregate summaries matched the first run byte for byte.
This revision supports SwiftBuild’s split Linux runner. Both runs here
used macOS.

An earlier macOS control at [9dd4d8d](https://github.com/0al-spec/SpecLink/blob/9dd4d8d2e9e4f34160ee2950c5e885bda46c1ec1/Tools/check-architecture-proof.py#L80-L114)
added a temporary test that threw `XCTSkip`. SwiftPM exited successfully
and xUnit omitted the skip. The verbose log recorded it, so the collector
refused to publish a report. An explicit failure also produced no report.
These isolated controls fall outside the 44-test count.

## [0030 · One criterion mapping](https://github.com/0al-spec/SpecLink/blob/bfcb21253948c80d921bc3ad1d8f713c8eefa8eb/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0030.yaml)

The [M8 mapping](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Proof/M8/mapping.json#L8) links `selected-report`
through `bind-selected-report` to `SPECLINK-SPEC-0047#/acceptance/1`.
Its operation is `M8.evaluate` and its report kind is `criterion_evaluation`.
All seven selectors, including `testPinnedExampleAndShareableFields`,
contributed to **one** `observed_pass` row in XCTest scope. This example
reuses an M8 observation and adds no item to the totals.

The [mapping controls](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Tools/test-architecture-mapping.py#L49)
rejected a missing revision, swapped or duplicate destinations, a compound
binding and a missing second claim. Selecting one obligation leaves the
others undecided. A human reviewer still assesses meaning and authority.

## Scenario matches

Each section gives the original node and full BDD prefix. The first column
shows the suffix, with a dash for the base scenario. N means the zero-based `/acceptance/N` in that
node. Each public selector starts with `ArchitectureBindingTests.`.
A method may support several scenarios or only part of one.

### [M5 · 0044 · Resolve a Swift declaration](https://github.com/0al-spec/SpecLink/blob/bfcb21253948c80d921bc3ad1d8f713c8eefa8eb/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0044.yaml)

`SPECLINK-MAP-0044` · [BindingTests](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/BindingTests.swift)

| BDD | N | XCTest method or local trial | Observation |
| --- | --- | --- | --- |
| — | 0 | `BindingTests/testAddressAndStaticReport` | Bare and qualified PlaneGate selectors identified the same element and Swift declaration. |
| `SELECTOR` | 1 | `BindingTests/testUniquenessBeforeFollowingProperties` | The bare name was ambiguous. The direct-child selector and #gate agreed. An absent name was missing. |
| `SOURCE` | 2 | `BindingTests/testLocalBindingsOnly` | Comments and strings yielded no local binding. Two declarations were ambiguous. Invalid Swift was rejected. |
| `STALE` | 3 | `BindingTests/testStaleInputs` | Changing HC, HCS or Swift bytes independently invalidated its pin. |
| `STATIC` | 4 | `BindingTests/testAddressAndStaticReport` | The encoded address, three digests, location and context matched. The Hypercode revision agreed with the lock. |
| `DUPLICATE` | 1 | `BindingTests/testUniquenessBeforeFollowingProperties` | Duplicate IDs produced HC3001 even for a unique name. |
| `OVERRIDE` | 5 | `BindingTests/testEffectiveCascadeAndNoFallback` | The qualified HCS rule supplied both winning properties. |
| `INCOMPLETE` | 5 | `BindingTests/testEffectiveCascadeAndNoFallback`<br>`BindingTests/testPathEscape` | Missing properties, a different file and path escape stopped binding. |
| `MARKERMAP` | 6 | Local selector trial | Three selectors found two elements sharing one declaration. The child differed from both parent addresses. |

### [M6 · 0045 · Measure one run](https://github.com/0al-spec/SpecLink/blob/bfcb21253948c80d921bc3ad1d8f713c8eefa8eb/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0045.yaml)

`SPECLINK-MEASURE-0045` · [ObservationTests](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/ObservationTests.swift) · [SummaryTests](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/SummaryTests.swift)

| BDD | N | XCTest method or local trial | Observation |
| --- | --- | --- | --- |
| `BINDING` | 0 | `ObservationTests/testReplayPreservesIdentityThroughEqualCounts`<br>`ObservationTests/testChangedMapStopsMeasurementWithOriginalPin`<br>`ObservationTests/testRefuseInconsistentInput` | Changing the element, editing the pinned map or supplying an invalid digest stopped measurement. |
| `DIRECT` | 1 | `ObservationTests/testDirectRequiresBothReferences` | A direct pair required both operation and invocation. A reconstruction rejected either reference. |
| `REPLAY` | 2 | `ObservationTests/testReplayPreservesIdentityThroughEqualCounts` | Equal counts hid A lost and D gained. Reconstructed loss was 1/3. |
| `MATCHES` | 2 | `ObservationTests/testDuplicateAndUnmatchedDoNotImplyBackground` | One duplicate and one unmatched point left coverage unchanged. Neither supplied a background label. |
| `BACKGROUND` | 3 | `ObservationTests/testOnlyExplicitLabelsCountEvenWhenMatchingIsWrong` | Only two input points were labelled. Removal was 1/2. |
| `GAPS` | 3 | `ObservationTests/testMissingAndEmptyBoundaries`<br>`SummaryTests/testObservationSummaryDistinguishesMissingAndEmpty`<br>`SummaryTests/testPartialOriginWithholdsUnobservedChangesAndRetainsCompleteCounts` | An absent exit left loss unknown. An observed empty exit lost 1/1. Complete observations remained available. |
| `LOCAL` | 4 | `SummaryTests/testObservationSummarySeparatesOriginsAndPoolsCaseLocalCounts`<br>`SummaryTests/testObservationSummaryDistinguishesMissingAndEmpty` | The aggregate separated direct from reconstructed cases and omitted local identifiers. |

### [M7 · 0046 · Compare a repeated baseline with a variant](https://github.com/0al-spec/SpecLink/blob/bfcb21253948c80d921bc3ad1d8f713c8eefa8eb/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0046.yaml)

`SPECLINK-COMPARE-0046` · [ComparisonTests](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/ComparisonTests.swift) · [SummaryTests](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/SummaryTests.swift)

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

In the local 1.25× replay of nine tuning cases, each boundary gained five
ends and lost none. ColorPlateaus also gained 48 points, including five
extra duplicates and 38 extra unmatched points. The replay does not establish
a device run, a better imported grid or fewer manual corrections.

### [M8 · 0047 · Evaluate a diagnostic criterion](https://github.com/0al-spec/SpecLink/blob/bfcb21253948c80d921bc3ad1d8f713c8eefa8eb/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0047.yaml)

`SPECLINK-POLICY-0047` · [EvaluationTests](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Tests/ArchitectureBindingTests/EvaluationTests.swift)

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

## Decisions still open

In isolated Supervisor runs, **0044** exceeded the five-item limit with
seven criteria and stopped at `split_required`. Grouping /0 with /6 and
/2 with /5 retained all nine scenarios and passed validation. Each grouped
item still needs both checks. A split could move selector resolution and
HCS rules into a child to keep the obligations separately addressable. The owner
must choose the structure before the affected pointers are remapped.

For **0030**, the proposed verification plan passed validation and reached
`review_pending`. The node stayed `outlined`. The owner can approve the
step to `specified` or request another refinement. A lifecycle change needs
a [fresh mapping review](https://github.com/0al-spec/SpecLink/blob/f9985f049fa05afd71e746c37082681e4d03d8ad/Experiments/ArchitectureBinding/Proof/README.md#refresh-after-a-reviewed-change) and replay. Preserve the original
`observed_pass` rows at their historical revision and addresses.
