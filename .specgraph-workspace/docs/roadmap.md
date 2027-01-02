# SpecLink product roadmap

**[SwiftProof · M11–M16](proposals/0017-swiftproof-roadmap.md)** is the accepted roadmap. The [adoption record](reviews/m11-m16-adoption.md) traces six canonical nodes to their drafts. All six enter at `outlined` with `gate_state: none`.

**M11–M13 · How did a restart escape the argument test?** The player received 42 seconds, showed zero, then jumped to 42. The argument was correct. The first frame violated [0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml).

| Node | What to inspect | Run and review |
| --- | --- | --- |
| [M11 · Semantic Diff](../specs/nodes/SPECLINK-SPEC-0057.yaml) | Accepting any matching frame would hide the restart. A separate Swift example asks which position wins when the player remembers zero and the API returns 42. | [ResumePriority](../../Experiments/ResumePriority/README.md) · [Findings](reviews/m11-semantic-diff.md) |
| [M12 · Swift developer experience](../specs/nodes/SPECLINK-SPEC-0058.yaml) | The selector chose express and the label read `EXPRESS`. The renderer received standard. Inspect `consumer_input` before the template override. | [ParcelProof](../../Examples/ParcelProof/README.md) · [Findings](reviews/m12-parcel-proof.md) |
| [M13 · Generated Swift Testing cases](../specs/nodes/SPECLINK-SPEC-0059.yaml) | The generated `restart` case catches a model that accepts the later correction. Reversing the frame order gives a valid start. | [GeneratedPlayerTests](../../Experiments/GeneratedPlayerTests/README.md) · [Findings](reviews/m13-generated-player-tests.md) |

M13 uses M12's `SwiftProofBindings` to resolve the criterion and ordered step addresses in the pinned 0052 declaration. The M11 counterexample motivates the test. Its independent oracle comes from a [reviewed table](../../Experiments/GeneratedPlayerTests/review.json) fixed before execution. No playback journal supplies expected values. These projections stay local. M13 exercises a model.

**Planned work.** [M14 · FeaturePassport](../specs/nodes/SPECLINK-SPEC-0060.yaml) follows a release through rollback. [M15 · SpecSpace](../specs/nodes/SPECLINK-SPEC-0061.yaml) keeps the same criterion in view. [M16 · SwiftProof SDK](../specs/nodes/SPECLINK-SPEC-0062.yaml) asks another developer to reproduce the result. Open the [canonical graph in SpecSpace](../../Tools/README-roadmap.md) to see all six milestones with their parents.

## Canonical milestones and earlier trials

[0016](../specs/nodes/SPECLINK-SPEC-0016.yaml) is the root of the [canonical graph](../specs/nodes/). Each number abbreviates a SPECLINK-SPEC ID. The [adoption record](reviews/roadmap-adoption.md) traces the original 43 nodes to the approved structure at `76acd98`. At adoption, 42 nodes were `outlined` and [0025 · M1](../specs/nodes/SPECLINK-SPEC-0025.yaml) was `specified`.

**M1 · Author experience.** Follow 0016 → 0036 → 0024 → 0025. The [M1 trial](../../Examples/MacroTrial/README.md) compares three Swift declaration styles against one Route criterion in separate consumer builds. For each build, record the spec revision, passport binding, catalog digest, Swift symbol, test selection and result, operation ID and observed boundary. Use the four acceptance criteria in 0025 to evaluate the trial. The [macro design](../../Design/MacroRoadmap.md) explains the alternatives.

