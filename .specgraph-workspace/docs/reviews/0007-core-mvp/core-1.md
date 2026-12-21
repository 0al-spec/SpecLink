# Core 1 · Read one decision and all its findings

[Draft criterion set](../../drafts/SPECLINK-SPEC-0009.yaml) · [Baseline](inventory.md#two-findings-in-one-operation) · [Roadmap](../../proposals/0007-core-mvp.md)

The route rule picks the coast. The consumer receives the valley. Its return
still says coast. A reader of the return alone would miss the substitution.
If the return disappears as well, the handoff remains independently checkable.

## Reproduce the three cases

Run the [local check](../../../../Tools/check.sh) from the repository root,
after [preparing the checkout](../../../../README.md). Use the fresh directory
printed by that invocation. The script changes copies after the demo finishes.

| File inside the run's `observed` directory | What the product owner can conclude |
| --- | --- |
| `complete.v1.json` | The consumer received coast and the response returned coast. |
| `masked.v1.json` | The selected value and return agree. The consumer received valley. |
| `mixed-gap.v1.json` | The consumer received valley. There is no observation of the return. |
| `missing.v1.json` | Input agrees. The return is missing. |
| `absence.v1.json` | The rule found no route and the application reported that result. |

The command below replays the mixed case. Set `run` to the printed run
directory. The expected exit is 1. The JSON goes to standard output.

```sh
bin="$(swift build --package-path Host --show-bin-path)"
example=Examples/Route
set -- "$run"/observed/selected.*
[ "$#" = 1 ] && [ -d "$1" ] || exit 1
"$bin/spec-index" --report-use "$example/Workspace" "$example/Observed/passport.json" \
    "$example/mapping.json" "$1/request.json" "$example/Observed/plan.json" \
    "$1"/trace/event-[1234].json "$run/observed/substituted.json"
```

## Read the result

`SelectionUse.report` and the command above use [one schema](../../../../Sources/SpecEvidence/UseReport.swift).
Version 1 retains the profile, scope, criterion, binding, contract, original
request and plan digests, passport identity, operation, revision, artifact
and delivery in `context`. Event references and hashes are in producer order.
`lastObserved` names the last available role, even after a gap. With no events
the field is absent. A reference alone never establishes a value comparison.

`matches` shows positive comparisons from the profile's display vocabulary.
`findings` names the sequence, boundary and reason. A different declared
component is safe to show. Out-of-vocabulary values, foreign link IDs and raw
application output stay out of the comparison. Identifiers and pins are local
metadata. Review them before sharing any report.

| Outcome | Exit | Evidence requirement |
| --- | --- | --- |
| `consistent` | 0 | All required checks succeeded in this scope. |
| `inconsistent` | 1 | At least one proven contradiction, even if another observation is missing. |
| `missing_evidence` | 2 | A required event, attribute or retained artifact is absent. |
| `stale` | 3 | The Supervisor refused a changed state, including a recorded exit 2 and retained empty stdout. |
| `unsupported` | 4 | The host lacks the requested profile. It never opened the journal. |

The first route reader exercises four outcomes. The Supervisor test adapter
exercises refusal checks against a separate retained terminal and output.
The public host for both profiles belongs to [Core 2](../../drafts/SPECLINK-SPEC-0010.yaml).

A malformed request, unreadable input or invalid event identity exits 1 with
no JSON verdict. A broken link within an identified operation is a finding.
Values downstream of that link are withheld. The existing verification commands
retain their original success output and failure behavior.

## Verification boundaries

- [Route tests](../../../../Tests/SpecLinkTests/ObservedUseTests.swift)
  cover permuted input, identity rejection, redaction, conflicts after a gap
  and an unknown prefix that would change the first match.
- [CLI controls](../../../../Tools/check-use.sh) exercise fresh, repeated and
  no-route calls with both readers. The mixed reports must be byte-identical
  after permuting input.
- [Supervisor tests](../../../../Tests/SpecLinkTests/SupervisorPromptTests.swift)
  exercise stale, missing and leaked bytes. The optional eight-operation
  capture requires the [separate pilot](../../../../Experiments/SupervisorPrompt/README.md).

All conclusions remain provider-reported. Admission is unevaluated. A matching
return cannot rule out independent recomputation. This record supplies review
material for a draft, without changing its lifecycle.
