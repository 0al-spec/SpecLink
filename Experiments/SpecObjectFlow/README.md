# A local binding with the SDK's SpecObject

[This patch](fixture.patch) applies to a disposable copy of [BoundDispatch](../../Examples/BoundDispatch).
The driver injects one of two TemplateReading implementations. The owner reads the template and
constructs the renderer's job. The implementation has a single entry point.

~~~swift
@SpecObject(DispatchSpec.binding)
struct Binding: Sendable {
    func callAsFunction(_ chosen: Service) throws -> PrintJob {
        let template = try loadTemplate(chosen, using: deps.templates)
        return PrintJob(actual: template.substitute ?? chosen, templateOverride: template.override)
    }
}
~~~

The other two links in the primary client are `@Implements(DispatchSpec.selection)` on
chooseService and `@Test(.verifies(DispatchSpec.priorityMark))` on printsExpress.
Rendering and printing stay ordinary functions. The driver supplies the reader and chooses
the recording mode once per order.

## Run

From the repository root, choose a fresh external WORK and run the SDK path alone.

~~~sh
WORK="$(mktemp -d)/flow"
python3 -B -m Experiments.FlowChecks "$WORK" --suite primary
~~~

Open `WORK/dispatch/implements/client/Examples/BoundDispatch` to inspect the generated Swift,
the nine operations, entry journals and both Swift Testing selections.
For the scoped variant, indexed and macro comparisons and TicketGate use the
[full command and build options](../FlowChecks/README.md). Every comparison builds all
its inputs in the current invocation.

## Responsibilities

1. The harness adds [prepare](owner.json), a binding element, to the staged implementation and
   the selected binding. It pins the Swift anchor to the fixture revision. The original three
   observation roles and the criterion stay in the use plan. [binding.json](binding.json) selects
   the binding site, port and member to observe before renderer entry.
2. `spec-catalog generate-local` projects an opt-in local v7 catalog with a typed binding address
   and a port-free decision. The old local mapping without an owner keeps v4. `emit-swift`
   emits the site values and the single reader dependency in the target module. The capability
   label describes the interface requested in this fixture. The protocol and the injected
   implementation determine which methods can actually be called.
3. The existing SDK macro supplies Binding.Dependencies, private deps, initializers and a
   SpecScope on the declared method. The macro reads the Swift site expression. It receives no
   function list, plan file or projection member.
4. `spec-index --emit-flow` checks the catalog projection and the target declarations, reads the
   role signatures and emits Flow.generated.swift. Its owner branch constructs the user's Binding,
   adapts client types to the decision recorder and calls the synchronous SDK flow. The three
   free functions, projection, role metadata and event-link wiring live in that generated file.
   The client adds no observation plugin. Client-side recording still needs a transport and a drop policy.
5. The Swift compiler checks the generated application. The ParcelReview executable evaluates use
   receipts against the request. Swift Testing separately checks the linked priority obligation.
   Bound produces passed and filtered produces no_result. Local results remain provider_reported
   with admission not_evaluated.

## Entries and use

The SDK sink runs in an active SpecRuntime operation around every call. A case has one process
and one request. The runner checks that the first 64 UUID bits are unique among its nine
requests and joins that token, catalog digest, site code, physical source path, method,
line and column to the current source snapshot. Full operation UUIDs and invocation links
remain in the use events. The shortened token is local to this trial.

| Variant | Source links | Ordered entries per operation |
| --- | --- | --- |
| implements | implements, binding, verifies | 29 at Binding.callAsFunction |
| scope | scope, binding, verifies | 11 at chooseService, then 29 at Binding.callAsFunction |

Implements supplies a static declaration. SpecScope adds an entry at the chooser.
SpecObject instruments binding entry in both variants, including the throwing path.
These hits attest entry in this instrumented run. They carry no selected service,
input value, completion or event parent. The local sink writes entries.json separately.
The driver checks one template read independently. Agreement with the renderer's input
is checked against storage read at its actual entry.

| Operation | Expected use observations |
| --- | --- |
| correct, standard | All boundaries match. |
| choice | Three mismatches for a two-piece priority order. Handoff preserves the wrong decision. |
| masked | Standard reaches the renderer, then the override prints EXPRESS. Only consumer input differs. |
| output | Only the printed mark differs. |
| gap | One dropped input, two retained events, missing evidence. |
| refused | One decision and one attempted read, explicit failure, zero renders and writes. |
| direct, off | Empty use journals and zero projections. Raw entry hits still arrive. |

## Limits and controls

The opt-in syntax profile expects a file-scope internal struct, a single synchronous unary
callAsFunction member and simple types. The index checks argument and result spellings at
flow emission, snapshot and report time. It also visits direct extensions and follows chains of
simple nominal type aliases across the selected target's source files. Names are matched
conservatively by final component, including escaped names. This can reject unrelated names
in other scopes or inactive conditional branches. The visitor has no Swift type lookup, macro
expansion, external-module visibility or general overload-resolution proof. A snapshot pins
declared source files and catalog bytes. It cannot prove binary origin or a particular control path.

The negative checks cover absent and misaddressed annotations, duplicate methods, extensions,
access control, stale generator inputs, changes to the authority map, missing and incompatible
readers, a write attempt and dependency leakage. A type-correct reader substitution bypasses
the normal reader counter. A freshly pinned projection to displayed passes Swift and fails the
independent renderer witness in masked. Only the first decision event survives. Stale mapping
and plan bytes are checked during flow generation. A launched adapter uses its compiled catalog
pin. The executable does not reopen the mapping file on each operation.
