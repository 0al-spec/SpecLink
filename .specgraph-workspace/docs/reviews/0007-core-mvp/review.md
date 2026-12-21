# Core MVP · Review one decision from request to result

[Roadmap](../../proposals/0007-core-mvp.md) · [Starting point](inventory.md) · [Dispatch trial](core-6.md) · [Reproduce the inventory](replay.md)

Reviewed revision `1c8a745f5b458bc3e42700f8c501a0d7abfc9958`.

A priority parcel printed **EXPRESS**. The rule selected express delivery,
yet the renderer received **standard**. Its template hid the error. The
label test passed and the local operation report found the discrepancy at
the renderer input. Repeating the experiment with that one observation
missing produced a gap. The return alone could not establish the handoff.

This is enough to exercise the proposed exit test in a separate Swift
package. A consumer can use the runtime alone, then add bindings, tests and
verification with the [developer kit](../../../../Developer/README.md).
Two questions remain for review before calling the full scope demonstrated.

1. **Which profiles can observe a stale refusal?** Draft 0008, criterion 1,
   names both Route and Supervisor. A missing route is a valid answer.
   Only Supervisor has a refusal protocol. Proposed clarification for the
   owner — require the shared reader to preserve `stale` when the selected
   profile supplies a positive refusal. Keep absence and missing evidence distinct.
