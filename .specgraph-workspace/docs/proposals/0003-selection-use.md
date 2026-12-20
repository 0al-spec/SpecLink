# 0003 · Check the application's use of a selection

Proposed for [SPECLINK-SPEC-0003](../drafts/SPECLINK-SPEC-0003.yaml), following [decision import](0002-observed-decision.md).

## Reproduction

One attempt produces candidate 0. A successful rule evaluation reports `first_available`. A copy of the final observation names candidate 1. Reading the rule alone returns the same decision for both journals. A consumer interested in the application's result needs to detect the contradiction.

## First profile

Add a read-only `spec-index --verify-selection` for one ordered route selection. The caller supplies the expected operation, artifact digest and rule, the ordered list of components and their implementation elements, and the final element. Take this plan from the application configuration independently of the observations. In this profile every planned attempt runs, including those after the first success.

Resolve the roles through the same FeaturePassport binding, criterion and reviewed scenario. Accept one complete trace with distinct events and invocations. Order it by the producer's sequence numbers. Recreate candidate references from the attempt outcomes and check the rule's entire input list. Compute the first route independently, compare the predicate and decision, then check the final reference, component and implementation element. If every attempt failed to find a route, require a no-match decision and a final result without any selection fields.

### Declared composition

The route profile checks the final element's FeaturePassport `uses` edges against the independent plan. It must declare one `evaluates` edge to the mapped decision and one `invokes` edge at every planned invocation order. A test element cannot stand in for an application role. These requirements belong to this profile. Other passport consumers can still use the optional relationships independently.

## Evidence boundary

Return the linked observations and digests only on agreement. Identify missing observations separately from invalid or contradictory ones. Preserve standalone decision import for partial journals. Consistency checks what the supplied provider reported at the application boundary. The report cannot authenticate the producer, establish causality, prove a later side effect or grant admission.
