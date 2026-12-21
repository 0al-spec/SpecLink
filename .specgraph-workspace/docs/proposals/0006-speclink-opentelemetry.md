# SpecLinkOpenTelemetry

Proposed for [SPECLINK-SPEC-0006](../drafts/SPECLINK-SPEC-0006.yaml).
Builds on [observing decision use](0005-decision-use.md).
Design review only. No SDK dependency, exporter or transmission is enabled.

## Source and purpose

The operator asked where OpenTelemetry fits and whether open components
can be extended with small project modules. SpecDraft sketch `speclink`,
revision `334133eb294142dca5f7da234bcc1363`, records that question in
`otel-question` and `otel-reuse`. The agent proposed `lens-otel`. The
operator's `lens-request` covers drafting all four proposals beginning with
[Product Graph Lenses](https://github.com/0al-spec/SpecGraph/pull/970).
The package boundary and pilot choices below remain candidates.

A selector chose the coast. The caller returned the coast. Did the response
builder actually receive the coast? The developer should be able to open a
trace for this operation from a criterion and inspect the handoff. The
same local verifier should work with no collector at all.

## Reuse the existing boundaries

- [SpecRuntime](../../../Sources/SpecLink/SpecLink.swift) scopes the local
  operation and offers entry hits to a `ProbeSink`. Entry says nothing
  about return, application of a rule or a downstream effect.
- [DecisionFlow](../../../Sources/SpecLink/DecisionFlow.swift) observes a
  synchronous decision, bound input and return. The adapter must inspect
  each value at its own boundary. If a stage throws, propagate the error
  and omit any later events. Never reconstruct the input from the decision.
- [SpecificationCore tracing in the demo](../../../Sources/RouteDemo/RouteDemo.swift)
  is optional. Reuse a per-operation recorder and timeline when available.
  Preserve nesting, skipped branches and positions. A rejected candidate
  can be part of a successful selection. A local position orders events
  within the operation only. No process-wide recorder for concurrent work.
- [DecisionTrace](../../../Sources/SpecEvidence/DecisionTrace.swift) checks
  the original FeaturePassport envelopes and links. Preserve that path even
  if no span is sampled. Avoid copying trace events into the evidence journal
  or filling missing probes from telemetry.

## Proposed delivery

Offer an optional SwiftPM adapter, initially outside the base dependency
graph. The application owns exporter setup, consent, endpoints and shutdown.
Reuse an active application span or create an operation span under the
current parent. Never bootstrap global providers from a library. Use a
bounded, nonblocking queue for optional events, count dropped events and
flush off the application path. A full buffer, cancellation or an offline
collector must leave the application's result, error and verifier inputs
unchanged. The local journal has its own failure reporting.

Try [OpenTelemetry Swift 3.0.0](https://github.com/open-telemetry/opentelemetry-swift/blob/3.0.0/README.md)
with OTLP/HTTP first. Its optional bridges cover Swift Log, Swift Metrics
and Swift Distributed Tracing. Enable only what the host needs. Use an
[OpenTelemetry Collector](https://opentelemetry.io/docs/collector/) and a
[local Jaeger](https://www.jaegertracing.io/docs/latest/architecture/) for
trace inspection. No fork, new transport, mandatory service or parallel
logging framework. Confirm target compatibility and dependency cost in a
clean Swift package before selecting a release.

## Proposed conventions for version 1

One bounded span, `speclink.decision_use`, encloses the operation. Use
events for point observations and child spans only for measured intervals.
These names are project conventions. The SDK owns trace and span IDs.

| Observation | Proposed event | Permitted projection |
| --- | --- | --- |
| Entered instrumented site | `speclink.enter` | Catalog-bound site key |
| Rule chose a candidate | `speclink.decision` | Rule key and categorical outcome |
| Consumer received an argument | `speclink.consumer.input` | Probe key and allowed input category |
| Consumer returned | `speclink.consumer.return` | Probe key and allowed result category |
| Explicit boundary refused release | `speclink.release.withheld` | Profile and bounded refusal reason |

Use the intersection of passport, application and export allowlists.
Keep feature, criterion and probe keys on a span only if approved. Identity
and revision detail may remain entirely local. Never export arbitrary
arguments, file paths, prompts, user identifiers or free-form errors.
Only a synthetic fixture may expose `coast` and `valley` for this pilot.
Do not emit a conformance verdict at entry or infer one from span status.

Retain an optional **local** correlation record for one operation with
its run ID, build digest, passport digest, operation ID, trace ID and span ID.
A trace may span multiple operations. Local numeric IDs may repeat across
processes. Reject ambiguous or foreign associations. Carry context explicitly
across detached tasks and process boundaries where supported. Preserve missing
context as a gap. A recorded trace ID does not guarantee a retrievable trace.

If metrics are enabled later, count operations, dropped observations and
duration with bounded labels such as profile and outcome. Keep operation,
trace, criterion, revision and user IDs out of metric labels. Sampling
cannot establish a complete usage denominator. Keep SIB computation with
the metric-pack producer.

## Pilot and handoff

1. Replay [the route controls](../../../Tools/check-use.sh) with telemetry
   off, then with a local collector. Check the original envelopes,
   [observed-use plan](../../../Examples/Route/Observed/plan.json) and
   returned value. Do not compare unrelated IDs across runs.
2. Exercise `coast → valley → coast`. A normal return may still yield an
   input mismatch. Remove just the input observation in another run. A
   retained trace cannot satisfy that evidence gap.
3. Disable sampling, overflow a test buffer, reject export, throw during
   consumption and interleave identical choices. Check lost diagnostics,
   exact operation isolation, error propagation and absence of invented
   returns. Inspect exported bytes for forbidden fields.
4. Pass retained verification results and optional correlation to the
   [criterion reader proposal](https://github.com/0al-spec/SpecGraph/pull/971).
   A reviewed pointer mapping is still needed. The passport alone does
   not establish that both YAML acceptance criteria were checked.
5. Only after the route pilot, repeat in the [isolated Supervisor
   experiment](../../../Experiments/SupervisorPrompt/README.md). Change
   the choice and edit only the goal. On `stale_preview`, record the
   refusal only at the observed release boundary. Require zero released
   bytes and keep the agent stopped.

The SpecSpace inspector may offer a diagnostic link. Observations remain
`provider_reported` with `admission: not_evaluated` in this pilot. The
existing command's stderr is unsuitable as a portable result format. Agree
on a typed failure report before consuming mismatches outside SpecLink.
