# 0009 · Async Decision Delivery · M9

A worker chooses `failed`. The queue accepts the message. A panel finishes
in the expected `incomplete` phase. Did that panel actually handle `failed`?

[0049](../../specs/nodes/SPECLINK-SPEC-0049.yaml) defines the local check.
The [adoption record](../reviews/m9-adoption.md) traces it to the
[original draft](../drafts/0009/SPECLINK-SPEC-0049.yaml). The local SpecDraft sketch
`speclink` at `c97134d50807468fb6517d703c7d6023` records two motivating trials
(`bh-async-result`, `bh-async-identity-control`), the proposal (`m9-proposal`)
and the request to prepare these two documents (`m9-request`). The trials
remain local. The examples below are synthetic.

## Where the call ends

[0012](../../specs/nodes/SPECLINK-SPEC-0012.yaml) covers the decision,
actual bound argument and return of a Swift call. When that call sends a
message, [observeAsync](../../../Sources/SpecLinkRuntime/DecisionRecording.swift)
can follow suspension inside the call. A different task may read the message
and invoke a handler. The sender's return alone says nothing about that task.
[DecisionDelivery](../../../Sources/SpecEvidence/DecisionTrace.swift) identifies
the environment, platform and optional release and build. Message delivery needs separate observations.

M9 refines [0005](../../specs/nodes/SPECLINK-SPEC-0005.yaml) by taking
`observed_use` through a declared receiver effect. It keeps the existing
[profiles](0005-decision-use.md) unchanged. [M3](../../specs/nodes/SPECLINK-SPEC-0027.yaml)
illustrates how a matching return can hide a different input.
[M4](../../specs/nodes/SPECLINK-SPEC-0028.yaml) shows why equal endpoints
cannot establish which writes happened. Both pilots cover synchronous calls.

## From intent to an obligation

Suppose the owner wants the panel for each job to handle the worker's actual
decision. Separate the FeaturePassport obligation for queue acceptance from
the obligation for application at the assigned panel. A reviewer requesting
the second needs the following evidence.

1. **Before the run**, select one criterion and binding. Pin the passport and
   plan independently of the events, including the source, build, operation,
   requested boundary and permitted probes. The application declares which
   dispatch belongs to each call, its intended receiver, valid projections,
   freshness rules, expected count and allowed order.
2. **For an external claim**, follow [0030](../../specs/nodes/SPECLINK-SPEC-0030.yaml).
   Review one obligation against the exact spec revision, `/acceptance/N`
   pointer, operation and report. A missing, stale or ambiguous required
   mapping blocks that claim. A local check can stand on its own when requested.
3. **During replay**, verify the observations against that request. Keep the
   test outcome separate. A passing test may deliberately exercise a mismatch.
   Neither it nor a matching final phase satisfies a missing input observation.

The application owns the meaning of `failed` and the policy for an old job.
M9 checks fidelity to the observed decision. Whether the worker chose correctly
requires a separate rule and inputs.

## Follow the message

**Before binding**, a caller-side witness pairs the planned job with its
runtime call in this run and operation. The plan need not predict runtime IDs.
Once the argument event exists, extend that association using the call's own
argument reference. Deriving the job from the outgoing key or address would
hide a swap. Without the caller link, report `missing_evidence`.

**At send**, observe the actual outgoing message. Check its opaque dispatch
reference and address against the job assigned to that argument. Preserve the
links from decision to argument and from argument to return. The task that
reads the message can race with recording the return.

Carry the reference across the queue. Observe the message read **before**
filtering and the actual argument entering the handler **before** its guard.
The receiver identifies itself and records any refusal or the effect it
executed, linked to that invocation. Keep the intended address, the address on
the message and the identity of the executing receiver separate. A new message
built after read needs an explicit link back to what was read.

| Observation in the synthetic queue | What it establishes |
| --- | --- |
| Send returns `false` | The queue refused this offer |
| Send returns `true` | The queue accepted this offer |
| The queue records discarding the accepted message before read | Discard at the queue |
| The task reads it and records filtering an old job | Receipt followed by a filter decision |
| The panel enters the handler and its guard rejects the job | Entry followed by refusal |
| The panel records the linked write after the guard | An application occurred at this receiver |

Require witnesses for the branch taken. A fallback write belongs to its own
path. A direct call without a sender can show a refusal or effect but leaves
the decision unlinked.

### Which obligation holds?

Pin two plans before the trial. Both check the same old job, accepted by the
queue, read by the task and refused at the assigned panel's guard.

| Plan | Complete record of final refusal | Refusal observation removed |
| --- | --- | --- |
| Require one faithful write | `inconsistent` | `missing_evidence` |
| Allow the guard to refuse an old job | `consistent` | `missing_evidence` |

