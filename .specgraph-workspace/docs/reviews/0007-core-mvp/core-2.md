# Core 2 · Verify what the consumer received

[Draft and acceptance criteria](../../drafts/SPECLINK-SPEC-0010.yaml) · [Versioned result](core-1.md) · [Roadmap](../../proposals/0007-core-mvp.md)

A team imports the SwiftPM library `SpecEvidence` in its verification host.
The host chooses one of three entry points. None starts the instrumented app.

| Public entry point | Independent expectation | Last observable boundary |
| --- | --- | --- |
| [UseVerifier.route](../../../../Sources/SpecEvidence/RouteReport.swift) | Planned order of route attempts, reviewed scenario, passport and source declarations | Returned candidate, or an explicit absence |
| [UseVerifier.supervisor](../../../../Sources/SpecEvidence/SupervisorProfile.swift) | Original task and run state, prepared before rendering | Bytes released by a full dry run, or an observed refusal |
| [UseVerifier.local](../../../../Sources/SpecEvidence/LocalUseProfile.swift) | Client-selected fields and host comparisons for a local criterion | Three linked projections, one each for decision, input and return |

All three use [the same replay](../../../../Sources/SpecEvidence/UseVerifier.swift).
First validate the request, pinned passport and plan, roles, required probes,
attribute declarations and consumes edges. An unavailable profile cannot
open observations. The reader checks original envelopes, delivery, operation,
identities, order and links before exposing each boundary to the comparison.
A gap or wrong reference prevents inference through it. The host supplies the
code. No observation registers or selects a function.

## Use an existing Supervisor capture

The [isolated experiment](../../../../Experiments/SupervisorPrompt/README.md#повторный-запуск)
produces `$trial/observations`. From the repository root, use the original
task for the fault case. Keep this file outside the sealed capture.

```sh
root="$trial/observations"
op="$root/wrong_goal"
profile=Design/DecisionUse
bin="$(swift build --package-path Host --show-bin-path)"
printf '%s\n' '{"id":"SG-SPEC-9001","title":"Prepare a receipt","goal":"List the returned items."}' > "$trial/task.json"
"$bin/spec-index" --report-prompt "$profile/supervisor-passport.json" \
    "$profile/supervisor-plan.json" "$root/environment.json" "$trial/task.json" \
    "$op/request.json" "$op/terminal.json" "$op/stdout" "$op"/event-*.json
```

This fault returns exit 1 with a JSON finding for `document.goal`. A consumer
of the library can use the same pinned data from memory.

```swift
import Foundation
import SpecEvidence

func verify(task: SupervisorTask, passport: Data, plan: Data, environment: Data,
            request: Data, events: [Data], terminal: EvidenceFile, stdout: EvidenceFile) throws -> UseReport {
    try UseVerifier.supervisor(task: task, passport: passport, usePlan: plan,
                               environment: environment, request: request,
                               observations: { events }, terminal: { terminal }, stdout: { stdout })
}
```

Use `.missing` for a known gap and `.retained(Data())` for observed zero bytes.
For local files, [PromptReader](../../../../Examples/Lane/Adoption/PromptReader.swift)
calls `try EvidenceFile(contentsOf: url)` inside each reader. The verifier
checks the terminal before it reads stdout. An invalid terminal or failed read
stops verification. A missing terminal leaves other observations available.

The SHA-256 digest of
the expected task uses sorted JSON keys and unescaped slashes. Artifact
hashes for terminal and stdout cover exact bytes. Verify the separate capture
manifest when testing the integrity of a retained experiment. A single-operation
reader does not certify the manifest, binary provenance or execution by an agent.

## Add a comparison without changing the verifier

[The public client test](../../../../Tests/SpecLinkTests/LocalProfileTests.swift)
projects a task ID into the three-role protocol. It compares the bound ID
case-insensitively. It exercises the extension point on synthetic data. Only
the built-in Supervisor profile also checks document structure and release.

A client provides a versioned `LocalUseProfile` with one declared field per
role and two link names. A field uses exact equality by default. A trusted
closure can supply a different comparison. Only values in its explicit
`display` set can appear in diagnostics. The profile omits raw values by default.
The request pins `operationID`, `artifactDigest`, `revision`, `delivery`,
`binding`, `criterion`, `usePlanDigest` and `expected` values for `decision`,
`consumer` and `output`. The plan pins the passport and assigns the roles.
A local binding must have no external contract references and no candidate
inputs. A caller requesting an external contract uses its provider adapter.

## What was verified

A separate SwiftPM executable importing only Foundation and SpecEvidence
read the retained wrong-goal run through a prepared local path dependency.
The Git installation trial is tracked by [Core 5](../../drafts/SPECLINK-SPEC-0014.yaml).
[Replay tests](../../../../Tests/SpecLinkTests/SupervisorPromptTests.swift)
check the 49 retained file hashes before assessing eight operations from
SpecGraph `a7531de82c0fd30160fd0c08c6c3cb76497c21b1`.

| Operation | Expected finding |
| --- | --- |
| `tied`, `restored`, `switched`, `revised` | `consistent` for the corresponding original task |
| `wrong_node` | `inconsistent` at `bound_id`, followed by document differences |
| `wrong_goal` | `inconsistent` at `document.goal` with identical ID and title |
| `change_during_render`, `switch_during_render` | `stale` with retained zero-byte stdout |
| Refusal without the stdout file | `missing_evidence` for stdout |
| Refusal with recomputed hashes for leaked bytes | `inconsistent` even when lengths agree |

`context.sources` lists declaration coverage per role. Swift resolution was
not requested by these readers. Python symbol resolution remains unsupported.
Those limits travel with the report. The scope is provider-reported observation
only. No capture, private request or acceptance decision is published here.
