# Which service reached the label renderer?

A priority parcel qualifies for express delivery. The rule chooses `express`.
A template can still print `EXPRESS` when the caller passes `standard`. Both
labels satisfy the [visible-output test](Tests/ParcelChecks/LabelTests.swift).
The [local criterion](passport.json) also asks about the handoff.

| Call | Chosen | Renderer argument observed | Returned mark | Finding |
| --- | --- | --- | --- | --- |
| Normal | express | express | EXPRESS | `consistent` |
| Binding fault plus template override | express | standard | EXPRESS | `inconsistent` at `consumer_input` |
| Recorder declines the input | express | missing | EXPRESS | `missing_evidence` at `consumer_input` |

In the third call the mark is visible to the caller. The verifier cannot
connect it to the decision through the missing event. None of these checks
establish shipment, delivery or producer authenticity.

## Repeat from a fresh directory

Use a trusted checkout, Swift 6.4, Python 3.9+ with its standard library,
Git with sparse checkout, a POSIX shell and shasum. The initial fetch needs a network.
From the repository root run

```sh
work=$(mktemp -d)
sh Examples/Dispatch/check.sh "$work/trial"
```

The script creates a separate SwiftPM application and fetches
[the pinned source kit](sdk-revision.txt) under its `Toolchain` directory.
A sparse checkout keeps the [Developer package](../../Developer/README.md),
its plugin, sources, notices and test launcher. The developer's Host,
Route and preparation script stay outside this installation. The driver
stages a copy of `Developer` beside `ParcelLabels`, with links back to the kit's
sources and plugins. These sibling package roots keep the compiler working directory
stable. The driver builds `spec-catalog` and `spec-index` before copying client sources.
It copies the tools and their resources to `trial/tools` and checks each file's
digest before and after capture. The kit, client and pinned test launcher share
the fresh `ParcelLabels/.build` scratch directory for this run so SwiftPM can reuse
compiled dependencies. The client and kit resolve the same eight Git pins. The tools
and the [runtime](../../README.md#установка-в-приложение) have separate
source revisions. The application opts into macros, test bindings and
a local verifier for this trial.

[trial.py](trial.py) checks the [source lock](source-lock.json), SwiftPM pins
and [generated catalog](Catalog.json). It runs the bound test and a filter
which excludes it. It writes three independent questions **before** launching
the application. Each request names the application binary, criterion and
[observation plan](plan.json). To inspect a single fault, open

```sh
run="$work/trial/run"
cat "$run/observations/masked/use.json"
cat "$run/observations/bound/report.json"
cat "$run/observations/filtered/report.json"
```

Look for `received_service` with `expected: express` and `observed: standard`.
The test results are `passed` and `no_result` respectively. A successful
script exit means all controls behaved as expected, including the fault.

## Who supplies the behavior?

- [ParcelKit](Sources/ParcelKit/Label.swift) defines the pure choice, binds
  the real `PrintJob` argument and calls `renderLabel`. The observation
  boundary is the `service` field of that argument and the returned mark.
- [ParcelRun](Sources/ParcelRun/Run.swift) projects bounded codes to the
  declared event fields. Its gap case declines the input during recording.
  It compares the same operation with instrumentation off and on.
- [ParcelReview](Sources/ParcelReview/Review.swift) supplies a trusted local
  profile to `UseVerifier.local`. The output comparison maps a service such
  as `express` to the printed word `EXPRESS`. A recording cannot supply code.
- [mapping.json](mapping.json) connects the local `priority-service` criterion,
  `service-binding` and the test obligation `DispatchSpec.priorityMark`. The
  SDK has no dispatch-specific branch. The build plugin reads a snapshot.

## Hand off for offline review

Keep the final `manifest` digest printed by capture in a separate trusted
record. Copy the entire `observations/` folder to a second location. Supply
the matching `reviewer/` directory from your own trusted build, including
its SwiftPM resources. Use the trusted copy of this script on a compatible
host. A manifest supplied by the producer alone cannot authenticate a binary.
Never run a program taken from an untrusted journal.

```sh
# Set evidence, pin and kit from the retained directory, separate record and trusted kit.
python3 -B Examples/Dispatch/trial.py replay "$evidence" "$pin" "$kit/parcel-review"
python3 -B Examples/Dispatch/check-replay.py "$evidence" "$pin" "$kit/parcel-review"
```

Replay verifies the file set, runs the verifier in a separate process on
each original request and checks the report bytes. It validates the retained
test digests and findings without rerunning Swift Testing. The second command
exercises missing resources, tampering and crossed operations on copies.
The Swift processes run with networking denied when macOS sandbox-exec is
available. Replay reports whether this restriction was applied.

Keep test logs and package descriptions local. They may contain absolute
paths. Retain trial data only within the passport policy. A fresh capture
creates new IDs, timestamps and digests. Compare findings across captures
and bytes within a single capture.

[First and second installations, controls and limits](../../.specgraph-workspace/docs/reviews/0007-core-mvp/core-6.md)