Neither plan can claim application here. The last column assumes no other
conflict. In this single-copy fixture, discard before read and a read of that
same message are incompatible. So are guard refusal and a write by the same
invocation. Preserve both witnesses in either case and report `inconsistent`.
Neither successful delivery nor a unique stopping point is established.

### What changed despite the same final phase?

Start with one warning. In this fixture `failed` adds another warning.
`completed` preserves the old one. Both leave the panel incomplete. Each row
has a `failed` decision, an accepted send and a witnessed write at the right panel.

| Sent | Read | Handler input | Final warning count | First observed mismatch |
| --- | --- | --- | ---: | --- |
| failed | failed | failed | 2 | None |
| completed | completed | completed | 1 | Send argument |
| failed | failed | completed | 1 | Handler input |

The first row satisfies the one-write plan when the caller, message, receiver
and effect links all hold. In the last row, the wrong value and a real write
can coexist. Application occurred and integrity is `inconsistent`.
Removing the write observation leaves application unresolved. Removing the
send return in the second row preserves the argument conflict and adds a gap.
Following [Core 1 · SPECLINK-SPEC-0009](../../specs/nodes/SPECLINK-SPEC-0009.yaml), retain both
findings in stable boundary order. An established contradiction takes
precedence over `missing_evidence`. Identify the last linked observation and
keep independent later facts without locating a fault inside an unseen interval.
[0037](../../specs/nodes/SPECLINK-SPEC-0037.yaml) and
[0042](../../specs/nodes/SPECLINK-SPEC-0042.yaml) limit each conclusion to
the evidence available for that check.

### Which panel acted?

Two calls in one operation send equal values for the same generation.
The plan assigns one message to panel A and the other to panel B, with one
application each in either order. Both sends return `true`.

- Apply B before A. Both links still hold. Shuffling the journal also preserves the result.
- Swap dispatch references before enqueueing. The actual messages violate the
  planned bindings even if each receiver follows its message exactly.
- Swap receivers after reading instead. The send bindings hold and each effect
  identifies the wrong panel.
- Read both messages and apply the first twice. Two distinct executions
  establish a duplicate for the first. The second lacks its required effect.
  A repeated copy of one event is invalid evidence of another execution.

A missing argument or dispatch link breaks the chain. An event from a different
run, operation or call conflicts with the required identity. Never repair a
link from equal values, generation, time, thread, record order or local numbers
reused in another run.

## Review controls

Each row maps one zero-based criterion in [0049](../../specs/nodes/SPECLINK-SPEC-0049.yaml)
to its BDD scenarios. The IDs
below share the prefix `SPECLINK-DELIVERY-0049-`.

| Criterion | Scenarios | Question |
| --- | --- | --- |
| `/acceptance/0` | `TARGET` | Which obligation and boundary did the caller request? |
| `/acceptance/1` | `ORDER`, `SWAP`, `TWICE` | Did each message reach its intended receiver? |
| `/acceptance/2` | `STOP`, `REFUSAL`, `CONFLICT`, `EFFECT` | Which outcome is witnessed and does the plan allow it? |
| `/acceptance/3` | `MASK`, `GAP` | Where did the value change and what remains unknown? |
| `/acceptance/4` | `OFF` | Does observation preserve behavior and respect its limits? |

Compare the same sends, returns and panel writes with recording on, losing a
required sample and off. Loss leaves a gap. Off skips projections and recording.
Report only approved projections and scoped references. Keep raw payloads
and local traces private. Findings remain `provider_reported` with admission
`not_evaluated`. The check relies on faithful caller, send and receiver observations.
Coordinated fabrication, transport authenticity and causal necessity remain
outside its reach.

This proposal leaves Swift API design, product integration, retries and
exactly-once guarantees open. The one-write rule applies only to the trial.

## Structure at adoption

[0005](../../specs/nodes/SPECLINK-SPEC-0005.yaml) requires a caller to pin
the scope of `observed_use` and link the consumer input to the decision and
terminal observation. M9 extends that obligation across a queue. The caller
must identify the intended receiver before dispatch and the receiver must
supply a witness for its effect or refusal.

Placing 0049 under [0042](../../specs/nodes/SPECLINK-SPEC-0042.yaml) would
keep 0005 at three children. But 0042 classifies the evidence available
for Route and Supervisor reports. It cannot establish which dispatch a
receiver handled. M9 draws on that reporting rule through `relates_to` and
refines 0005 directly alongside 0003, 0004 and 0042.

The fourth child triggers Supervisor’s `refinement_fan_out_pressure` on
0005. This warning remains open alongside the existing
`broad_hub_missing_cluster` on 0029. Adoption leaves the thresholds and
historical draft preview unchanged.
