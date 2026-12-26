# 0008 · From a Hypercode address to a quantitative criterion · M5–M8

[M5](../../specs/nodes/SPECLINK-SPEC-0044.yaml),
[M6](../../specs/nodes/SPECLINK-SPEC-0045.yaml),
[M7](../../specs/nodes/SPECLINK-SPEC-0046.yaml) and
[M8](../../specs/nodes/SPECLINK-SPEC-0047.yaml) are canonical at `outlined`.

Can a reviewer locate the Swift declaration behind MarkerMap’s PlaneGate using
only an existing Hypercode address within a pinned map? Later, can the reviewer
tell whether changing the filter removes background points while preserving
marked ends? These questions require different evidence.

The local SpecDraft sketch `speclink` at `b7e1a873d81647469827ad2cbe00149e`
records the naming suggestion (`architecture-name`), proposed sequence
(`m5-m8-proposal`) and request to start M5 (`m5-start`).
The [adoption record](../reviews/m5-adoption.md) traces the M5 decision and
the request to start M6. The [M6 record](../reviews/m6-adoption.md) traces
its adoption and the request to start M7.

The local SpecDraft sketch `speclink` at `b97b9697cc3640808ad183225d20d8ee`
records the division of work (`m8-roles-question` → `m8-roles-proposal` →
`m8-orchestration`). The request covers coordination and M8 preparation.

### Structure at adoption

The [M7 and M8 adoption record](../reviews/m7-m8-adoption.md) traces one
owner decision covering both specifications. [Product integration](../../specs/nodes/SPECLINK-SPEC-0029.yaml)
now has seven direct children on the [roadmap](../roadmap.md). Supervisor
reports `broad_hub_missing_cluster` on 0029. A separate preview grouped
0044–0047 under a new parent alongside 0030, 0039 and 0040. Both parents
then had four children and both triggered the same warning.

Keeping 0046 and 0047 under 0029 preserves the agreed structure. The
`depends_on` links already show the sequence without another level.
The warning remains visible. The Supervisor threshold and historical
draft preview stay unchanged.

## M5 · Which declaration does the map identify?

Use the node name if unique. For repeated names, let the caller narrow the
selection with a Hypercode selector. An existing explicit ID is usable when
present. There is no additional `stage_id` registry. An element reference
records what matched in this snapshot. It carries no promise across a rename,
move or map replacement.

For the pilot, pin the exact HC, HCS and Swift bytes with SHA-256. Use the
native Hypercode library to resolve those map inputs in a fixed context.
Select from the resolved tree. Report the resolution context and Hypercode
library version for replay.
Inspect the winning `source` and `symbol` values for the selected element.

**Required local MarkerMap trial.** Hash each input as read from disk, including
untracked files and local edits. Resolve `PlaneGate` and `DepthRegion > PlaneGate`
to the same element. Resolve `PlaneGate > Residual` to a distinct child. All
three addresses must locate the same `let residual` declaration. Keep the full
report with actual paths and digests local. Publish only the comparison outcomes.

| Synthetic control | Expected result |
| --- | --- |
| One PlaneGate under DepthRegion, one local `let residual` in the chosen file | `PlaneGate` and `DepthRegion > PlaneGate` locate the same element and declaration |
| Add another PlaneGate under a different parent and pin the new fixture | Bare name is ambiguous. The direct-child selector still works. An existing unique `#gate` also works |
| Repeat an explicit ID in the map | Hypercode rejects the map with HC3001 before name resolution |
| Override both properties with a direct-child HCS rule | Resolve the winning file and symbol even if the losing symbol also exists there |
| Remove the node, omit either effective property or name a source other than the pinned file | Identify the missing node, missing property or source mismatch and withhold the link without fallback |
| Leave the declaration text only in a string and comment, then try two real declarations in separate scopes | Missing declaration, then ambiguous declaration |
| Edit any pinned input while retaining its expected digest | Stale input. Resolve again only against a newly verified snapshot |

A parent and its child may legitimately share a Swift declaration. Neither
the declaration nor an event at that location can select one of those nodes
on its own. Keep the address with the result. As in [M1](../../specs/nodes/SPECLINK-SPEC-0025.yaml),
a static binding is possible without an entry hit. The pilot ends at the
declaration. A reviewer still has to assess whether it represents the intended
computation.

## M6 · What did one run observe?

Attach the M5 result to a run, case and observation boundary. Record build,
source revision and content digests, device and OS, configuration, tool version,
input and annotation digests, split and exclusions. Label a reconstruction
from saved points separately from a direct observation. For a direct hit,
retain the operation and invocation references. A reconstructed loss cannot
supply a missing event.

MarkerMap owns matching, units and metric definitions. For a synthetic case,
suppose the covered ends change from A, B, C to B, C, D. The count stays at
three. Record A as lost (1/3) and D as gained. Preserve the case-local sets for
replay and separate duplicates from unmatched points. Only explicit background
labels support a background-removal rate. Missing observations and a zero
denominator leave the corresponding rate unavailable, following the distinction
in [structural signals](../../specs/nodes/SPECLINK-SPEC-0032.yaml).

## M7 · Can two runs be compared?

