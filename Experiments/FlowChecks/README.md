# Generate a flow from the client’s Swift signatures

Start with [SpecObjectFlow](../SpecObjectFlow/README.md). The client owns the choice, binding,
renderer, output function and tests. The SDK supplies the binding's dependencies through
`@SpecObject`. `spec-index --emit-flow` joins the functions and the binding into an adapter.
[TicketGate](../TicketGate/README.md) uses the same SDK path and adds optional role declarations
and direct consumer tests. The two custom compiler plugins below exist only for comparison.

## Run from the repository root

Use Swift 6.4 Debug on macOS 15+, Python 3.10+ and patch. Supply a fresh directory outside the
checkout. SwiftPM needs access to the packages in [Developer's lock](../../Developer/Package.resolved).

~~~sh
WORK="$(mktemp -d)/flow"
python3 -B -m Experiments.FlowChecks "$WORK"
~~~

The command creates two independent builds under `WORK/swiftpm` with temporary files under
`WORK/dispatch/tmp` and `WORK/gate/tmp`. `WORK/cache` is the default SwiftPM package cache.
`--scratch-path PATH` selects a new external scratch root and `--cache-path PATH` selects a
dependency download cache, which may already exist. The runner rejects existing work or scratch
roots, resolves paths before checking them and captures each run in a newly created directory.
The two builds use the checked-out Developer tools and their pinned dependencies. Within a build
the runner stages packages sequentially and disables SwiftPM manifest caching. All baselines are rebuilt alongside their comparisons. This local macOS run is separate from the standard CI jobs.

| Optional selector | What runs in this invocation |
| --- | --- |
| `--suite primary` | Only the SDK binding with Implements, including negative controls. |
| `--suite dispatch` | All nine independent parcel clients, including the two real experimental plugins. |
| `--suite observed` | Indexed adapter and expression macro. |
| `--suite declared` | Indexed adapter and all attached declaration variants. |
| `--suite gate` | All role combinations, boundary checks, seven consumer trials and refusal controls. |
| No selector | Both Dispatch and Gate, with a fresh comparison in Dispatch. |

The primary run has no imports from the expression or attached declaration comparisons.
For changes to watched paths such as `Sources/SpecIndex/ClientCommand.swift`, the
[Swift workflow](../../.github/workflows/swift.yml) runs [Tools/check-flow.py](../../Tools/check-flow.py)
in the independent `client-flow` job alongside `catalog` on a ready PR or stack tip.
The script checks RouteObservation and the indexed BoundDispatch client.
The [signature controls](../../Examples/BoundDispatch/trial.py) cover malformed declarations, overloads,
shadowing, substitutions, type renaming and attempts to overwrite handwritten sources.

## Where the SDK client comes from

Open `WORK/dispatch/implements/client/Examples/BoundDispatch`. Compare it with
[BoundDispatch](../../Examples/BoundDispatch) and [the owner patch](../SpecObjectFlow/fixture.patch).
The runner applies the patch to an external copy, inventories the package sources, joins
[the binding owner](../SpecObjectFlow/owner.json) to the staged passport and refreshes the plan
and mapping digests. The mapping names the port, binding site and projected member.
The use plan anchors the three observation roles. The author supplies the concrete reader,
the implementation, the actual transport and an independent expectation.

Run the following in a staged package when rebuilding the declarations manually.
Use the same SwiftPM options as the build. The runner automates these commands and refreshes
the package description after generating the adapter.

~~~sh
spec-catalog generate-local passport.json plan.json mapping.json Catalog.json
spec-catalog emit-swift Catalog.json Sources/ParcelKit/Catalog.generated.swift
swift package describe --type json > package.json
spec-index --emit-flow . package.json Catalog.json mapping.json Sources/ParcelKit/Flow.generated.swift
~~~

`Catalog.generated.swift` exposes the typed roles, the binding address and dependencies.
The SDK macro supplies `Binding` with its stored dependencies and entry instrumentation.
Read the header of `Flow.generated.swift` to see which declaration supplied each position.
`chooseService` takes `ParcelOrder` and returns `Service`. `Binding.callAsFunction` receives
that `Service` and builds a `PrintJob`. `renderLabel` takes the job and returns `Service`.
`printMark` takes that result and returns `Mark`. The generated adapter records the chosen
service, reads `job.service` at the renderer boundary and records the printed mark.
SwiftSyntax checks visible declarations in the described target. Swift type-checks the result.

Changing the mapping to a type-compatible projection such as `job.displayed` may still compile.
The masked order substitutes the wrong service and prints the expected mark. A separate witness
reads the renderer's actual argument and rejects the alternative projection. An SDK entry hit
contains the operation token and source stamp, with no decision value or handoff evidence.

## Compare the same question

Each client executes correct, masked, gap, off, direct, refused, standard, choice and output
in separate processes. [ParcelReview](../../Examples/Dispatch/Sources/ParcelReview/Review.swift)
evaluates the request and observed events. Only refusal has its own one-step question.
Swift Testing runs printsExpress() and standardOrder() separately. The linked criterion is
`passed` in the first run and `no_result` in the second.

| Folder under WORK/dispatch | Client |
| --- | --- |
| implements, scope | SDK owner, with a static decision declaration or an additional scope entry |
| indexed | [Source-indexed reference](../../Examples/BoundDispatch/README.md) with a generated binding |
| observed | [Expression plugin](../ObservedFlow/README.md) compiled in its own package |
| declared/full, without-consumer, without-output, lean, scope | [Attached plugin](../DeclaredFlow/README.md) with both, individual and omitted peer declarations |

Each variant retains `ParcelKit`, the corresponding Swift modules, and an `Examples/BoundDispatch`
package under `client` (`indexed` has this package directly). Check the raw `operations` directory
under each package before reading `comparison.json`. The [oracle](oracle.py) checks local input
digests, fixture revisions, executable bytes, operation and invocation identities, event IDs,
parent links, review receipts, source snapshots and exact test selections before comparing values.
It requires every requested variant once and writes the normalized cases and the per-variant
`variants.json` inventory only after checking the retained artifacts again. The [negative checks](controls.py) substitute the executable digest,
a review from another order, a parent event and a repeated operation identity in disposable copies.
The gap preserves a
reference to the missing input. Empty journals and raw site entries cannot replace it.

The [Gate matrices](../TicketGate/README.md) are under `WORK/gate/roles` and `WORK/gate/use`.
The latter stores `result.json` and the generated Swift checks for all seven edits. The four
direct cases exercise a declared consumer and output. The linked expiry test separately checks
the whole rule.

A synthetic source revision identifies a fixture. The local hashes help detect changed bytes.
The experiment trusts the toolchain and staged code. It establishes neither an executable
attestation nor a general control-flow proof. Evidence stays `provider_reported` and admission
stays `not_evaluated`.
