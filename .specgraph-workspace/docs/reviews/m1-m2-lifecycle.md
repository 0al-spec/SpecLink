# M1 and M2 lifecycle · 2026-12-26

[0025 · M1](../../specs/nodes/SPECLINK-SPEC-0025.yaml) and
[0026 · M2](../../specs/nodes/SPECLINK-SPEC-0026.yaml) reached `reviewed`
with `gate_state: none`. The two decisions cover distinct local pilots.

## Decisions and checks

At `2026-12-26T05:34:46Z` the project owner approved the
[M2 pilot at `3f9f3aa`](m2-route-contracts.md). Its three criteria cover
the synchronous Host selector on one immutable snapshot, the result check
and the compiler controls for missing rule bindings. The node retains the
original references to those checks.

At `2026-12-26T06:46:58Z` the owner approved M1 subject to a successful
repeat of all four acceptance checks. The [macro trial](../../../Examples/MacroTrial/README.md)
at [`cdae353`](https://github.com/0al-spec/SpecLink/commit/cdae3539a177cbec11a9dd04d3621b1c287ebc5c)
met that condition. Three separate consumer builds each ran with full and
filtered test selections. The table uses zero-based pointers into 0025.

| Criterion | Replay observation |
| --- | --- |
| `/acceptance/0` | Both `@Implements` calls returned `coast`. The index retained the site 17 binding and both entry journals were empty. |
| `/acceptance/1` | The two `@SpecScope` calls and two `@SpecObject` calls each produced one site 17 hit for the matching operation. |
| `/acceptance/2` | In every build the full run passed both tests. Selecting only `closedRoad()` preserved the binding for `picksFirstAvailable()` with `no_result`. |
| `/acceptance/3` | Both instrumented builds rejected a foreign catalog at the same site 17 with `entry.catalogDigest missing or stale`. |

The [replay driver](https://github.com/0al-spec/SpecLink/blob/cdae3539a177cbec11a9dd04d3621b1c287ebc5c/Tools/check-macro-trial.py)
produced a local `report.json` with SHA-256
`319410ee377e08199420a8d3bc58a6dfff04401349faeeaf806ef0960c1579fd`.
This digest identifies that replay. New runs have their own operation IDs.

## Supervisor transitions

The starting point was the canonical `.specgraph-workspace` at `cdae353`
in an isolated Git tree. For each step the executor copied a prepared
refinement into the selected node only. Supervisor validated it with
auto-approval disabled. Each proposal retained the previous status during
`review_pending`. The operator applied the relevant owner decision with
`--resolve-gate <SPEC_ID> --decision approve`. All four resolutions cleared the gate to `none`.

| Node | Transition | Maturity | Node update in UTC | Portable YAML SHA-256 |
| --- | --- | --- | --- | --- |
| 0025 | `specified` → `linked` | 0.2 | 06:53:13 | `6f9eb2fe03833cfe9329fdfb4a934daa440636e59b8176c6d5d68971ba0358f0` |
| 0025 | `linked` → `reviewed` | 0.4 | 06:56:00 | `663db7afc262318b926549cfab2d12ecd9f6c72a9debf891daff9857a854c6b3` |
| 0026 | `specified` → `linked` | 0.2 | 06:56:12 | `677c69fc1e895d922aaf67598254630cdb5159f38dbf053bcd6236bcaa9c15e7` |
| 0026 | `linked` → `reviewed` | 0.4 | 06:57:07 | `b1f6a7af782f95a54dcaae4cc74cd33b6344c17b54c75a808db95d769cfb618e` |

The portable YAML omits local runtime metadata and preserves the resolved
gate state. Each canonical node matches its `reviewed` projection byte for byte.

M2 depends on M1 for work order. M1 reached `reviewed` before M2 advanced.
M1 still refines 0024 and M2 still refines 0038. The first step used the
Supervisor fix for dependencies across branches. The remaining steps also
supported dependencies on `requirement` and `code_surface` nodes under
[SG-SPEC-0023](https://github.com/0al-spec/SpecGraph/blob/7eed7bd0c5dc00f55bcfb9664049a4fd4c82e326/specs/nodes/SG-SPEC-0023.yaml#L73-L85).
Neither pilot used those additional dependency types. [SpecGraph PR #972](https://github.com/0al-spec/SpecGraph/pull/972)
records the [final implementation at `7eed7bd0`](https://github.com/0al-spec/SpecGraph/commit/7eed7bd0c5dc00f55bcfb9664049a4fd4c82e326).

## Trial boundary

The approvals exclude the later [M2 draft passport](../../../Examples/RouteContracts/passport.json)
and [mapping](../../../Examples/RouteContracts/mapping.json). The
[trial catalog](../../../Examples/RouteContracts/Catalog.json) pins a reviewed
node under `specgraph_trial`. Its `reviewState` must match the node status
and the passport's `locator.review_state` exactly. The allowed statuses
are `specified`, `linked` and `reviewed`, each with `gate_state: none`.
The locator also pins the SHA-256 digests of the exact node and mapping bytes.
Review of the node grants no `reviewedContract` and leaves evidence admission
`not_evaluated`.

## Integration checks after updating the M2 pin

The old pin failed with `contract.revision mismatch`. Native checks passed
with the new pin. The trial catalog SHA-256 was
`621b4e30fcf7068f59a41ad1eaec6e73c2f6d65d64f900c5bdc97d68ef632b75`.

| [Check](../../../Tools/check.sh) arguments | Tests passed | `known-request` | `eligible-result` | `required-bindings` |
| --- | --- | --- | --- | --- |
| `--expect-fixture full` | 90 | `passed` | `passed` | `passed` |
| `--expect-fixture filtered --filter picksFirstAvailable` | 1 | `no_result` | `no_result` | `passed` |

The compiler controls ran independently of test selection. All 56 files
in each manifest passed `shasum -a 256 -c` for a total of 112 checks. Both reports remained
`provider_reported` with admission `not_evaluated`.