For [0026 · M2](../specs/nodes/SPECLINK-SPEC-0026.yaml), follow 0024 → 0038 → 0026 and try the [opt-in Host contract](../../README.md#m2-в-host). Compare an unknown road, a valid `noPath` and a rejected result. The [pilot approval](reviews/m2-route-contracts.md) records the three checks and their limits.

The [M1 and M2 lifecycle record](reviews/m1-m2-lifecycle.md) traces both nodes from `specified` through `linked` to `reviewed`, each with a final `gate_state` of `none`. M2 depends on M1 for work order. M1 refines 0024 and M2 refines 0038.

For [0027 · M3](../specs/nodes/SPECLINK-SPEC-0027.yaml), compare the generated adapter with `DecisionFlow.observe` in the [Route observation trial](../../Examples/RouteObservation/README.md). In the `masked` case, the consumer receives `valley` even though the decision and return both say `coast`.

For [0028 · M4](../specs/nodes/SPECLINK-SPEC-0028.yaml), compare `adapter` and `restored` in the [Route effects pilot](../../Examples/RouteEffects/README.md). Both return `coast`. Only the test witness sees both writes in `restored`. The [M3 and M4 lifecycle record](reviews/m3-m4-lifecycle.md) covers five criteria. Both nodes reached `reviewed` with `gate_state: none`. Admission remains `not_evaluated`.

Follow 0016 → 0029 → [0044 · M5](../specs/nodes/SPECLINK-SPEC-0044.yaml) to locate PlaneGate in a pinned MarkerMap snapshot. The [M5 adoption record](reviews/m5-adoption.md) brought the graph to 44 nodes. After the split, [0048](../specs/nodes/SPECLINK-SPEC-0048.yaml) resolves the selector and effective HCS properties. Its parent 0044 uses that result to check the Swift declaration and pinned snapshot. Two elements can share the same Swift declaration. Keep the selected address when attaching measurements.

The [M6 adoption record](reviews/m6-adoption.md) brought the graph to 45 nodes. [0045 · M6](../specs/nodes/SPECLINK-SPEC-0045.yaml) uses 0044 to compare marked ends before and after PlaneGate in one run. A reconstruction from saved points cannot establish a direct hit.

The [M7 and M8 adoption record](reviews/m7-m8-adoption.md) brought the graph to 47 nodes. Both specifications entered at `outlined` under 0029. MarkerMap thresholds and product acceptance remain open.

[0046 · M7](../specs/nodes/SPECLINK-SPEC-0046.yaml) compares a repeated baseline with a change to the final PlaneGate limits. Inspect recovered ends and extra points at PlaneGate and again after ColorPlateaus.

[0047 · M8](../specs/nodes/SPECLINK-SPEC-0047.yaml) combines that replay with [0030](../specs/nodes/SPECLINK-SPEC-0030.yaml) to evaluate one reviewed obligation. At one selected output, check both new end loss and labelled background removal on a held-out cohort. Without an owner policy or complete evidence the verdict stays open. [Proposal 0008](proposals/0008-architecture-and-measurements.md) explains why these measurements cannot establish fewer user corrections.

The [M5–M8 review](reviews/m5-m8-lifecycle.md) records [18 Supervisor transitions](reviews/m5-m8-lifecycle.md#lifecycle-transitions) to `reviewed` for 0030 and 0044–0048. The [replay at 9a09264](https://github.com/0al-spec/SpecLink/blob/9a09264e219267f8e4662174483c86c50275bd7c/Experiments/ArchitectureBinding/Proof/REPLAY.md) used the [revised M5 addresses](reviews/m5-m8-lifecycle.md#owner-decision-and-m5-pointer-changes) at `e6f4550`. All 44 XCTest methods passed. Two separate local trials covered the remaining gaps. Admission stays `not_evaluated`.

**M9 · Async Decision Delivery.** The queue accepted the message. Did the intended receiver apply that decision? Follow 0016 → 0035 → 0017 → [0005](../specs/nodes/SPECLINK-SPEC-0005.yaml) → [0049](../specs/nodes/SPECLINK-SPEC-0049.yaml). Compare the [two substitutions](proposals/0009-async-decision-delivery.md#what-changed-despite-the-same-final-phase) that leave the send result and final phase unchanged. Check the value at send, read and handler entry, then look for the receiver’s linked write.

The [M9 lifecycle record](reviews/m9-lifecycle.md) follows 0049 from [adoption](reviews/m9-adoption.md) to `reviewed` with `gate_state: none`. All five criteria have evidence. In the masked example a successful send and the expected final phase hid a substitution at handler entry. The [BuildHunter trial](reviews/m9-lifecycle.md#reading-the-results) exercised 64 operations. Admission remains `not_evaluated`.

The fourth direct child of 0005 still triggers `refinement_fan_out_pressure`. [Proposal 0009](proposals/0009-async-decision-delivery.md#structure-at-adoption) explains why 0049 refines 0005 directly.

**M10 · Generated dependencies and DecisionFlow.** Follow 0016 → 0035 → 0007 → 0011 → [0013](../specs/nodes/SPECLINK-SPEC-0013.yaml) → [0050](../specs/nodes/SPECLINK-SPEC-0050.yaml). Can only the binding object supply a template reader to a helper? Compare two valid choices, a wrong choice passed faithfully, a masked argument change and a wrong return.

The [M10 adoption record](reviews/m10-adoption.md) confirms [Executable Intent — From Intent to Outcome](proposals/0010-executable-intent.md) as the architectural direction for SpecLink. The first synchronous operation enters the graph at `outlined` with `gate_state: none`. All five criteria and fifteen scenarios retain their [draft](drafts/0010/SPECLINK-SPEC-0050.yaml) order. Implementation evidence and admission remain separate decisions.

**SpecificationTrace · Follow the result a consumer received.** Follow 0016 → 0029 → 0039 → [0051](../specs/nodes/SPECLINK-SPEC-0051.yaml). [Proposal 0011](proposals/0011-specification-trace.md) connects the actual rule evaluation to the selected value and then to each consumer call. Swap two equal selections to check the origin of each one. The [adoption record](reviews/specification-trace-adoption.md) preserves the five criteria and fifteen scenarios at `outlined`. Optional diagnostics can be missing independently of the journal and its findings.

**Player.resume() · Which frame appeared first?** Follow 0016 → 0029 → [0030](../specs/nodes/SPECLINK-SPEC-0030.yaml) → [0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml). In the [two-build pilot](reviews/player-resume-pilot.md), both builds received 42 seconds. B showed zero before reaching 42. The [adoption record](reviews/player-resume-adoption.md) traces [proposal 0012](proposals/0012-player-resume.md) to 0052. The node enters at `outlined` with all five criteria and twelve scenarios intact. The original pilot remains bound to the draft. A [fresh comparison of Swift and Python](reviews/player-resume-outcome.md) uses canonical 0052. The [first generation experiment](reviews/spec-object-outcome.md) used a passport binding and `@SpecObject` to check the first effect in two models.

**Admit · Can a caller skip the check?** [Proposal 0013](proposals/0013-automatic-admit.md) and [draft 0053](drafts/0013/SPECLINK-SPEC-0053.yaml) describe a local turnstile experiment where an ordinary Swift call returns the first latch verdict and the command receipt separately. The [public client report](reviews/automatic-admit.md) shows which bypasses the compiler and symbol graph checks detected.

**Generated calls · What changes for another domain?** [Proposal 0014](proposals/0014-generic-outcome.md) and [draft 0054](drafts/0014/SPECLINK-SPEC-0054.yaml) connect the [gate and player calls](../../Experiments/OutcomeGeneration/README.md) to the same generator. The [experiment report](reviews/generic-outcome.md) compares the first frames and a third operation with a non-Boolean reply.

**Semantic Diff · Did the viewer get a better start?** [Proposal 0016](proposals/0016-semantic-diff.md) and [draft 0056](drafts/0016/SPECLINK-SPEC-0056.yaml) compare two readings of one playback. The [design check](reviews/semantic-diff.md) follows the first frame through the scenario map and separates a weaker rule from an improvement to the player.

## Choose a branch

| Branch | Where to go | First review |
| --- | --- | --- |
| [0035 · Verify a decision](../specs/nodes/SPECLINK-SPEC-0035.yaml) | [0017 · Foundations](../specs/nodes/SPECLINK-SPEC-0017.yaml) covers the [pilots](reviews/0007-core-mvp/inventory.md). Its sibling [0007 · Core MVP](../specs/nodes/SPECLINK-SPEC-0007.yaml) preserves the [historical review](reviews/0007-core-mvp/review.md). | Follow 0017 → 0005 → 0042. Hold the output constant. Substitute the consumer input, then omit its observation. Expect a contradiction in the first case and a gap in the second. |
| [0036 · Develop in Swift](../specs/nodes/SPECLINK-SPEC-0036.yaml) | [0043](../specs/nodes/SPECLINK-SPEC-0043.yaml) starts with one local return. [0018 · Elegant Objects](../specs/nodes/SPECLINK-SPEC-0018.yaml) groups fourteen design findings. [0024 · Swift macros](../specs/nodes/SPECLINK-SPEC-0024.yaml) covers [M1–M4](../../Design/MacroRoadmap.md). | For authoring, open 0024 → 0025. For Route, follow 0018 → 0037 → [0019](../specs/nodes/SPECLINK-SPEC-0019.yaml) and compare a missing attempt before and after the first match. |
| [0029 · Product integration](../specs/nodes/SPECLINK-SPEC-0029.yaml) | [0030](../specs/nodes/SPECLINK-SPEC-0030.yaml) maps criteria. [0048](../specs/nodes/SPECLINK-SPEC-0048.yaml) resolves a Hypercode selector and its HCS properties. [0044](../specs/nodes/SPECLINK-SPEC-0044.yaml) binds that address to Swift. [0045](../specs/nodes/SPECLINK-SPEC-0045.yaml) attaches observations to that address. [0046](../specs/nodes/SPECLINK-SPEC-0046.yaml) compares runs. [0047](../specs/nodes/SPECLINK-SPEC-0047.yaml) applies a policy to one mapped criterion. [0039](../specs/nodes/SPECLINK-SPEC-0039.yaml) groups inspection tools. [0040](../specs/nodes/SPECLINK-SPEC-0040.yaml) covers trust and distribution. | Verify a versioned mapping at 0030 before comparing it with a structural signal at 0039 → 0032. Neither grants admission. |

In SpecSpace, explore the tree from parent to child. In YAML, the child lists its parent in `refines`. Use `depends_on` to order trials. [0002](../specs/nodes/SPECLINK-SPEC-0002.yaml) needs the catalog from 0001 to identify a reported decision. Route at 0003 needs that decision to compare ordered attempts with the return. A `relates_to` link supplies context only. [0006](../specs/nodes/SPECLINK-SPEC-0006.yaml) can correlate optional diagnostics with 0005 without making telemetry a prerequisite.

In the [decision-use proposal](proposals/0005-decision-use.md), `output_agreement` can hold even when the consumer received the wrong value. For `observed_use`, link the decision to a separately observed consumer input and that input to the terminal observation in the same operation. A matching return cannot fill a missing link. Results remain `provider_reported` with admission `not_evaluated`.

## Reading progress

| Question | Source to consult |
| --- | --- |
| What does the product require today? | Each [canonical YAML node](../specs/nodes/) owns its `status`, `gate_state`, edges, acceptance criteria and scenarios. `specified` describes the contract. It makes no claim about passing tests. |
| What does the M2 trial pin? | The [draft passport](../../Examples/RouteContracts/passport.json) pins the exact node status and the SHA-256 digests of the node and mapping. The [trial](../../README.md#m2-в-host) accepts `specified`, `linked` or `reviewed` with `gate_state: none`. A reviewed node leaves the passport in draft and admission `not_evaluated`. |
| What ran? | Inspect the source revision, build, test results and operation records from the run in question. A static binding alone establishes neither a test outcome nor a runtime hit. |
| What did the earlier Core review exercise? | The [pinned review](reviews/0007-core-mvp/review.md) covers 38 criteria across drafts 0007–0015 at `1c8a745f`. Only the historical draft preview adds review fractions to titles. The root 0007 summarizes the subtree and each descendant counts its own exercised criteria. |
| Has evidence been admitted? | Consult the admission decision for the specific evidence. Graph adoption and both preview modes leave admission `not_evaluated`. |

The [Core review](reviews/0007-core-mvp/review.md) leaves two questions open. Should `0008#/acceptance/1` require a stale refusal only for profiles that can issue one? Route can legitimately return no path. Can another operator independently replay the retained capture for `0015#/acceptance/3`?

Further integration and release decisions remain open. [RFC 0245](https://github.com/0al-spec/SpecGraph/pull/971), [RFC 0244](https://github.com/0al-spec/SpecGraph/pull/970) and [SpecSpace #468](https://github.com/0al-spec/SpecSpace/pull/468) are design dependencies. The [telemetry proposal](proposals/0006-speclink-opentelemetry.md) is optional.

## Local preview

The default preview reads the canonical graph. Point `sg` to a trusted SpecGraph checkout with its Python environment and `ss` to a prepared SpecSpace checkout. Use absolute paths. The instructions target SpecGraph `a7531de8` and SpecSpace `11ba73c0` with scenario support. From the SpecLink root, choose a fresh destination outside the workspace and keep the API on loopback with separate writable storage.

```sh
py="$sg/.venv/bin/python"
out="$(mktemp -d)"
"$py" -B Tools/preview-roadmap.py "$sg" "$out/roadmap" &&
mkdir "$out/dialogs" &&
"$py" -B "$ss/viewer/server.py" --host 127.0.0.1 --port 8001 \
  --dialog-dir "$out/dialogs" --specspace-state-dir "$out/state" \
  --spec-dir "$out/roadmap/specs/nodes" --runs-dir "$out/roadmap/runs"
```

In a second terminal run `cd "$ss/graphspace" && SPECSPACE_API_PORT=8001 npm run dev -- --host 127.0.0.1 --port 5175` with the same SpecSpace checkout. Open [SpecSpace](http://127.0.0.1:5175/).

1. Choose **All** in the gap filters, **Dagre** for layout, **Core** for edges and **Curve** for routing. Use **Expand all** if any branches are already collapsed.
2. Leave 0016 expanded. Click **−** on 0035, 0036 and 0029, then fit the view. The four visible cards give the overview. Collapsing follows refinement only.
3. Click **+** on 0036. Follow 0024 → [0025 · M1](../specs/nodes/SPECLINK-SPEC-0025.yaml). Select 0025 and scroll past **Acceptance** to **Scenarios** in the inspector. Under **SpecGraph BDD**, compare the filtered test with the static binding.
4. For M1, use separate builds of one Route criterion. With an active sink, expect no entry for `@Implements` and one per call for `@SpecScope` or the `@SpecObject` operation. Filter the bound test and check that the binding survives without a result. Try a different catalog with the same numeric site and expect rejection.

Expand both endpoints before comparing edge presets. **Core** shows refinements, **Main** shows dependencies, **Links** shows all except `relates_to` and **All** includes those contextual links. Selected edges, edges touching the selected node and broken edges remain visible across presets. Click empty canvas space to clear the selection before comparing presets.

The builder copies canonical node bytes unchanged. In `roadmap.json`, `canonical: true` identifies the source and each node's `sha256` matches its `preview_sha256`. The [`--m11-m16` option](../../Tools/README-roadmap.md) checks the six adopted milestones against their original drafts before producing the same canonical view. Scenario projections use the exact preview bytes. Input paths refer to the original workspace. Regenerate in a fresh directory after changes and point the API at it. The running server displays a snapshot.

The planning index describes the selected subtree in isolation. It has no implementation baseline. Work rows do not count completed or outstanding changes in the Swift source. Activity and proposal trace records cover this isolated workspace only. The SpecSpace Gaps view also counts raw inputs and missing execution history. No application credentials, production telemetry or public endpoint are needed.

### Historical draft preview

For the earlier projection, use a full clone containing the pinned Core revision. Run `"$py" -B Tools/preview-roadmap.py --draft "$sg" "$out/draft-roadmap"` with a fresh destination outside the workspace. In the server command above, point both `--spec-dir` and `--runs-dir` at the corresponding directories under `$out/draft-roadmap`. Use separate dialogs and state directories.

This mode reads [drafts](drafts/), applies the [preview layout](roadmap.yaml) to seven earlier roots and verifies the Core inventory. The inspector names the review revision and open zero-based pointers. Keep these historical display titles and counts out of the canonical nodes. Neither preview writes to the source graph.

## Structural checks

Run `"$py" -B Tools/test-roadmap.py "$sg"` for the default, `--m11-m16` and `--draft` modes and their negative controls. Use a full clone containing the pinned Core revision. From the generated workspace run `"$py" -B "$sg/tools/supervisor.py" --target-spec SPECLINK-SPEC-0016 --observe-graph-health --output-mode full`. Repeat for a child to inspect local findings. The root alone does not summarize all child warnings.

## Criterion review · 19 → 19

The three original drafts at `1c8a745f5b458bc3e42700f8c501a0d7abfc9958` are byte-identical to their counterparts at `9038908`. Each index below is zero-based. For example, `0003#/acceptance/4` maps to `0042#/acceptance/0`. Ranges are inclusive and preserve order.

| Pinned draft and index | Canonical node and index | Scope and purpose |
| --- | --- | --- |
| [0001](https://github.com/0al-spec/SpecLink/blob/1c8a745f5b458bc3e42700f8c501a0d7abfc9958/.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0001.yaml) · 0–3 | [0001](../specs/nodes/SPECLINK-SPEC-0001.yaml) · 0–3 | Keep catalog generation, rejection of foreign inputs and Swift binding checks together. |
| [0001](https://github.com/0al-spec/SpecLink/blob/1c8a745f5b458bc3e42700f8c501a0d7abfc9958/.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0001.yaml) · 4–5 | [0041](../specs/nodes/SPECLINK-SPEC-0041.yaml) · 0–1 | Under 0001, check test obligations, fixture dependencies and xUnit results independently of runtime agreement. |
| [0003](https://github.com/0al-spec/SpecLink/blob/1c8a745f5b458bc3e42700f8c501a0d7abfc9958/.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0003.yaml) · 0–3 | [0003](../specs/nodes/SPECLINK-SPEC-0003.yaml) · 0–3 | Keep Route's plan, ordered selection and complete no-path case together. |
| [0003](https://github.com/0al-spec/SpecLink/blob/1c8a745f5b458bc3e42700f8c501a0d7abfc9958/.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0003.yaml) · 4–5 | [0042](../specs/nodes/SPECLINK-SPEC-0042.yaml) · 0–1 | Under 0005, distinguish a gap from a contradiction and retain Route event identities and digests. |
| [0005](https://github.com/0al-spec/SpecLink/blob/1c8a745f5b458bc3e42700f8c501a0d7abfc9958/.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0005.yaml) · 0–4 | [0005](../specs/nodes/SPECLINK-SPEC-0005.yaml) · 0–4 | Keep scope, event links and the Route and Supervisor comparisons together. |
| [0005](https://github.com/0al-spec/SpecLink/blob/1c8a745f5b458bc3e42700f8c501a0d7abfc9958/.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0005.yaml) · 5 | [0042](../specs/nodes/SPECLINK-SPEC-0042.yaml) · 2 | Use the same report to expose unsupported checks and limit claims in both profiles. |
| [0005](https://github.com/0al-spec/SpecLink/blob/1c8a745f5b458bc3e42700f8c501a0d7abfc9958/.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0005.yaml) · 6 | [0043](../specs/nodes/SPECLINK-SPEC-0043.yaml) · 0 | Under 0036, try the first local Swift client independently of the historical Core installation trial. |

Thirteen criteria keep their pointers and six move. All 13 original BDD scenarios keep their draft, index and ID. New scenarios and the additional missing-contract check at `0043#/acceptance/1` fall outside the 19. The map transfers no evidence. Keep historical citations at their pinned revision and review each current reference against its new target. The split leaves 0007–0015 and their review counts unchanged.

For [0019](../specs/nodes/SPECLINK-SPEC-0019.yaml), a later gap preserves a known first match in diagnostic replay while strict verification still needs the complete trace. A missing prefix leaves the choice unresolved. Similarly, [M4](../specs/nodes/SPECLINK-SPEC-0028.yaml) distinguishes an observed forbidden write from an adapter outside the analysis boundary. A correct route alone settles neither question.

**Open trial.** [0042](../specs/nodes/SPECLINK-SPEC-0042.yaml) proposes `SPECLINK-REPORT-003` for a caller who explicitly requires Python source verification. Without that requirement, the [Supervisor fixture](../../Tests/SpecLinkTests/SupervisorPromptTests.swift#L11) allows `unsupported_language` alongside `consistent`. [UseReport](../../Sources/SpecEvidence/UseReport.swift#L153) derives status from findings and records source resolution separately. In a future replay with the same matching prompt and a Swift-only resolver, does requiring the Python check produce a finding that prevents a `consistent` verdict?
