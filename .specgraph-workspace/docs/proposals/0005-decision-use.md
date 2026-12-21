# 0005 · Follow a decision through its consumer to the observable result

Proposed for [SPECLINK-SPEC-0005](../drafts/SPECLINK-SPEC-0005.yaml). Builds on the [route check](0003-selection-use.md) and [Supervisor experiment](0004-supervisor-prompt-use.md).

## Implementation status

The [route run](../../../Tools/check-use.sh) exercises the [observation boundary](../../../Sources/SpecLinkRuntime/DecisionFlow.swift) and [shared trace checks](../../../Sources/SpecEvidence/DecisionTrace.swift). Its [observed_use plan](../../../Examples/Route/Observed/plan.json) pins a separate passport with an input probe. The legacy five events still support only output agreement. The new CLI checks the plan before loading observations and reports the first error.

The [isolated Supervisor experiment](../../../Experiments/SupervisorPrompt/README.md#проверка-через-featurepassport) uses the same trace checks in a test adapter. Eight operations cover the original choice, an edited goal, a changed ranking, restoration, two injected faults and two stale refusals. Built-in Supervisor instrumentation, collecting multiple findings and standalone distribution remain proposals.

## The question

A rule chose the coast. What did the application return? A selector chose a receipt. What instructions did the Supervisor prepare? A local report should name the criterion, decision, consumer, expected result, observed result and the first point at which the chain disagrees or runs out of evidence.

| Question | Route | Supervisor |
| --- | --- | --- |
| What fixes the expectation? | Ordered attempts in the application configuration | Pinned workspace, policy and selected task |
| What was decided? | First available candidate, derived as `candidate:1:route` | Receipt task `SG-SPEC-9001` |
| Who uses it? | `route-output` returns the route | `build_prompt` receives a bound node |
| What can we observe? | Final reference, component and element | ID, title, goal and allowed path in released stdout |
| What can still go wrong? | A different open route is returned | The ID is right but the instructions belong to another task |
| Where does observation end? | Reported return value | Released dry-run output, before agent execution |

## One contract, two scopes

A **FeaturePassport** declares the feature, criterion, implementation elements, their source anchors, bindings, relationships and permitted probes. **SpecLink** checks a particular operation against those declarations and a versioned rule for interpreting the observations. The application supplies domain inputs and an observer at its output boundary. SpecGraph can supply a pinned specification and orchestrate the run. A project can start with a local passport criterion alone.

```mermaid
flowchart LR
    P["FeaturePassport<br/>criterion and binding"] --> V["SpecLink verifier"]
    R["Independent plan<br/>and run inputs"] --> V
    D["Decision"] --> C["Consumer"] --> O["Observable result"]
    D -. event .-> V
    C -. optional input observation .-> V
    O -. output observation .-> V
    V --> H["Result, discrepancies<br/>and evidence gaps"]
```

Choose the question **before** collecting results.

- `output_agreement` asks whether the reported outcome matches the independently expected application of the decision. It needs the profile's inputs, a unique decision and a final observation from one operation. The consumer's input may remain unobserved.
- `observed_use` additionally requires observation of the actual value received at the consumer boundary, a reference to the specific decision event, and a linked terminal observation. The observer must inspect the released value independently of the decision. Never synthesize the input event from the decision or silently weaken a request to output agreement.

Both scopes compare observations. Even complete agreement can be produced by an application that recomputes the same value. Causal necessity, authentic provenance, later effects and human outcomes require separate evidence.

## Bind once, observe per operation

1. **Before the run**, validate the original passport bytes. Derive a small [route plan](../../../Design/DecisionUse/route-plan.json) or [prompt plan](../../../Design/DecisionUse/supervisor-plan.json) from an explicit selection of one criterion, binding, profile and scope. Resolve every role to a non-test element within that binding and every observation to its declared probe. Check the profile's required `uses` edges. Reject ambiguous roles, duplicate keys, invalid references and unsupported versions. The plans contain pointers into the passport. Descriptions, source coordinates and probe allowlists stay there.
2. **Pin the request independently** of the journal. Retain SHA-256 of the exact plan and passport bytes, the operation ID, expected delivery and source revision, profile-specific inputs and the requested source checks. Recompute any catalog from its pinned inputs. Verify a required SpecGraph contract against the exact workspace, node bytes, scenario and review state. Never infer a SpecGraph acceptance item from a passport criterion name. No automatic fallback to a local criterion when a requested external binding fails.
3. **At runtime**, correlate separate `feature_observation` events using the operation ID. Keep a unique event ID and idempotency key per event and an invocation ID per call. Repeated calls to the same element remain distinct. For these profiles require one decision per operation and unambiguous producer sequence numbers. New attempts at the operation get fresh IDs. Join by reference and sequence, never by file order or nearest timestamp.
4. **At verification**, run FeaturePassport's [observation evaluator](https://github.com/0al-spec/FeaturePassport/blob/d41deca2cd548d21a8599fd6532dac493697b10e/docs/contracts/runtime-observation-evaluation.md) on each event with the independently computed passport digest. Require `matched_untrusted`. Additionally check the exact element, probe, role, required attributes, source, delivery, operation and compatible runtime context. Reject mixed builds, crossed links, duplicate identities, unexpected events and contradictory ordering. An attribute allowlist alone cannot require an attribute or validate its meaning.
5. **Compare** the domain expectation, the decision, the received value when required and the observed output. The shared verifier owns identity, correlation and diagnostics. A profile owns the interpretation of inputs, cardinality, freshness, expected projection and equality. Unknown profiles are unsupported. An observation file cannot supply executable comparison logic.

A profile is a versioned verifier selected by the caller. The two plans are illustrative projections, separate from the current CLI request format. The existing FeaturePassport v1 schema can carry these declarations. SpecLink supplies the meaning of the profile-specific relationships and attributes.

The plan lists input **roles** once. The run request fixes their instances and order. Every populated role names its exact element and probe. A consumer without a probe is legal only for `output_agreement`. For `observed_use` a separate input probe is mandatory. If the passport cannot generate such a plan, identify the missing declaration before launch. If a valid plan lacks a corresponding event during replay, identify the missing event instead.

## Profiles and their limits

### Ordered routes

Keep [the passport](../../../Examples/Route/passport.json), [mapping](../../../Examples/Route/mapping.json), [request](../../../Examples/Route/Selection/request.json) and five events unchanged. Require `route-output` to declare one `evaluates` edge to the decision and one `invokes` edge per planned attempt, in zero-based order. All three calls use the same strategy. The event sequence is one-based and includes every planned attempt, the decision and the result. Rebuild the ordered references from the outcomes, check the rule input and derive the first available reference, component and element. A later available candidate fails even if it exists.

If all attempts report `no_path`, require `no_match`, `no_route` and a final `no_path` with no selected fields. This is a valid observed absence. A missing final event is an evidence gap. The existing journal can support `output_agreement` only. A stronger request needs a newly declared consumer probe and explicit links. It must not count the terminal event twice. This profile cannot establish that the input collection remained unchanged.

### Supervisor prompt

The [draft passport](../../../Design/DecisionUse/supervisor-passport.json) describes proposed instrumentation of [SpecGraph at a7531de8](https://github.com/0al-spec/SpecGraph/tree/a7531de82c0fd30160fd0c08c6c3cb76497c21b1). It uses a local criterion without asserting a reviewed SpecGraph contract. Require `render` to declare that it consumes `select`, and `publish` to declare that it consumes `render`. These profile-specific `consumes` edges describe data flow across calls and languages.

For example, a synthetic operation with three distinct invocations would carry these references. The rows omit digests for readability.

| Sequence | Event ID | Element | Observation attributes |
| --- | --- | --- | --- |
| 1 | `e1` | `select` | `selected_id=SG-SPEC-9001` |
| 2 | `e2` | `render` | `decision_event_id=e1`, `bound_id=SG-SPEC-9001` |
| 3 | `e3` | `publish` | `render_event_id=e2`, `disposition=emitted`, `exit_code=0` |

Require all allowlisted attributes of these three probes as strings. Use the same initial `state_sha256` in each row. Only the output also carries `final_state_sha256`. For this profile digests in attributes are lowercase SHA-256 hex strings. Sequence numbers, exit codes and byte counts are decimal strings. Resolve each reference to the required earlier event in the same operation. A valid ID from a different operation fails even when the selected node matches.

- The host correlates the Swift selection with its snapshot, full state, policy and binary digests. The expected delivery identifies the whole pinned run environment, including the Python source revision. The Swift binary digest alone identifies only the selector.
- At the actual renderer input, capture `bound_id` and `decision_event_id`. The output observer refers back with `render_event_id`. Verify both links within the operation. Compare the selected and received IDs. Resolve the expected document fields from the selected fixture in the **original** workspace state.
- The observer reads the final stdout stream after the freshness check. For `emitted`, require exit 0, unchanged state and one unambiguous document. Compare ID, title, complete goal and allowed path independently of both headers. Bind the checked bytes to the output event by length and SHA-256. Replaying the claim requires the exact bytes or a separately specified observation profile. A digest or echoed ID alone is insufficient.
- For a goal edit during rendering, require a changed full state, `disposition=stale_preview`, exit 2 and the length and digest of empty stdout. Reject any leaked header or prompt. An old-state request refused before selection has no decision to follow and belongs to a separate freshness check.

Use synthetic documents for replay. For real projects process sensitive text locally, retain allowlisted fields only and expose missing replay material explicitly. Avoid collecting raw prompts in telemetry.

The original summary from [experiment 0004](../../../Experiments/SupervisorPrompt/README.md) cannot be promoted to an `observed_use` report by assigning IDs afterwards. The optional `--capture-use` mode records new events at the validated Swift response, the actual renderer call and the final dry-run output. The test compares the released document with the original synthetic task. The Swift-only source resolver still cannot verify the Python anchors. They remain declarations.

## What the reader gets

Return the requested scope, profile and version, passport, criterion and binding IDs, request and plan digests, operation and delivery, ordered event references and digests, and field-level differences or missing roles. Show the last observed boundary. Preserve the distinction between a source declaration, a resolved symbol and a runtime event. When a contract is pinned, retain its provider, revision and scenario. Keep raw sensitive fields out of diagnostics.

| Result | Example | Allowed conclusion |
| --- | --- | --- |
| `consistent` | First available and final route are both coast | Agreement at the requested boundary only |
| `inconsistent` | Goal belongs to shipment, or stale bytes escaped | Name the violated field or link and its evidence |
| `missing_evidence` | No terminal event, consumer input or required output bytes | Name what to collect |
| `stale` | A changed state stopped publication with empty stdout | Refusal observed, no released task |
| `unsupported` | Required source resolver or profile unavailable | Name the unavailable check |

Reject malformed requests before assessment. Keep all applicable findings. A demonstrated contradiction takes priority over gaps. A stale refusal requires positive evidence of the full refusal path. Missing data cannot imply refusal. Any unmet required check precludes `consistent`. A test of the stale safeguard can pass while the operation remains `stale`.

Keep `provider_reported` and `admission: not_evaluated` for these observations. Passport matches, test results, delivery, receipts and admission are separate facts. Fresh operation IDs alone cannot authenticate the producer or prevent replay.

## Adoption and sequence

[Swift integration and distribution](../../../Design/DecisionUse/README.md) describes a small application dependency, an optional test surface and host tools. Preserve the route CLI during extraction. First replay the existing route fixture through shared checks, then introduce a real consumer observation and prove that a missing link fails. Exercise the same interfaces on the Supervisor. Validate the distribution in a clean external package before proposing a public release. No package rename, new repository, production instrumentation or admission policy is proposed for immediate activation.