2. **Can a second person repeat the exact capture?** Draft 0015, criterion 3,
   has a verified same-machine procedure. Give another operator the retained
   folder, a separately trusted manifest digest and the matching trusted kit.
   Follow the [replay instructions](../../../../Examples/Dispatch/README.md#hand-off-for-offline-review)
   offline. Compare all three reports and record any discrepancy. Rebuilding
   and making new calls exercises the scenarios with different operation IDs.

## Follow-up on the reviewed implementation

[Loss of the terminal record](terminal-loss.md) exposed a defect in the
Supervisor reader after this review. Its dedicated regression now retains
the contradictory document or publication field alongside the missing file.
The index below describes the original revision.

## Read a criterion

These are manual review notes on 38 draft criteria. **Exercised** means
the linked pilot or control ran within its stated limits. **Partial** marks
a remaining question. **Open** is reserved for an unexercised criterion.
A count is an inventory of review notes. It grants no acceptance, coverage
of arbitrary Swift applications or authority to admit evidence.

Use a full SpecLink clone containing the reviewed commit. With the
[SpecGraph checkout used here](https://github.com/0al-spec/SpecGraph/tree/a7531de82c0fd30160fd0c08c6c3cb76497c21b1)
set `sg` to its root. From the SpecLink root run

```sh
py="$sg/.venv/bin/python"
"$py" -B Tools/check-core-roadmap.py "$sg"
"$py" -B Tools/check-core-review.py "$sg"
"$py" -B Tools/check-core-review.py "$sg" --criterion 'SPECLINK-SPEC-0015#/acceptance/1'
```

The [lookup](../../../../Tools/check-core-review.py) reads Git blobs using
SpecGraph's `pinned_blob` and `parse_inventory`. Each zero-based pointer
selects the original YAML text, with its file digest and revision available
via `--json`. A lookup checks the full table even when selecting one row.
A changed draft or linked record, missing row, duplicate, unknown address
or reordered pointer stops lookup. A nonzero exit indicates a lookup
problem. Partial findings are valid review results.

Run `"$py" -B Tools/test-core-review.py "$sg"` to repeat the positive and
negative controls on temporary copies. They check all source digests and
pointers, including when a single criterion is requested. They also change
a draft and a review record and require both lookups to fail without JSON.

The check audits addresses and record bytes. It does not interpret the
prose, run the experiments, or certify current code against an old record.
The reviewed commit remains fixed. The proposals and drafts stay in
`docs/`. No canonical node, passport-to-SpecGraph binding or admission
receipt is created.

## Criterion index

### Owner view

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0007#/acceptance/0](../../drafts/SPECLINK-SPEC-0007.yaml) | exercised | [Dispatch](core-6.md) | The `masked` operation requested observed use. It chose express, handed over standard and printed EXPRESS. The first discrepancy was the handoff. |
| [SPECLINK-SPEC-0007#/acceptance/1](../../drafts/SPECLINK-SPEC-0007.yaml) | exercised | [Installed client](core-6.md) | The parcel client used a pinned runtime, one local passport criterion and an exact bound test. A separately copied reviewer replayed all three operations offline. |
| [SPECLINK-SPEC-0007#/acceptance/2](../../drafts/SPECLINK-SPEC-0007.yaml) | exercised | [Frozen SDK](core-6.md) | A separate SwiftPM root supplied the comparison. The same SDK identified agreement, substitution and missing input without a graph service. |
| [SPECLINK-SPEC-0007#/acceptance/3](../../drafts/SPECLINK-SPEC-0007.yaml) | exercised | [Claim boundary](core-1.md) | Use reports keep `provider_reported` and `admission: not_evaluated`. Even a matched return and a passing test say nothing about delivery. |

### Reading the report

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0008#/acceptance/0](../../drafts/SPECLINK-SPEC-0008.yaml) | exercised | [Version 1](core-1.md) | Context identifies the request, build and operation. Matches and findings carry ordered boundaries. With a missing input, the return cannot prove a handoff. |
| [SPECLINK-SPEC-0008#/acceptance/1](../../drafts/SPECLINK-SPEC-0008.yaml) | partial | [Profile scope](core-2.md) | The reader distinguishes five states. Only Supervisor supplies positive evidence of a stale refusal. Route has no such terminal condition. |
| [SPECLINK-SPEC-0008#/acceptance/2](../../drafts/SPECLINK-SPEC-0008.yaml) | exercised | [Scope](core-1.md) | An observed-use plan with the wrong scope is refused. Missing sequence 5 leaves an input gap. A complete no-route operation is consistent. |

### Core 1 · Findings

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0009#/acceptance/0](../../drafts/SPECLINK-SPEC-0009.yaml) | exercised | [Library and CLI](core-1.md) | `--report-use` and `--report-prompt` serialize the public report with context, pins, observed event references and last boundary. Invalid requests yield no JSON verdict. |
| [SPECLINK-SPEC-0009#/acceptance/1](../../drafts/SPECLINK-SPEC-0009.yaml) | exercised | [Outcomes](core-1.md) | The CLI maps the five states to distinct exit codes. Boundary and reason survive a nonzero exit. Only permitted comparable values appear. |
| [SPECLINK-SPEC-0009#/acceptance/2](../../drafts/SPECLINK-SPEC-0009.yaml) | exercised | [Mixed control](core-1.md) | A wrong input and absent return produce two findings in sequence order. Contradiction wins. Reordering files yields identical JSON. Broken links withhold downstream comparisons. |
| [SPECLINK-SPEC-0009#/acceptance/3](../../drafts/SPECLINK-SPEC-0009.yaml) | exercised | [Compatibility](core-1.md) | The old Route reader still accepts the full and no-path observations. A foreign operation or conflicting artifact identity produces no valid report. |
| [SPECLINK-SPEC-0009#/acceptance/4](../../drafts/SPECLINK-SPEC-0009.yaml) | exercised | [Refusal](core-2.md) | A changed graph, exit 2 and empty retained stdout produce `stale`. Lost stdout leaves a gap. Leaked bytes contradict refusal, even if terminal evidence is lost. |

### Core 2 · Shared verifier

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0010#/acceptance/0](../../drafts/SPECLINK-SPEC-0010.yaml) | exercised | [Preconditions](core-2.md) | A repinned unknown profile returns `unsupported` without opening observations. Invalid declarations, probes and roles fail before the journal is read. |
| [SPECLINK-SPEC-0010#/acceptance/1](../../drafts/SPECLINK-SPEC-0010.yaml) | exercised | [Correlation](core-2.md) | Reversing event order preserves the report. Crossed references fail even for equal values. Mixed operations, builds and duplicate invocation IDs are rejected. |
| [SPECLINK-SPEC-0010#/acceptance/2](../../drafts/SPECLINK-SPEC-0010.yaml) | exercised | [First match](core-1.md) | The Route rule reconstructs the first passable open candidate. The controls detect a later choice, a substituted argument and an explicit no-path outcome. |
| [SPECLINK-SPEC-0010#/acceptance/3](../../drafts/SPECLINK-SPEC-0010.yaml) | exercised | [Supervisor](core-2.md) | Eight captured operations yielded four consistent tasks, two stale refusals, a wrong node and a changed goal. Separate controls changed the allowed path and released bytes. |
| [SPECLINK-SPEC-0010#/acceptance/4](../../drafts/SPECLINK-SPEC-0010.yaml) | exercised | [Third domain](core-6.md) | The external `ParcelReview` executable supplied a trusted Swift comparison to `UseVerifier.local`. Events supply values only. |

### Adoption in a new project

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0011#/acceptance/0](../../drafts/SPECLINK-SPEC-0011.yaml) | exercised | [Runtime behavior](core-3.md) | Observed and plain calls return the same value. Sync, async, throwing and cancellation paths were exercised with recording disabled, enabled and dropping events. |
| [SPECLINK-SPEC-0011#/acceptance/1](../../drafts/SPECLINK-SPEC-0011.yaml) | exercised | [Lane](adoption.md) | The application opted into one read port, typed roles and a bound test in `LaneChecks`. The unbound obligation remained visible. |
| [SPECLINK-SPEC-0011#/acceptance/2](../../drafts/SPECLINK-SPEC-0011.yaml) | exercised | [Installation](core-6.md) | The client fetched a pinned Developer kit inside its own project. Neither Host nor its setup script was installed. Replaying the operation needed no service. |

### Core 3 · Swift observation

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0012#/acceptance/0](../../drafts/SPECLINK-SPEC-0012.yaml) | exercised | [Projection](core-3.md) | The masked call records codes 1, 2, 1 from the actual decision, post-binding argument and return. Each point has a separate identifier. |
| [SPECLINK-SPEC-0012#/acceptance/1](../../drafts/SPECLINK-SPEC-0012.yaml) | exercised | [Isolation](core-3.md) | Actor-isolated execution and throwing stages preserved behavior. A cancelled consumer can propagate cancellation or finish, according to the application. |
| [SPECLINK-SPEC-0012#/acceptance/2](../../drafts/SPECLINK-SPEC-0012.yaml) | exercised | [Concurrency](core-3.md) | Two equal calls resumed in reverse order. A task group produced 64 independent triples. Reusing the operation did not collapse distinct call IDs. |
| [SPECLINK-SPEC-0012#/acceptance/3](../../drafts/SPECLINK-SPEC-0012.yaml) | exercised | [Lost input](core-3.md) | Throws omit later points. Rejecting the input yields a missing event while the application returns. Only projected codes leave the API. The caller must supply prompt callbacks. |

### Core 4 · Bindings and tests

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0013#/acceptance/0](../../drafts/SPECLINK-SPEC-0013.yaml) | exercised | [Projection](core-4.md) | Rebuilding the Lane catalog reproduces its bytes. Changing a pin, role, binding, profile or required contract is rejected. A local projection cannot discard a contract. |
| [SPECLINK-SPEC-0013#/acceptance/1](../../drafts/SPECLINK-SPEC-0013.yaml) | exercised | [Port](core-4.md) | Generated reads compile. Writes and using an argument reference at a decision site fail compilation. The versioned Route example still passes. |
| [SPECLINK-SPEC-0013#/acceptance/2](../../drafts/SPECLINK-SPEC-0013.yaml) | exercised | [Native BDD](core-4.md) | SpecGraph reads `bdd_scenarios_v1`. A separate pinned declaration supplies `roads.read`. Missing, mixed, stale and inline capability sources fail. |
| [SPECLINK-SPEC-0013#/acceptance/3](../../drafts/SPECLINK-SPEC-0013.yaml) | exercised | [Membership](core-4.md) | Changing `LaneChecks` to `NewLaneChecks` while keeping the path invalidated the match. An earlier package description could not reuse the old snapshot either. |
| [SPECLINK-SPEC-0013#/acceptance/4](../../drafts/SPECLINK-SPEC-0013.yaml) | exercised | [Test identity](core-4.md) | The bound test passed, failed or had no result depending on the attempt. A second obligation remained unbound. An unrelated suite could not satisfy the binding. |

### Core 5 · Packaging

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0014#/acceptance/0](../../drafts/SPECLINK-SPEC-0014.yaml) | exercised | [Runtime](core-5.md) | Two external Git clients started with empty caches. Both built the runtime-only call with no patch, local dependency or preparation step. |
| [SPECLINK-SPEC-0014#/acceptance/1](../../drafts/SPECLINK-SPEC-0014.yaml) | exercised | [Package graph](adoption.md) | SwiftPM selected only the runtime initially. Adding the separately resolved Developer package kept one shared runtime checkout. |
| [SPECLINK-SPEC-0014#/acceptance/2](../../drafts/SPECLINK-SPEC-0014.yaml) | exercised | [Offline call](core-5.md) | The retained toolchain and dependency graph identify the build. Recording off and on both returned 42 with networking denied to the executable. |
| [SPECLINK-SPEC-0014#/acceptance/3](../../drafts/SPECLINK-SPEC-0014.yaml) | exercised | [Second installation](core-5.md) | The second fresh installation reproduced the result. Platform support, notices and the macro re-export remain separate release checks. |

### Core 6 · Independent trial

| Criterion | Review | Record | Observation and limit |
| --- | --- | --- | --- |
| [SPECLINK-SPEC-0015#/acceptance/0](../../drafts/SPECLINK-SPEC-0015.yaml) | exercised | [Source freeze](core-6.md) | The separate client owns its criterion, symbols and comparison. No change to the shared verifier was needed. Two packaging layouts used identical verifier sources. |
| [SPECLINK-SPEC-0015#/acceptance/1](../../drafts/SPECLINK-SPEC-0015.yaml) | exercised | [Three calls](core-6.md) | Three distinct predeclared requests yielded `consistent`, `inconsistent` at the argument and `missing_evidence` at the argument, respectively. |
| [SPECLINK-SPEC-0015#/acceptance/2](../../drafts/SPECLINK-SPEC-0015.yaml) | exercised | [Independence](core-6.md) | The mark was EXPRESS with and without recording. The bound test passed and the filtered run gave `no_result`. Neither changed the use finding or admitted it. |
| [SPECLINK-SPEC-0015#/acceptance/3](../../drafts/SPECLINK-SPEC-0015.yaml) | partial | [Offline replay](core-6.md) | A second directory and isolated processes reproduced the same sealed reports. An independent human has yet to replay that capture. |
| [SPECLINK-SPEC-0015#/acceptance/4](../../drafts/SPECLINK-SPEC-0015.yaml) | exercised | [Control cases](core-6.md) | Both CLI builds agreed on 14 retained Route and Supervisor cases. Replacing the recorded parcel report failed replay even with a recomputed file list. |

## Additional controls for this review

**Test module identity.** In a disposable copy of the installed Lane app,
run the full suite with `LaneChecks` and retain its package description,
snapshot and XML. Rename only the test target to `NewLaneChecks` and give
it the explicit path `Tests/LaneChecks`. Keep the Swift source and catalog
unchanged. The [client reader](../../../../Sources/SpecIndex/ClientCommand.swift)
refused both a new snapshot and the previous result with the new SwiftPM
description. With the old description the changed manifest invalidated
the previous snapshot. All three calls returned 1 with empty stdout.

**Observation scope.** The [legacy five-event journal](inventory.md#two-findings-in-one-operation)
and the new six-event plan have different pins. A legacy output comparison
may succeed under its own profile. It cannot supply evidence for an unobserved
input. The stronger check was exercised by removing the input from a properly
pinned operation. No general conversion between profiles was tested.

**What remains separate.** Compiling the typed ports restricts access through
those dependencies. Global APIs remain reachable. Local test reports and
operation reports answer separate questions. A test result alone cannot prove
a handoff. The manifest identifies the retained bytes under a trusted digest.
Producer authenticity, authorization, release review, optional telemetry and
product views are outside this exercise.
