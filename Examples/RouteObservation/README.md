# M3 · Observe a Route decision and its consumer

Can a correct return hide a wrong argument? The [M3 pilot](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0027.yaml)
compares a generated Swift adapter with an explicit call to `DecisionFlow.observe`.
Both paths run the same synchronous [Route functions](Sources/RouteObservation/Route.swift).
In the `masked` case the decision and return are both `coast`, yet the consumer
receives `valley`.

## Run from the SpecLink root

Use Swift 6.4, Python 3 and access to the dependencies pinned in
[Developer/Package.resolved](../../Developer/Package.resolved).
Choose a fresh directory for each run.

```sh
work="$(mktemp -d)/observations"
python3 -B Tools/check-flow.py "$work"
reports="$work/Examples/RouteObservation"
python3 -m json.tool "$reports/explicit-masked.json"
python3 -m json.tool "$reports/generated-masked.json"
```

The [runner](../../Tools/check-flow.py) copies the fixture, builds `spec-catalog`
and uses [passport.json](passport.json), [plan.json](plan.json) and
[mapping.json](mapping.json) to generate the catalog and adapter. The fixture
uses the SHA-1 of the local `Route.swift` bytes as its `revision`. This value
does not identify a Git commit.

The runner first compiles an adapter generated for a different site name
against the current catalog. It requires `.staleCatalog` before the Route call,
then regenerates and builds the matching adapter for the comparison.

Inspect `$reports/Sources/RouteObservation/Adapter.generated.swift` for the
generated code. SwiftPM uses the work directory by default. Use `--scratch-path`
and `--cache-path` to select a separate build directory and cache.

## Read the reports

Each row below has two reports, `explicit-<case>.json` and `generated-<case>.json`.
Compare `matches` and `findings` across the pair. Each call has its own
identities. A successful run includes the expected contradictions and gap.

| Case | Decision → consumer input → return | Expected report |
| --- | --- | --- |
| `match` | coast → coast → coast | `consistent` |
| `alternate` | valley → valley → valley | `consistent` |
| `masked` | coast → valley → coast | `inconsistent` at `consumer_input` |
| `output` | coast → coast → valley | `inconsistent` at `output` |
| `gap` | coast → missing → coast | `missing_evidence` at `consumer_input` |

For `masked` and `output`, the first finding shows `expected` as `coast` and
`observed` as `valley`. Check `field` for the value that changed,
`received_route` in `masked` and `returned_route` in `output`.
For `gap`, the [trial](Sources/RouteObservation/Trial.swift) removes only the
input observation from `masked`. The retained return still refers to that
missing input. Look for `missing_event` at sequence 2. The return alone
cannot establish what the consumer received.

The trial also repeats `masked` with recording off. Check the two `off`
lines in the console. Both consumers receive `valley` and return `coast`
with zero projections and zero samples. This check produces no JSON report.

## Scope of the result

The [local verifier](Sources/RouteObservation/Review.swift) checks the
`route-selection` criterion under `observed_use`. The fixture supplies the
selected route directly. Checking whether it was the first passable route
on an open road belongs to [M2](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0026.yaml).
Reports remain `provider_reported` with admission `not_evaluated`.
