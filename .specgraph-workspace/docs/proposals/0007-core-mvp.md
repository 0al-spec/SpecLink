# 0007 · Core MVP for a new Swift project

[Draft root](../drafts/SPECLINK-SPEC-0007.yaml) · [Capability inventory and controls](../reviews/0007-core-mvp/inventory.md) · [Decision-use contract](0005-decision-use.md) · [Swift example](../../../Design/DecisionUse/README.md)

**Proposed for review.** A team installs a pinned SDK, selects one local
FeaturePassport criterion and explains a decision in its own Swift package.
It can demonstrate a correct handoff, a masked substitution and an observation
gap without changing SpecLink. That is the proposed exit test for Core MVP.

[Implementation review by criterion](../reviews/0007-core-mvp/review.md)
records the subsequent trials, their limits and two questions for the owner.
The original nine drafts remain candidates.

## The question a product owner asks

A rule selects the coast. The response builder receives the valley but returns
the coast anyway. A test of the returned route passes. A reviewer needs to see
where the values first diverged, even if part of the journal is lost.

| Requested check | Decision | Consumer received | Observed return | Required answer |
| --- | --- | --- | --- | --- |
| Observed use | coast | coast | coast | Consistent through return |
| Observed use | coast | valley | coast | Contradiction at input, return matches |
| Observed use | coast | unknown | coast | Missing input, no conclusion about use |
| Observed use | coast | valley | unknown | Contradiction at input **and** missing return |
| Output agreement only | coast | unobserved | coast | Output agrees, input outside scope |

