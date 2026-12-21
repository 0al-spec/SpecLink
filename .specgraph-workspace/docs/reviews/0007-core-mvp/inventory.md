# SpecLink capability inventory · 21 December 2026

[Core MVP proposal](../../proposals/0007-core-mvp.md) · [Draft root](../../drafts/SPECLINK-SPEC-0007.yaml) · [Replay instructions](replay.md)

**Historical baseline at [7cb23c3](https://github.com/0al-spec/SpecLink/tree/7cb23c31ad0f95db86bb60ac704383939e743712).**
For the results after the six steps, see the [criterion review](review.md).
The limitations and counts below describe the starting point.

**A local route can expose a wrong handoff even when the result is right.**
A second profile observes the released Supervisor prompt inside a test adapter.
An external developer cannot yet install that same capability as a single
SwiftPM runtime product. No product readiness or evidence admission follows
from either pilot.

## Basis and original intent

The original SpecLink 0.2 package linked specifications, code and tests through
annotations and SpecificationCore. Its `RouteSelector` could read roads through
a generated port. The returned candidate and the argument of the code using it
became separate review questions. The owner also asked for a small, reusable
Swift dependency. [Proposal 0007](../../proposals/0007-core-mvp.md#source-and-authority)
records the relevant SpecDraft references.

| Input | Inspected revision |
| --- | --- |
| Original supplied `SpecLink-Objects.zip` | SHA-256 `83318e84f047f36b0741a1a109401a1e683866ca90958b466938b5645215515f`. The archive stays private. Its [integration API sketch](../../../../Design/IntegrationAPI.swift) still matches byte for byte. |
| Code, fixtures, proposals 0001–0005 | [SpecLink 7cb23c3](https://github.com/0al-spec/SpecLink/tree/7cb23c31ad0f95db86bb60ac704383939e743712) after PR #7 |
| Optional telemetry proposal and six scenarios | [PR #8, aaee748](https://github.com/0al-spec/SpecLink/tree/aaee748667184d3a583da91441529db9282bbc1d/.specgraph-workspace/docs), inspected separately from the implementation |
| Product workspace, BDD reader and Supervisor pilot | [SpecGraph a7531de8](https://github.com/0al-spec/SpecGraph/tree/a7531de82c0fd30160fd0c08c6c3cb76497c21b1), product governance, core locked |
| Fresh local checks | macOS arm64, Apple Swift 6.4. The isolated Supervisor used an existing pinned `s4-preflight` binary with SHA-256 `07c31be0373ee439a408e760076c881a463255613b6c42e33633b0b065acabe2`. |

## Six proposals against the implementation

Scenario numbers refer to the linked source drafts. The 24 scenarios describe
expectations. The observations below are bounded checks, not a claim that 24
independent executable tests passed.

| Proposal and source scenarios | What the code and controls establish | Remaining work |
| --- | --- | --- |
| [0001 · Pinned catalog](../../proposals/0001-pinned-catalog.md) · [CATALOG 001–002](../../drafts/SPECLINK-SPEC-0001.yaml) | [Projection](../../../../Sources/SpecEvidence/CatalogProjection.swift) checks the selected workspace, reviewed node bytes, scenario and passport. [Injection controls](../../../../Tools/check-injection.sh) compile the read port and reject undeclared access. | [Core 4](../../drafts/SPECLINK-SPEC-0013.yaml) needs client-owned targets and consistent capability declarations. Generated ports do not sandbox global APIs. |
| [0002 · Reported decision](../../proposals/0002-observed-decision.md) · [DECISION 001–002](../../drafts/SPECLINK-SPEC-0002.yaml) | [Decision tests](../../../../Tests/SpecLinkTests/DecisionTests.swift) distinguish a successful evaluation with no match from a missing or ambiguous decision. The local import retains the operation, rule and passport identity. | A rule entry cannot establish the consumer's input. Keep the decision-only scope in [Core 1](../../drafts/SPECLINK-SPEC-0009.yaml). |
| [0003 · Ordered selection](../../proposals/0003-selection-use.md) · [SELECTION 001–004](../../drafts/SPECLINK-SPEC-0003.yaml) | [Route replay](../../../../Sources/SpecEvidence/SelectionUse.swift) reconstructs the first open candidate. A later open candidate, a missing result and an explicit no-route return have different outcomes. | [Core 2](../../drafts/SPECLINK-SPEC-0010.yaml) must preserve the weaker output-only contract alongside the stronger handoff check. |
| [0004 · Prompt experiment](../../proposals/0004-supervisor-prompt-use.md) · [PROMPT 001–003](../../drafts/SPECLINK-SPEC-0004.yaml) | [Isolated capture](../../../../Experiments/SupervisorPrompt/README.md) exposed a substituted node and a wrong goal under the correct ID. Both changes during rendering withheld the prompt. | [Core 2](../../drafts/SPECLINK-SPEC-0010.yaml) needs the profile outside [test code](https://github.com/0al-spec/SpecLink/blob/7cb23c31ad0f95db86bb60ac704383939e743712/Tests/SpecLinkTests/PromptReplay.swift). Python anchors remain declarations. The check stops before agent execution. |
| [0005 · Decision use](../../proposals/0005-decision-use.md) · [USE 001–007](../../drafts/SPECLINK-SPEC-0005.yaml) | [Shared checks](../../../../Sources/SpecEvidence/DecisionTrace.swift) link distinct events. Route controls cover substitution, partial journals and absence (001–003), the Supervisor covers document and refusal boundaries (004–005), crossed references fail (006). A clean install fails (007). | [Core 1](../../drafts/SPECLINK-SPEC-0009.yaml) needs structured multiple findings. [Core 3](../../drafts/SPECLINK-SPEC-0012.yaml) needs async decision flow. [Core 5](../../drafts/SPECLINK-SPEC-0014.yaml) owns installation. [Core 6](../../drafts/SPECLINK-SPEC-0015.yaml) tests reuse. |
| [0006 · OpenTelemetry](https://github.com/0al-spec/SpecLink/blob/aaee748667184d3a583da91441529db9282bbc1d/.specgraph-workspace/docs/proposals/0006-speclink-opentelemetry.md) · [OTEL 001–006](https://github.com/0al-spec/SpecLink/blob/aaee748667184d3a583da91441529db9282bbc1d/.specgraph-workspace/docs/drafts/SPECLINK-SPEC-0006.yaml) | Design only. `CoreTracing` enables SpecificationCore diagnostics. The baseline has no SpecLink OpenTelemetry exporter. | Retain the optional hand-off. No trace, collector, drop count or sampling coverage was verified. |

### Two findings in one operation

The six-event Route profile selected `coast`. The [control](../../../../Tools/check-use.sh)
changes only the recorded consumer component to `valley`. The corresponding
[call-boundary test](../../../../Tests/SpecLinkTests/DecisionFlowTests.swift)
also exercises a real substituted argument hidden by the correct return.

| Run | CLI result on the baseline | Interpretation |
| --- | --- | --- |
| Complete operation, including permuted file order | Exit 0, identical JSON | Agreement through the reported return |
| Substituted consumer only | Exit 1, expected coast, got valley at `demo.route.input` | Proven input mismatch within the supplied events |
| Missing consumer only | Exit 2, missing sequence 5 | Missing handoff |
| All attempts closed, explicit no-path result | Exit 0, `no_match`, `no_route`, `no_path` | Observed absence |
| Remove the no-path result | Exit 2, missing sequence 6 | Missing output |
| Substitute consumer **and** omit return | Exit 2, only missing sequence 6 | The still-observable mismatch disappears from the answer |

The [CLI](../../../../Sources/SpecIndex/SpecIndex.swift) sends these failures
to stderr with empty stdout. Today the verifier stops on its first error.
The last row is a regression target for `SPECLINK-MVP-MIXED`.
A missing or foreign identity must still prevent comparisons that depend on it.

For USE-002 the five-event legacy journal supports output agreement with
its own pins. Passing the old request to the stronger mode fails the delivery
check. Passing its old envelopes with the new request fails passport matching.
Only removing event 5 from the correctly pinned six-event operation isolates
the missing-input case. Keep these diagnoses separate.

### Installation and observation

The empty Git client selected only `SpecLink`. SwiftPM fetched the pinned
repository and exited 1 before compiling the client. It rejected the local
`FeaturePassport` dependency of a revision-based requirement. The
[original manifest](https://github.com/0al-spec/SpecLink/blob/7cb23c31ad0f95db86bb60ac704383939e743712/Package.swift) also declares a local SpecificationCore
and a macro dependency on the runtime. The development checkout's
[preparation script](../../../../Tools/prepare.sh) cannot satisfy a remote
client. The packaging decision remains open.

[SpecRuntime](../../../../Sources/SpecLink/SpecLink.swift) already provides
synchronous and asynchronous operation context for entry events.
[DecisionFlow.run](../../../../Sources/SpecLinkRuntime/DecisionFlow.swift) observes
one synchronous call and propagates throws. The caller still supplies event
references and projections. Actor suspension, cancellation and interleaved
decision handoffs through this API remain unverified.

### Capability and test bindings

The [example scenario](../../../../Examples/Route/Workspace/specs/nodes/DEMO-SPEC-0001.yaml)
declares `requires: [roads.read]`. SpecLink reads that extension to generate
`RoadReading`. SpecGraph's [native reader](https://github.com/0al-spec/SpecGraph/blob/a7531de82c0fd30160fd0c08c6c3cb76497c21b1/tools/native_bdd/fields_spec.py)
reports `unsupported_field` at `specification.bdd_scenarios[0].requires` in
`bdd_scenarios_v1`. Deleting just that field in a copy restores native
reading and breaks the original catalog's revision pin. These are different
profiles. Preserve the port and the integrity check when deciding where a
native-compatible declaration belongs.

[PackageSources](../../../../Sources/SpecEvidence/PackageSources.swift)
names three Route targets and the [index](../../../../Sources/SpecEvidence/SpecEvidence.swift)
looks for non-parameterized Swift Testing cases under `RouteTests`.
The passed fixture assertions deliberately preserve the following gaps.

| Obligation | Full run | Only `picksFirstAvailable` |
| --- | --- | --- |
| `firstAvailable` | passed | passed |
| `noPath` | passed | no_result |
| `unchangedWorld` | missing_binding | missing_binding |

The local decision matched as `matched_untrusted`. The passport criterion
combines selection and unchanged input. The example node has two acceptance
items. A binding to the scenario cannot transfer a result to either item
without its own reviewed mapping.

### Independent checks and limits

- The full Swift test report contained 47 cases, 46 run without failures
  and one conditional replay skipped. The filtered attempt ran one test.
  Stale source, recipe and preparation marker controls all failed as
  intended. Four invalid dependency examples were rejected by the compiler.
- A separate fresh Supervisor capture ran three Python observer tests and
  two Swift profile tests with replay enabled. All 49 manifest entries
  matched. Eight operations supplied 24 events. Two stale refusals returned
  exit 2 and zero bytes. A later selection switched from 9001 to 9002.
  Restoring the original state reproduced the initial prompt.
- No production, WASI, public release, trusted receipt or actual downstream
  agent execution was assessed. The third domain is still a proposed
  [exit test](../../drafts/SPECLINK-SPEC-0015.yaml).
