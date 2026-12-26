# M4 · A correct route can hide a write

Can the selector return `coast` while an adapter closes that very road?
The [M4 pilot](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0028.yaml)
forbids writing road state during a synchronous operation that calls
[`CheckedRouteSelector`](../../Sources/RouteContracts/RouteContracts.swift) once.
The selector uses a snapshot taken while `coast` is open. The
[adapter](Pilot.swift) can write after capture, so the selected route still
agrees with the snapshot. The [observer](Boundary.swift) separately compares
the live state of the protected road immediately before and after the
dependency consumer runs.

## Run from the SpecLink root

Use Swift 6.4, Python 3 and the [Host prerequisites](../../README.md#запуск-инструментов-разработки).

```sh
sh Tools/prepare.sh
sh Tools/check.sh --expect-fixture full
sh Tools/check.sh --expect-fixture filtered --filter picksFirstAvailable
```

Each [`check.sh`](../../Tools/check.sh) invocation prints a fresh
`.evidence/run.*` directory. Open `effects/report.json` in the **full** run.
The [Swift CI workflow](../../.github/workflows/swift.yml) uses the same two
commands. Only `full` runs the [effects checks](../../Tools/check-effects.py).
It fails on an unexpected compiler diagnostic or a mismatch in the six calls.
The filtered run skips M4 and produces no effects report.

Swapping the two criteria in 0028 would change the meaning of
`/acceptance/0` and `/acceptance/1`. The runner checks the SHA-256 of the
exact YAML bytes before executing the pilot. A stale pin stops the run
without producing an effects report. After any revision, check each
criterion against its cases and compiler controls in `Tools/check-effects.py`.
Correct the mappings as needed before updating the pin.

## Check the generated port

For `/acceptance/0`, the original consumer type-checks with
`RouteSpec.SelectionDependencies`. Two negative controls change one line
each. Inspect the corresponding Swift files and compiler logs in `effects/`.

| Control | Attempt | Expected diagnostic |
| --- | --- | --- |
| `absent-port` | `dependencies.writer.close(.coast)` | The dependencies have no `writer` member. |
| `read-only` | `dependencies.roads.close(.coast)` | The road reader has no `close` member. |

The restriction applies to access through those dependencies. In `global`,
the same consumer directly calls `closeGlobalRoad()` inside the observed
operation, then invokes the selector with a passive adapter. In `hidden`,
the adapter writes to a separate store after it captures the snapshot.

## Compare the six calls

Each call returns `coast` with `routeAgrees` set to `true`. Match each
`effects/observations.json` row to the separate `effects/witness.json` row
by case and `operationID`. The test witness counts one entry and one snapshot
per call. Its write counts are unavailable to the observer.

The selector emits its entry probe before requesting the snapshot.
For `global`, the witness must count one global write at that probe
(`globalChangesAtEntry`) and one in total (`globalChanges`). Moving the
write into the adapter callback would give zero at entry and fail the trial.
Every other case requires zero global writes at both points.

| Call | Observer comparison | Writes counted by the test witness |
| --- | --- | --- |
| `unchanged` | `endpoints_equal` | None |
| `global` | `endpoints_equal` | One to the global road |
| `adapter` | `changed` | One to close the protected road |
| `hidden` | `endpoints_equal` | One to another store inside the adapter |
| `restored` | `endpoints_equal` | Two to close and reopen the protected road |
| `unavailable` | `uncovered` | One to close the protected road with no endpoint observations |

For `/acceptance/1`, compare `adapter` with `unchanged`. The expected
`changed` diagnostic flags the violation even with the correct route.
It leaves the write in place. Equal endpoints can hide intervening writes,
as `restored` shows. The report also leaves global calls, adapter internals
and other stores uncovered.

Node 0028 reached [`reviewed`](../../.specgraph-workspace/docs/reviews/m3-m4-lifecycle.md) with `gate_state: none`.
The diagnostic report is `provider_reported` with admission `not_evaluated`.
