# Add local checks to a Swift application

Use this package when an application already has a working rule and now
needs typed passport references, test bindings or a verification host.
For recording a call alone, keep the [runtime](../Package.swift) as the only
dependency. [Host](../Host/Package.swift) also contains repository tests and
the Route example with its pinned SpecificationCore dependency. The developer
package uses the same tool sources and has no dependency on that example.

## Install

Use Swift 6.4. Take a trusted SpecLink source archive at the revision you
reviewed, preserving its symbolic links. Extract it as `Toolchain` inside
your project, or point the path below to an installed copy. Keep
`Developer` beside `Sources` and `Plugins`. The package reads those two
directories and its own manifest, lock and `Tests` directory. It does not need a Git checkout,
a sibling repository, `Tools/prepare.sh` or a SpecGraph service.

The following declarations are from the [Lane client](../Examples/Lane/Adoption/Developer.swift.in).
The app and the [tool package](Package.swift) use the same Git URL and
revision for the runtime. Check the pin in the Developer manifest from
your archive before adding the dependency to your app.

```swift
dependencies: [
    .package(url: "https://github.com/0al-spec/SpecLink.git",
             revision: "d2f1b78d021ed47392e5c1f9238ee489efe5ab6d"),
    .package(name: "Tools", path: "Toolchain/Developer")
]
```

| Consumer | SwiftPM product | Purpose |
| --- | --- | --- |
| Application | `SpecLinkRuntime` from `SpecLink` | Record the linked decision, input and return, or check an observed effect |
| Target opting into macros | `SpecLink` and plugin `GenerateSpecCatalog` from `Tools` | Compile typed references from a reviewed Catalog.json |
| Swift Testing target | `SpecTesting` from `Tools` | Attach an obligation to a test |
| Swift Testing target with BDD | `GenerateSpecScenarios` from `Tools` | Generate scenario keys in the test module |
| Review executable | `SpecEvidence` from `Tools` | Compare a retained operation locally |

Resolve and retain the application's own `Package.resolved`. A dependency's
lock alone does not pin the consuming package. Build the CLI from the
tool package using its own lock. From the client root run

```sh
swift build --package-path Toolchain/Developer --force-resolved-versions --disable-experimental-prebuilts
bin=$(swift build --package-path Toolchain/Developer --show-bin-path)
"$bin/spec-catalog" verify-local passport.json plan.json mapping.json Catalog.json
swift test --force-resolved-versions --disable-experimental-prebuilts --disable-xctest
```

These commands expect a local FeaturePassport, a use plan, a Swift mapping
and an existing reviewed catalog. [Lane](../Examples/Lane/README.md)
describes generating the initial catalog. Keep compiler outputs and
recordings separate from the source bundle.

## Generate test keys for a SpecObject

The [Lane example](../Examples/Lane/Adoption/Scenarios) uses one binding twice.
`LaneSpec.validPass` names a test obligation. `LaneSpec.scenarios.validPass`
names a scenario in a SpecGraph node. Each has its own Swift type.

1. Place [SpecScenarios.json](../Examples/Lane/Adoption/Scenarios/SpecScenarios.json)
   next to the client manifest. Pin the node, passport and Swift source by
   relative path and SHA-256. Select the passport binding, element and
   criterion for the `@SpecObject` declaration.
2. Give each `specification.bdd_scenarios` entry a Swift member name and
   an acceptance pointer, in node order. The generator reads the ID,
   title and ordered steps from the pinned node. Review the mapping when
   a source changes, then refresh its digest.
3. Attach `.plugin(name: "GenerateSpecScenarios", package: "Tools")` to
   the [test target](../Examples/Lane/Adoption/Scenarios/Package.swift.in).
   Set `module` to extend a public namespace such as `LaneKit.LaneSpec`.
   Omit it to create a namespace inside the test target.

```swift
@Test(.verifies(LaneSpec.scenarios.validPass))
func validPassChoosesPriority() {
    let choose = ChooseLane(.init(pass: Reader()))
    #expect(showLane(bindLane(choose(7))) == "priority")
}
```

Run `"$bin/spec-scenarios" --explain SpecScenarios.json` to inspect the
binding before testing. The plugin writes Swift into the build directory.
The current descriptor selects one top-level struct, one `@SpecObject`
site and one instance `callAsFunction`. A regular client needs no journal.

