# 0002 · Read a selection decision from an existing operation

Proposed for [SPECLINK-SPEC-0002](../drafts/SPECLINK-SPEC-0002.yaml).

An instrumented rule factory can be called without applying the rule. A completed evaluation can also correctly report no match. Neither a code entry nor a successful observation by itself says which outcome the selector produced.

## Decision proposed

Add a read-only import of one operation's FeaturePassport observations. Recompute the catalog from the workspace, passport and Swift mapping. The caller supplies the expected operation ID, artifact digest and rule ID independently. The consumer never inserts a synthetic macro hit for an existing producer.

Check every supplied envelope against the exact passport, operation, source revision and artifact digest. Expect one event for the chosen probe and element. Match its contract reference, reviewed specification, scenario, source anchor and rule. Require an explicit successful evaluation with a rule match outcome and the producer's selection decision. Reject missing or ambiguous evidence. Preserve the observation digest and distinguish the locally computed catalog digest from producer data.

## Scope

This initial profile uses the allowlisted string attributes `rule_id`, `rule_match` and `selection_decision` together with specification and source coordinates. Consumers can inspect the producer's answer even when the rule reports `no_match`. Interpreting the selected value, proving first-match order, checking side effects and granting admission are separate tasks. Inputs are local and the observation remains untrusted. The importer checks consistency with supplied expectations and cannot establish the producer's authenticity or freshness on its own.
