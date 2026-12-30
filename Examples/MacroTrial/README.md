# M1 · One Route criterion, three Swift declarations

[SPECLINK-SPEC-0025](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0025.yaml)
defines the trial. The clients bind to a separate [Route scenario](../Route/Workspace/specs/nodes/DEMO-SPEC-0001.yaml),
`DEMO-SPEC-0001` / `DEMO-ROUTE-001`. The [passport](../Route/passport.json)
pins that YAML at `sha256:3ac2eca00e1f6aa0b36124ae80c7ff3e61d6096c3dbb83c425efc1a68bff83cf`.
Its `selection-binding` links the criterion `deterministic-selection` to the implementation.

## Run from the SpecLink root

Use Swift 6.4, Python 3.9 or later and access to the dependencies in
[Developer/Package.resolved](../../Developer/Package.resolved). Set `work` to an
existing writable directory outside the repository. The runner creates `m1`
and rejects an existing destination.

```sh
python3 -B Tools/check-macro-trial.py "$work/m1"
```

Optionally append `--cache-path "$swiftpm_cache"` to reuse a SwiftPM cache. By default the
[runner](../../Tools/check-macro-trial.py) puts the cache under the destination.
Use a new destination for each run.

The tools and three clients have separate package roots under `m1/Toolchain`.
Building these siblings sequentially keeps the compiler working directory stable
so SwiftPM can reuse compiled dependencies in the fresh `m1/build` scratch directory.
The runner prints elapsed time for the tools, then for each client including its checks.

The runner uses the same [function](Function.swift) for `@Implements` and
`@SpecScope`, then builds the [object](Object.swift) separately. Each copy
has its own catalog. Its passport points to [Roads.swift](Sources/RouteExample/Roads.swift)
for the road check and to the corresponding selection symbol. Each build runs the
[tests](Tests/RouteTests/Selection.swift) twice. After each selection,
[RouteDemo](Sources/RouteDemo/RouteDemo.swift) runs in a separate process
with a fresh operation ID and an active sink. With hills closed, the expected
return is `coast`.

## Debug a client

`m1/<style>/Client` links to that style's package. The demo and both tests compare
their compiled source paths and the Route library's source path with the expected
package root. The runner sets `SPECLINK_M1_CLIENT` to that root. For a manual run
it defaults to the current directory. Run the last client's products as follows.

```sh
cd -P "$work/m1/SpecObject/Client"
export SPECLINK_M1_CLIENT="$PWD"
m1_swift() {
  action=$1
  shift
  swift "$action" --scratch-path ../../build --cache-path ../../cache --force-resolved-versions \
    --disable-experimental-prebuilts --disable-build-manifest-caching -j 4 "$@"
}
m1_swift build
m1_swift test --disable-xctest
"$(m1_swift build --show-bin-path)/RouteDemo"
```

Use the same `--cache-path` as the runner if you supplied one. To revisit another
style, change `SpecObject` in the example and repeat the steps. The shared build
directory holds the most recently built client. Each style retains its original
reports under `m1/<style>/full` and `m1/<style>/filtered`.

## Read the four checks

The runner writes `$work/m1/report.json` after all checks complete. Under
`variants`, compare each build's `identity` and `links` with its two
`attempts`. The rows follow the zero-based acceptance indices of 0025.

| Index | Expected observation |
| --- | --- |
| 0 | `@Implements` indexes `selectRoute` at `RouteSpec.selection`. Both entry journals are empty even with the sink active. |
| 1 | `@SpecScope` on `selectRoute` and `@SpecObject` on `RouteSelector` each yield one entry per demo call at site 17. Check the object's `callAsFunction` symbol and match each operation ID to its demo output. |
| 2 | In each build, `picksFirstAvailable()` reports `passed` in the full run. With `--filter closedRoad` only `closedRoad()` runs. The `RouteSpec.firstAvailable` binding remains and its finding becomes `no_result`. |
| 3 | For both instrumented builds the runner changes the [mapping](../Route/mapping.json) code for `firstAvailable` from 31 to 34, keeping site 17. Replaying the full journal against this foreign catalog must make `spec-index` exit 1 with empty stdout and `entry.catalogDigest missing or stale` in `full/foreign.stderr`. |

For example, open `$work/m1/SpecScope/filtered/`. Compare `tests.xml`
with `report.json` for the test finding, then `demo.log` with
`entries.jsonl` for the raw call record. Compare the two catalog digests
in the summary under `identity` and `foreign`. The static build has no
entry to replay.

Expect one `passed` finding and two `missing_binding` findings in each
`full/report.json`. Both tests run, but only `picksFirstAvailable()`
binds to an obligation. Neither `noPath` nor `unchangedWorld` has a bound test.

The original Route composition declares three ordered `route-check`
invocations and one evaluation of `candidate-selection` by `route-output`.
This trial observes entry and prints the return. It does not trace each
attempt, measure the value received by a downstream consumer or establish
decision use. It does not verify the passport's full L6 evidence requirements.
The `local_pinned` report leaves admission `not_evaluated`.
