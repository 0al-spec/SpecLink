# Lane · SwiftPM bindings for a local criterion

A visitor presents a pass. The rule chooses a queue, the binding prepares the
argument and the display returns the lane. The project has one local criterion,
`queue-choice`, and two test obligations. Only `validPass` has a test.

To start with just the application and then add the bound test, follow the
[developer package trial](../../Developer/README.md). Its two manifest
templates and lock files are under [Adoption](Adoption). Both variants
use the same [lane policy](Sources/LaneKit/Policy.swift). The second
also takes a read-only pass dependency through the generated API.

To exercise additional failure controls from a prepared SpecLink checkout, build `spec-index` and `spec-catalog`.
In the following shell example set `work` to a private writable directory.
Use separate build directories for the host and the disposable client.

```sh
bin="$(swift build --package-path Host --show-bin-path)"
sh Tools/check-client.sh "$bin" "$work/lane"
```

This copies the fixture, runs all tests, filters out `directsValidPass` and then
breaks its expectation in the copy. The last case changes the binding and tries
to reuse the earlier report. The original files are untouched.

| LaneChecks selection | validPass | expiredPass |
| --- | --- | --- |
| Full | passed | missing_binding |
| Only anotherTest | no_result | missing_binding |
| Wrong expected queue | failed | missing_binding |
| Changed binding after capture | Report rejected | Report rejected |

## Use BDD scenarios in the same test target

[Scenarios](Adoption/Scenarios) adds two Swift tests and a synthetic
SpecGraph node to a disposable Lane client. The node lives outside the
SpecLink project graph. `@SpecObject(LaneSpec.choose)` uses the same
implementation in both trials.

From the SpecLink root, choose a new working directory outside the checkout.

```sh
work=$(mktemp -d)
python3 -B Tools/check-scenario-client.py "$work/trial" \
  --scratch-path "$work/build" --cache-path "$work/cache"
```

The [client manifest](Adoption/Scenarios/Package.swift.in) attaches
`GenerateSpecScenarios` to `LaneChecks`. A filter that runs only
`validPassChoosesPriority` exercises `LaneSpec.scenarios.validPass`.
The independent `LaneSpec.validPass` obligation stays at `no_result`.
See the [generator guide](../../Developer/README.md#generate-test-keys-for-a-specobject).

## Bring your own package

The example imports the prepared host through a local SwiftPM dependency.
The plugin reads a checked-in `Catalog.json`. Regenerate only after reviewing
the local passport, use plan and Swift mapping. Verify before running tests.

```sh
cd Examples/Lane
"$bin/spec-catalog" generate-local passport.json plan.json mapping.json Catalog.json
"$bin/spec-catalog" verify-local passport.json plan.json mapping.json Catalog.json
sh ../../Tools/run-client-tests.sh "$bin" "$PWD" "$work/attempt"
```

`mapping.json` selects one local binding, criterion, profile, revision,
role fields, link attributes, test module and exact capabilities. The plan
pins the passport. The mapping pins the plan. The generated snapshot records
all three byte identities. A selected external contract requires its own reader.
The local generator never resolves it implicitly.

The generated `LaneSpec` exposes a read-only `PassReading` dependency, a
typed reference per call boundary and test keys. The compiler controls in
[check-injection.sh](../../Tools/check-injection.sh) try to revoke a pass
and use an argument reference as a decision reference. Both must fail.
These ports constrain the generated dependency surface only.

The launcher verifies the catalog against original files before and after
the run. It pins the SwiftPM description, manifest, catalog, selected source
bytes and syntactic links. A separate run directory prevents accidental
reuse. The verifier matches the implementation anchor and top-level role
functions to one library or executable and checks top-level Swift Testing
functions in the selected test module. Parameterized and nested tests,
multiple implementation targets and renamed Swift modules are outside this
profile. The index is syntactic. Run it on trusted Swift packages.

The report retains the source snapshot and xUnit digests. The tool returns
the test runner's exit code even when it produced a report for a failure.
A test result cannot establish runtime use, authentic execution or admission.