`spec-index --client-snapshot` records `scenarioLinks` separately from
obligation links and pins the generator inputs in `scenarioSources`.
`--client-report` checks the same sources again. Running only the scenario
leaves the separate `LaneSpec.validPass` obligation at `no_result`.
See [the executable client check](../Tools/check-scenario-client.py).

A client with a reviewed Outcome map can instead select `outcome`.
[PlayerResume](../Examples/PlayerResume/SpecScenarios.json) binds a measured
case to one or more scenarios. Match `outcome.command` to the reviewed contract.
For `forwarded`, pin the Swift device implementation. The reader checks its
instance `perform` method and parses the same generated `@SpecObject` command
as the build tool. For `custom`, pin the authored command itself. Both modes
use only `profile` and `passportDigest` in each selector. A legacy descriptor
without command ownership still requires a handwritten declaration and
the matching historical contract. See [the offline comparison inputs](../Experiments/OutcomeHistory/README.md#bdd-scenarios).

## Check the first effect

The [runtime client](https://github.com/0al-spec/SpecLink/blob/d2f1b78d021ed47392e5c1f9238ee489efe5ab6d/Examples/RuntimeClient/Run.swift)
models a turnstile that can accept an unlock command while its latch stays
locked. It uses [`OutcomeCheck`](https://github.com/0al-spec/SpecLink/blob/d2f1b78d021ed47392e5c1f9238ee489efe5ab6d/Sources/SpecLinkRuntime/OutcomeCheck.swift)
from the same `SpecLinkRuntime` revision as [Lane](#install).
Fix the expected state before the call and read the latch independently.
Never infer its state from the command's return value.

```swift
var normal = Turnstile(operation: 1)
let opened = OutcomeCheck(scope: normal.operation, target: Turnstile.Latch.open)
normal.requestPassage()
let success = try opened.check([normal.observe(.first)]) // .met
```

The trusted observer assigns each reading its operation scope and slot.
For a jammed latch, `try blocked.check([first, later])` returns
`.violated(.locked)` even if the later reading shows an open latch.
With only `[later]`, the result is `.unknown`. A foreign reading anywhere
throws `OutcomeError.scopeMismatch`. Use `check([], availability: .disabled)`
only with independent confirmation that the feature was off. This returns
`.unavailable`.

For a domain comparison, supply a rule to `OutcomeCheck(scope:target:rule:)`.
[PlayerResume](../Experiments/PlayerResume/Sources/ResumeOutcome/main.swift)
requires the first frame to show the requested video within 500 ms of the
expected media time, inclusive. The caller supplies the frame observation
and fixes the expected position independently. The
[comparison with Python](../.specgraph-workspace/docs/reviews/player-resume-outcome.md)
shows where both readers agree and which inputs they share.

## Generate a flow around @SpecObject

[SpecObjectFlow](../Experiments/SpecObjectFlow/README.md) declares a binding that prepares
the consumer input. Use the existing SDK macro on the author's binding. The v7 passport
adds a distinct implementation element for that method. The mapping assigns its read port.
The macro supplies private dependencies and records entry. The source indexer generates
the actual decision, binding, consumer and output calls.

To run just the SDK client from a SpecLink checkout use

~~~sh
WORK="$(mktemp -d)/flow"
python3 -B -m Experiments.FlowChecks "$WORK" --suite primary
~~~

The [full local command](../Experiments/FlowChecks/README.md)
also builds the indexed reference and two isolated plugin comparisons.


Run `"$bin/spec-index" --emit-flow --help` for the invocation. The indexer follows
the selected catalog roles into the SwiftPM target. The decision function supplies
the request and decision types. The consumer supplies its argument type. The output
function supplies its return type. Open the header of `Flow.generated.swift` to find
each source symbol, then follow the three private function references through the
call. The author still chooses the input member, read port, provider and expectations.
[BoundDispatch](../Examples/BoundDispatch/README.md) shows the complete client and
a type-correct projection that hides a changed argument.

For a local v7 binding owner, [TicketGate](../Experiments/TicketGate/README.md)
shows when to add `@Consumes` to the consumer or `@Produces` to the output
function. These optional annotations let the indexer catch a different input
member or output function even when the types still match. The generated
flow remains responsible for recording.

For a local v7 client with both markers, run
`"$bin/spec-index" --emit-consumer-checks --help` to generate tests that
vary the decision and one additional field independently. The
[TicketGate replay](../Experiments/TicketGate/README.md#consumer-checks)
shows a controller that follows the sign instead of the access decision.
Its ordinary examples pass. The two conflicting inputs expose it.

## Follow an asynchronous decision

Keep the [producer](../Examples/Lane/Adoption/DeliveryTrial.swift) on
`SpecLinkRuntime` alone. A separate [reader](../Examples/Lane/Adoption/DeliveryReader.swift)
needs only `SpecEvidence`. The application owns its FeaturePassport, its projections
and a private queue for observations.

1. Select one criterion and one local binding. Map the five roles in
   [the plan](../Examples/Lane/Adoption/delivery_fixture.py) to the application's
   own element and probe IDs. Assign a fresh run ID for each execution. Pin
   the exact plan bytes as `sha256:<lowercase hex>` independently of the journal.
2. Bind a `DeliveryMessage` to the actual payload in `DeliveryRecording.send`.
   Carry it across the queue. Record a read before filtering and carry that
   `DeliveryRead` through any deferred work. Enter the handler using the
   receiver's own identity. Record the executed branch with `write()` or
   `refuse()`. A successful send only confirms queue acceptance.
3. Encode `DeliveryJournal(events: events)` with `JSONEncoder`. Hand these
   bytes directly to the reader. The reader resolves the passport, binding,
   five required probes and pinned plan before calling the journal closure.

```swift
import Foundation
import SpecEvidence

let report = try ReceiverPlan.review(
    passport: passportBytes, plan: planBytes, digest: expectedPlanDigest,
    journal: { try Data(contentsOf: journalURL) }
)
let output = try report.json()
```

For an in-memory producer, pass a `DeliveryJournal` through the
`observations:` closure. Use the byte overload for retained files so
duplicate and unexpected keys can be checked before the original representation
is lost. A malformed request throws and produces no verdict. For a valid
request inspect `report.status`, each job's `findings`, and `report.unlinked`.

The adoption trial sends the same lane number in four independent executions.
Each send succeeds and the display writes lane 2 once. The report counts
only writes linked to the requested job.

| Observation | Status | Linked writes | First finding |
| --- | --- | ---: | --- |
| Token reaches the assigned display | `consistent` | 1 | None |
| Deferred work loses its read reference | `missing_evidence` | 0 | Missing entry |
| A different display writes the lane | `inconsistent` | 1 | Wrong receiver |
| The observer drops the final write record | `missing_evidence` | 0 | Missing effect |

[Receiver rules and limits](../Design/DecisionUse/AsyncDelivery.md#application-owned-passports)
describe the profile and its trust boundary. The result is local and
`provider_reported`. Admission remains `not_evaluated`.

### Use the installed reader

The `spec-index` executable in Developer can review the same files directly.
Set `EXPECTED_PLAN_SHA256` to the digest retained when the plan was approved.
Use the executable built in [Install](#install).

```sh
"$bin/spec-index" --report-delivery passport.json plan.json \
    "${EXPECTED_PLAN_SHA256:?supply the pinned sha256 digest}" journal.json
```

A valid review writes one JSON report to stdout. Exit code 0 means
`consistent`, 1 with a report means `inconsistent`, and 2 means
`missing_evidence`. An invalid request or unreadable input exits with 1,
an empty stdout and a generic diagnostic on stderr. Check for a report
before interpreting the outcome. The adoption trial checks the installed
command's output byte for byte against the independent Swift reader.

## Read Supervisor evidence

The `terminal` and `stdout` closures of `UseVerifier.supervisor` now return
`EvidenceFile`. This is a source-breaking change from `Data?`. For in-memory
inputs replace a byte return with `.retained(bytes)` and a known absence
with `.missing`. A custom reader can still throw. The report schema and the
`spec-index --report-prompt` command are unchanged.

The [PromptReader executable](../Examples/Lane/Adoption/PromptReader.swift)
uses a local file reader inside each closure. This keeps reads lazy.

```swift
let report = try UseVerifier.supervisor(
    task: task, passport: passport, usePlan: plan,
    environment: environment, request: request, observations: { events },
    terminal: { try EvidenceFile(contentsOf: terminalURL) },
    stdout: { try EvidenceFile(contentsOf: stdoutURL) }
)
```

For a linked refusal with matching terminal and event records, the same
client call distinguishes the following cases.

| Input for stdout | Outcome | What the report can establish |
| --- | --- | --- |
| Retained empty file | `stale` | The retained zero-byte output corroborates the refusal. |
| Missing file | `missing_evidence` | The claimed silence lacks a file. No stdout artifact is added. |
| Retained nonempty file | `inconsistent` | The file contradicts the refusal. |
| Directory or failed read | Error | No report is produced. |

Only a file-not-found error maps to `.missing` in the local reader. A
malformed terminal also throws. A missing terminal still allows the verifier
to compare a linked emission with the original task. Supply the task
independently of that emission.

## Respond to a use report

Call `report.respond(using: NextAction())` to run exactly one method on
a client-defined [UseResponse](../Sources/SpecEvidence/UseResponse.swift).
The client chooses the return type and the consequence. Each method receives
the whole report. A contradiction outranks a gap, followed by an unsupported
profile and a corroborated refusal. Agreement requires no findings.

[PromptReader](../Examples/Lane/Adoption/PromptReader.swift) prints JSON by
default. Pass `--next-action` before the same paths to print a recommendation.
The [CLI](../Sources/SpecIndex/UseReportCommand.swift) uses a different
response for its existing exit codes.

| JSON status | PromptReader advice | CLI exit |
| --- | --- | ---: |
| `consistent` | `review-for-admission` | 0 |
| `inconsistent` | `investigate-contradiction` | 1 |
| `missing_evidence` | `recover-evidence` | 2 |
| `stale` | `refresh-preview` | 3 |
| `unsupported` | `select-supported-profile` | 4 |

Advice never starts a run or grants admission. Failed reads produce no
advice. `UseReport.Status` is now a value with named constants. String encoding,
`rawValue`, equality and hashing remain available. Clients using exhaustive
enum switches or `init(rawValue:)` must migrate. A report's outcome is
computed from its findings.

### How reasons affect the result

Each [finding reason](../Sources/SpecEvidence/UseReport.swift) contributes
one outcome to the report. Combining findings preserves the stronger
outcome and keeps every reported finding available to the client.

| Reason identifiers | Contribution |
| --- | --- |
| `missing_event`, `missing_field`, `missing_file` | `missing_evidence` |
| `mismatch`, `invalid_value`, `broken_link`, `leaked_output` | `inconsistent` |
| `stale_refusal` | `stale` |
| `unsupported_profile` | `unsupported` |

For example, removing the predecessor reference leaves a gap. Naming
the wrong predecessor establishes a contradiction. PromptReader can
recommend different actions through the same response object in both cases.

`UseFinding.Reason` now uses named values instead of an enum. Equality,
hashing, `rawValue` and JSON identifiers remain available. Migrate exhaustive
reason switches and raw-value initializers. Use `report.respond(using:)` for
the overall response and individual reason identities for diagnostics.

## Repeat the adoption trial

From the SpecLink source root with Python 3.9+, Git and Swift 6.4 run

```sh
work=$(mktemp -d)
python3 Tools/check-developer-install.py "$work/trial"
```

The driver creates one disposable client. It first runs the rule with a
[small manifest](../Examples/Lane/Adoption/Runtime.swift.in), then adds
the local catalog, a typed consumer and the bound test. Its second manifest
keeps the same direct Git dependency. The driver exercises the CLI and
checks the runtime checkout and lock files. It also builds `PromptReader`
as a separate executable with a single product dependency and tests the
four stdout cases above using a synthetic capture. The same app runs the
four delivery cases before and after adoption. The reader also checks a
journal against a different run. The driver stores the resolved graphs
and both test attempts in the destination. Only a successful trial writes
the top-level `report.json`.

A first dependency fetch needs network access. The driver disables Git
transports after resolution and reports the application network sandbox
separately. A matching demonstration output is an observation of these
two runs. Test results describe their own executions. Neither supplies
evidence admission or a release decision.