First replay the baseline twice and require identical per-case sets for the
deterministic control. Then vary only the threshold used in the final PlaneGate
residual comparison. Reuse the same fitted plane, mode and input samples for
each case. Changing the shared tolerance `T` also affects fitting and invalidates
this single-variable experiment.

[M7](../../specs/nodes/SPECLINK-SPEC-0046.yaml) uses a single pinned
map and instrumented Swift executable so a source change or address migration
cannot confound the threshold change. Scale both asymmetric limits by 1 for
the two baseline runs and by 1.25 for the variant. This scale is an experimental
setting. The owner has set no acceptance threshold. A future comparison across
maps would need independent pins and a reviewed correspondence of addresses.

Use `relief` mode without fallback. The `plane` path bypasses the asymmetric
guard. The producer keeps complete inputs locally and captures the immediate
output just after the guard, before additional relief checks. The host checks
the declared mode and observation records. The producer remains responsible
for the capture location, completeness and absence of fallback.

Match cases, inputs, annotations, split, initialization, exclusions,
metric versions, matching procedure and execution context. List incompatible
fields and withhold comparison on any unexplained difference. A changed annotation digest is a negative control.

With the plane and samples fixed, widening both limits must preserve every
point that passed the baseline gate. Narrowing them cannot admit a previously
rejected point. Reject a violation even if coverage counts match. ColorPlateaus
can still lose ends when its inputs change. Run IDs and digests support replay
checks but cannot establish that an independent execution took place.

For each case, compare PlaneGate outputs across runs, then compare
ColorPlateaus outputs across runs. Use the same pre-gate input for both M6
measurements. An initially covered end missing from the baseline output and
present in the variant is recovered at that boundary. Reverse the two outputs
to find new losses. Count each end once per case. Report changes in total,
duplicate and unmatched point counts separately. Without background labels,
the number of unmatched points cannot establish a background-removal rate.

Adjacent boundaries within one run show attrition. They cannot establish
the effect of replacing the algorithm.

## M8 · Does the comparison meet an approved criterion?

[M8](../../specs/nodes/SPECLINK-SPEC-0047.yaml) asks the owner to
set two limits for **one** output, either PlaneGate or ColorPlateaus.
No product limits are proposed here.

1. **Before the runs**, an independent reviewer follows
   [0030](../../specs/nodes/SPECLINK-SPEC-0030.yaml). Check the source bytes
   of the FeaturePassport, plan and declaration. Verify the zero-based
   `/acceptance/N` pointer exists at the stated spec revision. Confirm who
   can approve the mapping and whether the operation, output and report
   measure that single obligation. The caller pins the reviewed target and
   versioned owner policy independently of the producer.
2. **After the runs**, check a separately pinned `RUN_LINK.json` linking
   the target, policy and raw experiment by digest. Each arm has a distinct
   runtime operation ID. Check the link for every case and both outputs.
   Replay M5–M7 from the original inputs and three runs. Require direct
   observations and match the target's address, build, context and scale.
   Require the exact held-out cases and their paired input and annotation
   digests. Check both kinds of digest against the declared tuning cohort.
   Changing a case name or declaring a split cannot establish independence.
   The caller vouches for the pins and the producer for capture completeness.
3. **Pool the counts** at the selected output. Count each end and each
   labelled point once per case. Sum numerators and denominators separately
   across cases. The repeat checks stability and contributes no counts.

| Required rate | Numerator | Denominator | Owner limit |
| --- | --- | --- | --- |
| New end loss | Ends covered by the baseline and absent from the variant | Ends covered by the baseline at this output | Maximum |
| Background removal | Labelled input background points absent from the variant | Explicitly labelled background points before PlaneGate | Minimum |

For the mapping, the host checks the shape and equality of the declared
fields, including the passport and plan digests, against the externally
pinned target. It relies on the review above for meaning and authority.
It does not independently resolve 0030 or implement the
[RFC 0245 proposal](https://github.com/0al-spec/SpecGraph/pull/971).

Recoveries never offset losses. Unmatched points cannot substitute for
background labels. An explicitly empty set contributes zero counts.
Missing labels in any case, a zero pooled denominator, a missing policy,
an unresolved target, tuning overlap or an incompatible comparison leaves
a gap. Report `withheld` with its reason even when one limit clearly fails.

For complete evidence, compare rational rates exactly. Return `met` when
both limits hold and `unmet` otherwise. A synthetic loss of 2/8 meets an
inclusive maximum of 1/4 and misses a strict one, regardless of how far
removal exceeds its minimum. The CLI rejects a stale M5 binding or malformed
experiment before issuing a policy result.

The result remains `provider_reported` with admission `not_evaluated`.
Keep the comparison separate from the policy result, test outcomes and
runtime observations. Share only aggregates with an optional domain-separated
aggregate reference. Keep raw captures, identifiers, paths and raw digests
of the policy, target, experiment and run link local.

### What would establish fewer corrections?

MarkerMap's debug import uses RGB and `relief.bounds`. After `CaseCrop`,
`CaseDetector` recomputes the grid. ColorPlateaus points are diagnostic.
A passing point criterion cannot establish product acceptance or fewer
manual corrections. That claim needs a separate comparison of the imported
grid and correction observations. A padding-only change or a thumbnail
comparison also needs its own contract outside M7.
