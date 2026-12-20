# 0004 · Did the Supervisor prepare the work it selected?

Proposed experiment for [SPECLINK-SPEC-0004](../drafts/SPECLINK-SPEC-0004.yaml), following [selection use](0003-selection-use.md).

## Question

The selector picks the receipt task. Could the agent receive instructions to prepare a shipment even when both Supervisor headers name the receipt? Python and Swift share the Python prompt builder. Comparing the two outputs alone can miss the same mistake in both.

## Experiment

Use [SpecGraph at a7531de8](https://github.com/0al-spec/SpecGraph/tree/a7531de82c0fd30160fd0c08c6c3cb76497c21b1) and two synthetic, equally ranked nodes in a fresh workspace. The stable ID tie-break selects `SG-SPEC-9001` (receipt) before `SG-SPEC-9002` (shipment). Build `s4-preflight` from the pin and supply its SHA-256 separately. Use only untargeted dry runs.

1. Capture the state, snapshot, policy and Python and Swift selections. Observe the decision passed to the full dry run. Check the emitted prompt against the selected fixture's ID, title, goal and allowed path. Report the headers separately. Repeat with only the receipt's maturity raised to 0.10. The emitted task must switch to the shipment.
2. In a disposable process, substitute the shipment node at the shared renderer. Both selectors should still choose the receipt. Require the independent check to reject the shipment prompt even if both commands succeed and agree. Also substitute just the goal.
3. Change the receipt goal during rendering. Require the Supervisor to withhold the buffered output and reject a subsequent request pinned to the old state. Check that the ranking snapshot is unchanged while the full state changes.

## Decision boundary

The observation ends at the dry-run output. The experiment cannot establish that an agent received, executed or completed a task. Keep observations local, `provider_reported`, with `admission: not_evaluated`. Missing or ambiguous prompt data cannot count as agreement. A simulated substitution tests the observer and makes no claim that the pinned Supervisor has this defect.

The route verifier models ordered attempts and a first available route. This experiment has a graph choice, a document and a freshness check. Keep it outside that API. Before proposing a reusable profile, define a FeaturePassport binding from criterion to selector and renderer, a common invocation identity, and structured evidence for the emitted target and state. This experiment grants no such binding or canonical acceptance.

[Local replay and results](../../../Experiments/SupervisorPrompt/README.md)
