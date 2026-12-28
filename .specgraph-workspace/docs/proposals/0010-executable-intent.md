# 0010 · Executable Intent — From Intent to Outcome

**Accepted architectural direction for SpecLink.** The [adoption record](../reviews/m10-adoption.md)
preserves the original proposal and draft. [M10](../../specs/nodes/SPECLINK-SPEC-0050.yaml)
covers one synchronous Swift operation. The wider design describes how
projects could work together. Each project retains its own contracts,
adoption process and authority over releases and evidence.

A priority parcel gets an `EXPRESS` label. Did the renderer receive the
service the rule chose? Did a carrier accept the parcel for that service?
Did the recipient get it on time? Each question needs a different witness.
An author who asks for the first guarantee should be able to follow it
through development, testing and rollout. An author who asks for the last
one should see where observation stops, even with a passing test and a
released build.

## Keep the original obligation in view

Record the author's source, revision, intended beneficiary, context,
desired change and constraints. Give each independent obligation an identity.
Separate a required outcome from any mandated path, forbidden effect or
required actor. If only timely arrival matters, an alternative service may
satisfy the request. If the renderer must receive the chosen service, the
same substitution violates that additional obligation.

Before adopting an interpretation, show the author a short scenario with
a discriminating counterexample. Keep alternatives, assumptions and unresolved
questions visible. For the comparison with PDD Kit, use the same request,
change one rule, and compare what each process preserves, which checks it
reruns and what someone has to restate. This is a comparison method. The
proposed workflow requires no PDD Kit installation or new authoring language.

At **every transformation**, attach the input and output revisions, the rule
or tool version, the affected obligation and the evidence for two judgments.

1. Did this representation preserve the previous one? Explain intentional
   refinements, losses and corrections.
2. Does it still satisfy the original obligation under the original conditions?
   Keep unsupported conclusions unknown. For a changed intent, create a new
   baseline by an explicit owner decision and retain the old one.