Each row assumes valid identities and independent expectations for that
question. A forged or crossed link cannot establish a comparison. A valid
no-route return counts as an observation. A missing return does not.
The [mixed case](../reviews/0007-core-mvp/inventory.md#two-findings-in-one-operation)
lost the input contradiction in the baseline. [Core 1](../reviews/0007-core-mvp/core-1.md)
now preserves both findings.

## Roadmap in the product graph

The [root](../drafts/SPECLINK-SPEC-0007.yaml) has three review questions.
Can the owner [explain one operation](../drafts/SPECLINK-SPEC-0008.yaml)?
Can a developer [add the check](../drafts/SPECLINK-SPEC-0011.yaml)?
Can another team [repeat it independently](../drafts/SPECLINK-SPEC-0015.yaml)?
The drafts encode this hierarchy with `refines`, prerequisites with
`depends_on` and links to the earlier pilots with `relates_to`.

| Work item | Needs | What a reviewer must be able to reproduce |
| --- | --- | --- |
| [Core 1 · Findings](../drafts/SPECLINK-SPEC-0009.yaml) | Existing journals | A machine-readable report retains the contradiction and the gap together, without scraping stderr. |
| [Core 2 · Verifier profiles](../drafts/SPECLINK-SPEC-0010.yaml) | 1 | Route and Supervisor use the same public verification interface. A changed goal with the right ID is caught. |
| [Core 3 · Swift call boundaries](../drafts/SPECLINK-SPEC-0012.yaml) | 1 | Identical concurrent choices, a thrown error and cancellation remain distinguishable without changing application behavior. |
| [Core 4 · Bindings and tests](../drafts/SPECLINK-SPEC-0013.yaml) | 2, 3 | A client-owned target generates typed references, compiles only the declared ports through its dependencies and distinguishes filtered from unbound tests. |
| [Core 5 · Installation](../drafts/SPECLINK-SPEC-0014.yaml) | Existing runtime | An empty package resolves one runtime product from Git, builds and repeats a local call offline. |
| [Core 6 · Independent trial](../drafts/SPECLINK-SPEC-0015.yaml) | 4, 5 | Freeze the SDK and tools. A new client supplies a different domain and reaches the three expected findings with those exact builds. |

The numbering suggests review order. The arrows below show actual prerequisites.
The clean installation problem can be investigated immediately. Core 2 and
Core 3 can proceed independently once they agree on the Core 1 report.

```mermaid
flowchart LR
    C1["1 · Findings"] --> C2["2 · Profiles"]
    C1 --> C3["3 · Swift calls"]
    C2 --> C4["4 · Bindings and tests"]
    C3 --> C4
    C4 --> C6["6 · Independent trial"]
    C5["5 · Clean installation"] --> C6
```

## What belongs in the core

- **Application.** Observe the chosen value, the actual argument after binding
  and the returned value or an explicitly observed terminal outcome. Preserve
  application behavior when observation is off or drops an event. Keep
  SpecificationCore available for writing rules. A plain Swift function must
  work too.
- **Verification host.** Pin the question, plan, criterion and delivery before
  replay. Share identity, ordering, correlation and reporting. A profile owns
  domain expectations and comparisons. The caller selects trusted local code.
  Observations contain data only.
- **Developer tools.** Generate typed bindings from reviewed declarations.
  Resolve actual SwiftPM sources and exact test attempts. A client can begin
  with a local criterion. If it requests an external binding, failure stays
  visible. An optional tool dependency must stay outside the minimal runtime
  resolution graph.

## How to decide whether it worked

Use the [independent trial](../drafts/SPECLINK-SPEC-0015.yaml) as a
falsification test. For example, a dispatch rule selects express delivery. A
label renderer receives standard delivery and prints express anyway. A second
operator replays the retained inputs locally and finds the substitution.
With the input missing instead, that operator sees a gap. If the team had
to add a dispatch branch in the verifier, its generalization failed. The
dispatch domain is an illustrative fixture, open for review.

Retain the SDK and client revisions, resolved dependencies, test attempts,
passport, plan, profile, build and operation identities, approved projections
of the original observations and findings. Keep raw private inputs local.
Repeat the two existing profiles before proposing completion. Agreement is
bounded to observable values. It cannot prove a causal dependency, a later
shipment, producer authenticity or a person's outcome. Evidence stays
`provider_reported` with `admission: not_evaluated`.

## Subsequent integrations and open decisions

| Question | Hand-off |
| --- | --- |
| Which exact SpecGraph acceptance item was checked? | [RFC 0245](https://github.com/0al-spec/SpecGraph/pull/971) needs a reviewed, versioned mapping. The Route passport combines selection and unchanged input. No inference from a scenario name. |
| Can we open diagnostics for this operation? | [Proposal 0006](https://github.com/0al-spec/SpecLink/blob/aaee748667184d3a583da91441529db9282bbc1d/.specgraph-workspace/docs/proposals/0006-speclink-opentelemetry.md) covers opt-in OpenTelemetry. The verifier must work when the collector is absent. |
| Can a reviewer switch views on the product graph? | [Product Graph Lenses](https://github.com/0al-spec/SpecGraph/pull/970) and [SpecSpace](https://github.com/0al-spec/SpecSpace/pull/468) consume scoped findings. SIB compatibility can be checked independently. |
| Who can trust the result or publish a package? | Admission, build provenance, release authorization, platform support and license review require separate decisions. SwiftProof and SwiftSpec remain working names. |

Choose the report encoding, the profile extension interface, the capability
declaration location and the SwiftPM package layout during the corresponding
reviews. These drafts specify the observable behavior without committing to
those designs. A trace collector, a network store, a public release and a
SpecSpace UI are outside the Core MVP exit test.

## Source and authority

The local SpecDraft sketch `speclink` at revision
`02a6113ee535435d93dd58ea63cfacf4` preserves the owner's original
`intent`, `selection-use`, `shared-mechanism` and `swift-distribution`
alongside the later `core-readiness` question. The agent's
`core-inventory-offer` and the owner's linked `core-inventory-request`
record the assignment to inventory the work and prepare this roadmap.
The six slices, dependencies and controls are proposals for review.
This change grants no canonical adoption, implementation verdict or release.
