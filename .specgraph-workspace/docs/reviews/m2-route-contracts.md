# M2 · Route contract pilot approval

> The node status and Supervisor question below describe the original approval.
> See the [M1 and M2 lifecycle record](m1-m2-lifecycle.md) for the subsequent transitions and their scope.

At `2026-12-26T05:34:46Z` the SpecLink project owner approved the M2 pilot
on the strength of the completed local checks. The decision covers the
[synchronous Host selector](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/Sources/RouteContracts/RouteContracts.swift)
and its explicit precondition and postcondition on one immutable snapshot.

[PR #29](https://github.com/0al-spec/SpecLink/pull/29) was checked at
[`3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa`](https://github.com/0al-spec/SpecLink/commit/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa).
The [merge commit `b60f23cd2f13921ea9ee21fb0766b3a7dd4e542a`](https://github.com/0al-spec/SpecLink/commit/b60f23cd2f13921ea9ee21fb0766b3a7dd4e542a)
has the same Git tree. The SHA-256 of the [0026 YAML](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0026.yaml) at both revisions is
`72a3cdbf93c11ef513408c64c5f268cfd4cbd76b8b828d235d2941c9ff6c680b`.

## Manual criterion review

The retained local Host xUnit report lists 88 passing tests, including seven
in `RouteContractTests`. The compiler checks ran separately. The pointers
below use zero-based indices in the reviewed node.

| Criterion | Observation | Source at the reviewed revision |
| --- | --- | --- |
| [`SPECLINK-SPEC-0026#/acceptance/0`](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0026.yaml#L21) | Reordering candidates changed the choice from `coast` to `valley`. Complete requests with no eligible candidate returned `noPath`. An unknown road even after an eligible candidate triggered `knownRoads` before the body ran. A live closure after capture left the original choice intact. | [Order and absence](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/Tests/RouteContractTests/RouteContractTests.swift#L12-L30) · [Refusal and snapshot](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/Tests/RouteContractTests/RouteContractTests.swift#L100-L127) |
| [`SPECLINK-SPEC-0026#/acceptance/1`](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0026.yaml#L22) | The `firstAvailable` postcondition withheld closed, impassable and later choices. It also rejected a false `noPath` for the same request that allowed `coast`. | [Deliberately incorrect selectors](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/Tests/RouteContractTests/RouteContractTests.swift#L130-L154) |
| [`SPECLINK-SPEC-0026#/acceptance/2`](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0026.yaml#L23) | The complete binding type-checked. Removing `requires` or `ensures` individually, or supplying the wrong predicate input type, failed type checking before execution. | [Compiler controls](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/Tools/check-injection.sh#L61-L84) |

## Decision boundary

The pilot had no separate FeaturePassport. The [index control](https://github.com/0al-spec/SpecLink/blob/3f9f3aabe8c769d2ab069d3d6a6cf89a247e58fa/Tools/check-contract-index.sh#L45-L53)
required `site.anchor mismatch` against the original Route catalog despite
the shared site 17. The owner also requested development of a dedicated
passport binding. Approval of the pilot covers only the checks above.
The new passport and mapping require their own verification. Observing
what a downstream consumer received requires its own trace.

The three `acceptance_evidence` entries in the [updated 0026](../../specs/nodes/SPECLINK-SPEC-0026.yaml)
refer to the historical results at `3f9f3aa`. These manual references
register no separate run and leave admission `not_evaluated`. The node
remains `specified` with `gate_state: none`.

## Supervisor lifecycle question

To reproduce the linkage check at SpecGraph `a7531de8`, keep both nodes
in the index and evaluate 0026 for advancement from `specified` to `linked`.
M2 depends on [M1](../../specs/nodes/SPECLINK-SPEC-0025.yaml) for work order.
M1 refines 0024. [SG-SPEC-0014](https://github.com/0al-spec/SpecGraph/blob/a7531de82c0fd30160fd0c08c6c3cb76497c21b1/specs/nodes/SG-SPEC-0014.yaml#L126-L129)
treats the dependency alone as non-hierarchical. The [Supervisor validator](https://github.com/0al-spec/SpecGraph/blob/a7531de82c0fd30160fd0c08c6c3cb76497c21b1/tools/supervisor.py#L8844-L8873)
requires every dependency to refine the advancing node, so it rejects
0026 unless 0025 also refines 0026. Should upstream limit this reverse
edge check to declared parent-child relationships?
