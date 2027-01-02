# M12 · How did a standard job return EXPRESS?

**express → standard → EXPRESS.** The priority rule chose express.
A template put standard in the print job, then overrode it during
rendering. The [application observer][app] saw standard at renderer
entry, before the override. The first mismatch was `consumer_input`.
Checking the returned mark alone would have missed the substitution.

This [0058][58] review uses the synchronous operation in
[0050][50] `/acceptance/2`, scenario `SPECLINK-GENERATION-0050-MASK`.
An independent local run at [`f18e210e`][revision] used Apple Swift 6.4
on macOS. All eight Developer tests passed separately.

## Follow the call

In `inspect.json`, `priority-service` resolves through `service-binding`
to the rule, consumer, mark and test key `DispatchSpec.priorityMark`.
The [test][test] `ParcelChecks.parity()` exercised seven cases in
three recording modes. Each of six runs had its own source snapshot,
xUnit result and 21 distinct case/mode pairs. Across 126 distinct
operations, 84 calls with recording enabled produced 228 unique event
references, including dropped inputs without codes. Every link stayed
within the same operation and call. Disabled recording emitted no events.

In `generated.links.json`, select `trial=masked`. Within one operation
and call, each `after` points to the preceding event. The decision
starts the chain. Substituting an equal return from another call
produced `broken_chain`.

| Mode | Recorded decision, input and output | What the journal supports |
| --- | --- | --- |
| `record` | 2 → 1 → 20 | The choice met the rule. Transfer was inconsistent at the renderer input. |
| `loseArgument` | 2 → dropped input → 20 | The drop retained its event identity without a value. The output linked to it. Transfer stayed `missing_evidence`. |
| `disabled` | No samples or projections | Choice stayed unknown and transfer lacked evidence. |

The application independently observed standard and returned EXPRESS in
all three cases. The journal never filled the gap from that return.

## Checks against 0058

Scenario names omit `SPECLINK-DX-0058-`.

| Criterion | Scenarios | Result |
| --- | --- | --- |
| `/acceptance/0` | `ADDRESS` | [Typed addresses][addresses] distinguish choice and input despite the shared `Service` type. Generation rejected 26 invalid inputs including stale sources, crossed roles, ambiguous bindings and an altered read capability. |
| `/acceptance/1` | `PORT` | The [SpecificationCore rule and binder][domain] used the same generated call in two distinct builds with local and simulated remote readers. Only the `@SpecObject` binder received `template.read`. Five compile controls rejected a missing reader, chooser access, renderer access, a write and swapped stage addresses. |
| `/acceptance/2` | `MASK` | The observed input exposed the substitution. A deliberately misleading projection failed the check with `untrusted_projection`. A changed return alone located the first mismatch at `output`. |
| `/acceptance/3` | `LOSS`, `REPEAT` | Generated and [explicit][explicit] clients agreed within each recording mode. Each read once. Refusal stopped before renderer entry. In two additional runs a faulty predicate chose standard for two priority pieces. With full recording both paths reported a wrong choice transferred consistently. |
| `/acceptance/4` | `REPEAT` | Regeneration reproduced the catalog, typed addresses and adapter byte for byte. The sixth run reproduced the findings without manual identifier transfer or model calls. |

Separately, [Ontology 0.12.0][ontology] accepted the [domain package][package]
with `ontologyc check` and `compile --target typescript`. A misspelled action
and an entity used as an action produced `relation.action.unresolved` and
`relation.action.wrong_kind` respectively. These checks concern declarations.

## What the author still does

The [setup helper][setup] started with three Dispatch files and no
candidate outputs. It reconstructed three role joins and four files
matching the reviewed passport, plan, mapping and selectors byte for
byte. None of the six new owner and read-port values equalled any of
34 existing identifiers, relation names or site values. This comparison
starts with the existing Dispatch passport and excludes its creation.

A separate count tracked 17 quoted identifiers. They appeared 45 times
in five reviewed inputs and zero times in authored Swift, including tests,
on both paths. The generated path required zero handwritten
`DecisionFlow.observe` calls. The explicit path required one.
Authored Swift totalled 325 and 352 lines respectively. Both used 46
generated lines for shared bindings. The generated adapter added 65.

The parcel profile still needs a maintained 185-line helper, five direct pins,
the plan and passport digest chain, and human review of joins, providers
and independent expectations. Initial actions, transfers, model calls
and tokens were unmeasured. Line counts cannot establish a speedup.
Another domain needs its own selection rules and review.

[Repeat the check][run] with the [driver][driver] and compare
`report.json` with the individual links files. This is a local SwiftPM
fixture with a trusted application observer. Its generated interface
cannot exclude global access or establish physical printing.
Findings remain `provider_reported` with `bdd_verdict` and `admission`
at `not_evaluated`.

[50]: ../../specs/nodes/SPECLINK-SPEC-0050.yaml
[58]: ../../specs/nodes/SPECLINK-SPEC-0058.yaml
[revision]: https://github.com/0al-spec/SpecLink/tree/f18e210e4a5ecc41052f9da02723bbc401eac044/Examples/ParcelProof
[run]: ../../../Examples/ParcelProof/README.md#run-and-inspect
[app]: ../../../Examples/ParcelProof/Sources/ParcelKit/Run.swift
[domain]: ../../../Examples/ParcelProof/Sources/ParcelKit/Label.swift
[test]: ../../../Examples/ParcelProof/Tests/ParcelChecks/LabelTests.swift
[explicit]: ../../../Examples/ParcelProof/Controls/Explicit.swift
[addresses]: ../../../Sources/ParcelProofGenerator/Proof.swift#L159-L182
[package]: ../../../Examples/ParcelProof/Ontology/package.yaml
[ontology]: https://github.com/0al-spec/Ontology/tree/0.12.0
[driver]: ../../../Tools/check-parcel-proof.py
[setup]: ../../../Tools/parcel_setup.py