For example, a spec that requires only the printed word loses the handoff.
A test of that word can faithfully implement the spec yet miss the original
requirement. A corrected test can recover the original while disagreeing with
the flawed spec. Preserve both judgments. The
[Ontology intent preservation model](https://github.com/0al-spec/Ontology/blob/4c5027b7fe075e80d141e77f576eaa58ca0d3679/SPECS/intent-preservation/0.1/README.md)
provides a reference for this separation. Matching identifiers alone settles
neither question.

## What makes a domain action executable?

In a relationship `(subject, action, object)`, the subject acts as an actor
when it can perform that action. Resolve concrete instances, parameters,
authority, preconditions and an implementation before invoking it. A motive
can explain the action without imposing a new success criterion. A structural
relation such as a parcel containing an item needs no invocation.

For each branch, name the state that may change, the state that must stay
fixed, permitted external calls and admissible refusals. Check the transition
on every affected entity. A refusal may require that no label was submitted.
Compare before and after for a state constraint. To exclude an intermediate
write later reversed, observe the writes across a defined interval and
establish coverage. A missing recorder cannot establish absence.

Track separately what the operation **needs**, which implementation the
composition root **provides**, and how the operation can **fail**. An immutable
template setting is data. A port that can read a template from a service
grants an ability to act. A narrow dependency limits what the owner can call
through that interface. Test a helper calling through the same port and
identify alternate access through globals, captured services and transitive
calls. Stronger claims about effect isolation require additional analysis or
enforcement. Dependency injection alone cannot certify a pure function.

## Responsibilities and transformations

This is a target division of work. A downstream consumer records its
interpretation and the exact inputs it used. Only the authority for a fact
can revise it. The parcel example follows one obligation through the rows.

| Stage and owner of the fact | Derive or verify automatically | Evidence still needed |
| --- | --- | --- |
| Author and SpecDraft | Retain attributed sources, alternatives, replies and revision links. Show the substitution counterexample. | Owner decision on whether the handoff itself matters. Agreement to explore leaves adoption open. |
| Ontology and domain implementation | Resolve actor, action, object, properties, ports and invariants. Run explicit predicates, for example with SpecificationCore. | A domain rule for eligibility and an independent expected result for each case. |
| SpecGraph and Supervisor | Address a versioned criterion and scenario, trace dependencies, select checks and return findings to that criterion. | Review of how the criterion preserves the intent. A lifecycle state alone cannot attest execution. |
| SpecPM, Hypercode and Hyperprompt | Where applicable, resolve pinned spec packages, identify structural roles and source bindings, and reproduce the instructions given to an agent. | Check the implementation at the pinned source. Structural composition alone says nothing about call order. |
| Product owner and FeaturePassport | Select the obligation, plan, allowed projections, verification method and retention policy. Check the mapping from the local criterion to the external revision and pointer. | Explicit approval of the required boundary, interpretation and trust policy. A local ID may be reused across revisions. |
| Swift author, SpecLink and test tooling | Derive typed bindings, dependency surfaces, observation and test adapters. Verify the actual declarations and test target. | The author supplies the rule, binding behavior and renderer. The composition root selects providers. The reviewer supplies independent expectations. |
| Build system and CI | Record selected sources, generator, dependency pins, configuration and output identities. Bind executed tests to their actual build, case selection and results. | A tested binary may differ from the shipped binary. A successful build does not identify which tests ran. |
| Release and rollout operators | Follow an artifact through signing or repackaging to a channel, environment, audience and time interval. Retain each rollout and rollback. | Which build actually ran, under which feature configuration, for which eligible audience? |
| Running product and external service | Link a caller's request to the decision, actual receiver input, return, effect and any independently observed receipt. | A returned mark proves no physical print. A carrier acceptance requires a correlated carrier witness. |
| Outcome owner | Evaluate the declared success condition for the beneficiary and period. For a group, fix eligibility, denominator, exclusions and measurement method. | A single receipt cannot establish a delivery rate or that a change caused an improvement. |
| Reviewers, SpecGraph and SpecSpace | Index permitted findings, gaps and counterexamples by criterion. Present source changes with HyperReview and related metrics through SpecificationMetrics or SIB where available. | The responsible reviewer decides admission under a named policy. A metric, a view and a test result have distinct scopes. |

SpecTesting can supply test integration in this design. SwiftProof names the
envisaged family of Swift tools. Neither name implies a shipped end-to-end
product. [OpenTelemetry](0006-speclink-opentelemetry.md) can transport
diagnostics where policy permits. A sampled trace can leave gaps. Keep raw
arguments, personal data and credentials out of generated reports. Retain
only approved projections, scoped references and evidence permitted by the
product's access and expiry rules.

### When did the feature reach someone?

Use the [proposed FeaturePassport levels](https://github.com/0al-spec/FeaturePassport/blob/d41deca2cd548d21a8599fd6532dac493697b10e/docs/proposals/0001_feature_runtime_evidence_layer.md)
as questions. Is the obligation specified (L0), implemented (L1), built (L2)
and released to production (L3)? Was that build seen running in production
(L4), the feature exposed (L5), the path executed (L6), the effect committed
(L7) and the outcome completed (L8)? Preserve each observation separately. A cumulative claim
requires the applicable chain for the same target and scope. A missing
exposure witness leaves a gap even when a later effect is visible.
Recording a refusal or failure does not by itself advance a FeaturePassport
level. Even a correctly handled refusal leaves a requested successful effect
and user outcome unconfirmed.

Keep the observer environment separate from the target, as in
[linked delivery signals](https://github.com/0al-spec/FeaturePassport/blob/d41deca2cd548d21a8599fd6532dac493697b10e/docs/contracts/linked-delivery-signals-v1.md).
A CI probe can inspect a published artifact. Its presence in CI does not
show that the intended user ran that artifact. A rollback closes the earlier
exposure interval. Keep the evidence for both versions and re-evaluate the
current claim against the active one. Track test outcomes, strength of the
check, assumptions and admission independently of these levels.

## What already works in SpecLink

- [Dispatch](../../../Examples/Dispatch/README.md) distinguishes a correct
  handoff, a masked substitution and a lost argument. The
  [application](../../../Examples/Dispatch/Sources/ParcelKit/Label.swift)
  explicitly composes `DecisionFlow.observe`. The runner and verifier supply
  projections and comparison rules. Its [mapping](../../../Examples/Dispatch/mapping.json)
  has empty `ports` and `requires`. It grants no template service.
- [Lane](../../../Examples/Lane/README.md) generates a read-only
  `pass.read` port, role references and test keys. Compiler controls reject
  a write through that port. A filtered test and an unbound obligation
  produce different findings. The example does not assign a separate service
  to a binding object in Dispatch.
- [M3](../../specs/nodes/SPECLINK-SPEC-0027.yaml) already compares a generated
  Route adapter with explicit observation. [M4](../../specs/nodes/SPECLINK-SPEC-0028.yaml)
  shows why a restored endpoint can hide writes. [M9](../reviews/m9-lifecycle.md)
  follows a message through send, read, handler entry and a linked write or
  refusal. The local Debug trial covered 64 operations. A successful send and
  the expected final phase hid an input substitution. Those observations
  concern that trial alone.

These examples supply separate controls. Combining their reports would
neither prove one end-to-end delivery nor establish automatic lookup of
every runtime event from its originating criterion.

## M10 · Generate the dependencies and the observed call

The [candidate](../drafts/0010/SPECLINK-SPEC-0050.yaml) refines
[typed client bindings](../../specs/nodes/SPECLINK-SPEC-0013.yaml).
Use a separate SwiftPM consumer and a single synchronous operation. Keep
the domain code legible without instrumentation. The application author
writes how to choose a service, prepare the job and render the mark. The
generator assembles the typed operation and recording from reviewed inputs.
The choice of macro, build plugin or other generator remains open.

```text
caller plan ── expected invocation and comparisons, fixed before the run
                    │
choose(priority) → Service → bind(service) → PrintJob → consume(job) → Mark
                       ↑          ↑              ↑                      ↑
                  decision    read port     job.service              return
                              bind only     before override
```

| Input available to the generator | Derivation | Remaining decision |
| --- | --- | --- |
| Passport, plan, mapping, selected catalog and Swift declarations | Resolve the exact criterion, binding, site, role references, test key and compatible stage signatures. Check their revisions and digests. | Select a provider and an approved profile. Fail closed on missing, stale or ambiguous wiring. For a required external mapping apply [0030](../../specs/nodes/SPECLINK-SPEC-0030.yaml). |
| Declared capability and owning role | Give the binding object only the requested read interface. Keep it off the chooser and renderer. | Declare ownership where existing inputs cannot express it. A site-wide list alone cannot decide who may call a service. |
| Decision field and its Swift type | Record the actual choice using the reviewed bounded codec. | Decide separately whether a priority parcel ought to receive express service. |
| Consumer field and typed projection | Record the actual bound argument immediately before consumption. | Select `PrintJob.service`. The name `received_service` cannot decide between the argument and `templateOverride ?? service`. |
| Return field, links and trusted profile | Record the returned `Mark` and preserve the [runtime](../../../Sources/SpecLinkRuntime/DecisionRecording.swift) event references. | Compare the returned mark using an independent expectation. A label is the last observed boundary. |

Prefer existing declarations. If something cannot be derived, identify it
once in a checked mapping or in a trusted application profile. Keep a fault
switch with the test fixture. In the service trial, use two interchangeable
read providers with the same binding object. Ask a helper to read through
the port supplied by that object. Try to call the same helper with the
chooser's or renderer's generated dependencies. Only the binding object can
supply the required reader through its generated surface.

For a declared refusal during binding, witness the failed read, zero calls to
the renderer and an unchanged label. This branch requires no consumer input
or return. Losing a required input after a real handoff is a different case.
Without a refusal witness, a missing input alone leaves the cause open.

The test driver independently expects one call before running the operation.
It also witnesses actual invocation in the direct bypass control. Scope event
links to the run, operation and call. Equal values cannot repair a lost link.
A trusted projection is an assumption worth testing. Give the job and override
opposite services and compare the projected input with an independent witness
of the job. A projection that reads the override instead can type-check and
hide the fault. Reject that projection during review or validation. Never let
the recording define its own expected answer.

### Check the rule separately from the handoff

Fix the priority rule and both expected marks outside the observed operation.
First compare the actual choice with the rule for this parcel. Separately
check whether the renderer received that choice and whether the returned
mark agrees with the profile for the choice. These checks can disagree.

| Case | Expected choice | Actual choice | Job service | Returned mark | Finding |
| --- | --- | --- | --- | --- | --- |
| MATCH | express | express | express | EXPRESS | Rule and transfer agree |
| STANDARD | standard | standard | standard | STANDARD | Rule and transfer agree on the other branch |
| CHOICE | express | standard | standard | STANDARD | Rule violated, observed transfer consistent |
| MASK | express | express | standard | EXPRESS | First mismatch at `consumer_input` |
| OUTPUT | express | express | express | STANDARD | First mismatch at `output` |

The second row catches a constant express answer. The third shows why a
consistent handoff alone cannot establish eligibility. For the last two rows,
change only the bound service or only the returned mark, respectively.

### Review controls

The following zero-based pointers refer only to the draft. Scenario IDs have
the prefix `SPECLINK-GENERATION-0050-`.

| Criterion | Scenarios | Distinguishing check |
| --- | --- | --- |
| `/acceptance/0` | `BUILD`, `WIRING` | A separate consumer builds the generated call. A crossed stage, stale pin or unresolved owner blocks the binding. |
| `/acceptance/1` | `PORT`, `REFUSAL` | The helper can read with the binding object’s port. Other roles cannot supply it. A witnessed refusal leaves state unchanged and requires no input. |
| `/acceptance/2` | `MATCH`, `STANDARD`, `CHOICE`, `MASK`, `OUTPUT`, `PROJECTION` | Exercise both valid branches. Distinguish a wrong choice, changed input and changed return. Reject a projection that masks the input. |
| `/acceptance/3` | `GAP`, `BYPASS`, `FILTER` | Distinguish a lost input, no observed call despite an expected invocation, and no test result. |
| `/acceptance/4` | `OFF`, `REPEAT` | Preserve behavior on loss and with recording off. Repeat the trial and account for all manual work. |

A correct trial may pass because it detected a fault. Findings for a valid
observation remain `provider_reported` with admission `not_evaluated`. A wrong
wiring or invalid projection can block a claim before any journal exists.
A missing event proves neither a bypass nor that no call happened. Separate a
known caller reaching the direct path in a controlled test from what an empty
journal alone reveals. Production coverage, causal use of an argument and
transitive effect control remain open.

## Repeat without reconstructing the experiment

1. **Capture.** Save the independently chosen criterion revision, plan,
   selected tests, source and tool identities, build, configuration and
   allowed observations. Preserve rejected inputs and missing evidence as
   scoped findings. Keep raw local artifacts private.
2. **Replay or rerun.** Recheck retained evidence against the pinned inputs
   without running a producer-supplied executable. Separately run the consumer
   again. Compare stable findings and links within each fresh run. New event
   IDs cannot be joined to an old journal. A replay supplies no new execution.
3. **Change one rule.** Trace dependent mappings, generated bindings, builds,
   tests, rollout checks and outcome claims. Recompute the affected ones.
   Retain earlier results with their original versions. Show why each
   unaffected result is still applicable and surface any unresolved link.
4. **Extend beyond M10.** In an isolated channel, try a second build, a
   disabled feature and a rollback. Observe exposure, execution, effect and
   outcome separately. Return a scoped result or minimal counterexample to
   the pinned graph criterion. Automating those links and defining the
   product-specific outcome policy are follow-up work.

Compare the explicit and generated paths across app code, mapping, profile,
provider selection, tests, package setup and verification scripts. Inventory
each fact declared more than once. Count human meaning decisions, human
maintenance steps, new agent judgments and repeated agent operations
separately. Moving a declaration into another file saves no decision. Aim
for zero manual transfers, reinterpretations and model calls for deterministic
steps on an unchanged repeat. Report remaining work even if a generated
operation is shorter. A saving counts only if the negative controls still
detect the same faults and gaps.
