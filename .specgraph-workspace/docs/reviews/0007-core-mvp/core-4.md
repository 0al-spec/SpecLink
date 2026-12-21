# Core 4 · From one criterion to a Swift call and a test

[Draft 0013](../../drafts/SPECLINK-SPEC-0013.yaml) · [Local client](../../../../Examples/Lane/README.md) · [Native reader check](../../../../Tools/check-native-bdd.py)

## What was checked

The Lane client uses `LaneKit` and `LaneChecks`. The selected local passport
criterion, plan digest, three elements, probe fields and mapping determine
the typed references. SwiftPM supplies the actual target membership. Each
test attempt starts in a new directory. The host compares the client inputs
and sources before and after the attempt.

| Client run | Bound obligation | Second obligation |
| --- | --- | --- |
| Normal | `passed` | `missing_binding` |
| Filter excludes the bound test | `no_result` | `missing_binding` |
| Changed assertion fails | `failed` with a failing process | `missing_binding` |
| Changed source binding after the run | Reject stale input | No report |

The compilation controls reject a write through the read-only dependency
and an input reference passed to a decision role. They cover generated
dependencies. They leave global APIs outside the model.

## One operation with a native SpecGraph scenario

The original Route declaration is a pinned v3 fixture. It carries the
SpecLink extension `requires` on a scenario. SpecGraph rejects that field.
The v5 path instead passes the original source to `load_native_bdd` under
`bdd_scenarios_v1` and compares its digest with the passport revision.
The language of the title and steps is irrelevant to the adapter.

For the native profile keep `id`, optional `scenario` and `steps` in the
scenario. Pin the resulting source bytes in the contract locator. Use this
separate capabilities document with the same revision.

```json
{
  "version": 1,
  "workspace": "route-demo",
  "node": "DEMO-SPEC-0001",
  "revision": "sha256:<digest of the native node bytes>",
  "scenario": "DEMO-ROUTE-001",
  "binding": "selection-binding",
  "criterion": "deterministic-selection",
  "element": "candidate-selection",
  "requires": ["roads.read"]
}
```

Add `"native": {"profile": "bdd_scenarios_v1", "capabilitiesDigest": "sha256:<digest of the capabilities file bytes>"}`
to the Swift mapping. Its `ports` must match exactly. Even an operation with
no ports supplies an explicit empty list. A missing file, stale digest, extra
port, different binding or inline `requires` stops the projection. Reusing
the legacy command with this mapping also fails.

```sh
# Run with a trusted interpreter and checkout selected by the operator.
"$bin/spec-catalog" generate-native Workspace passport.json mapping.json capabilities.json Catalog.json "$py" "$sg"
"$bin/spec-catalog" verify-native Workspace passport.json mapping.json capabilities.json Catalog.json "$py" "$sg"
```

The native reader is part of an explicit refresh on the host. Plugin builds
read the snapshot. A generated catalog alone cannot establish that an
operator used a particular trusted reader. The local passport profile is v4
and requires no SpecGraph checkout.

## Repeat

After building the host, run `"$py" -B Tools/check-native-bdd.py "$bin" "$sg"`.
The script constructs a temporary native Route fixture. It checks that
`roads.read` compiles and `close()` fails, and that malformed scenarios and
missing or mixed capability sources leave the prior catalog intact. The
SpecGraph checkout used in the pilot was `a7531de82c0fd30160fd0c08c6c3cb76497c21b1`.
The Swift unit tests exercise the binding separately with a supplied reader.
Ordinary host CI does not fetch SpecGraph. The Lane replay is documented
in the client README. These are local checks. Runtime use, producer identity
and evidence admission remain separate questions.
