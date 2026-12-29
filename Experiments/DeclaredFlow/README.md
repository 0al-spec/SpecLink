# Which declarations are doing work?

[Dispatch.swift](Sources/ParcelKit/Dispatch.swift) contains the owner in this Swift 6.4 experiment.
The attached **member** supplies the read port. A **peer** supplies dispatch, its recording and its invocation.
The application chooses a provider when constructing Binding. It still owns the throwing
[method](../../Examples/BoundDispatch/Sources/ParcelKit/Label.swift) on that type.

~~~swift
@DeclaredObject(DispatchSpec.self)
struct Binding: Sendable {}
~~~

The smallest tested form that preserves the current evidence links also keeps
`@Implements(DispatchSpec.selection)` on chooseService and
`@Test(.verifies(DispatchSpec.priorityMark))` on printsExpress.
renderLabel and printMark can stay plain Swift functions. At the call site the driver uses
`try dispatch.observe(input, using: binding, recording: policy)`.

## What the compiler adds

Here is the corresponding member and a compact excerpt of the peer. See
[Owner.swift](Sources/DeclarationMacros/Owner.swift) for the actual Swift syntax builder.
Each staged variant records the expanded member and peer in expansion.swift.

~~~swift
let templates: any TemplateReading

let dispatch = ObservedFlow(decision: chooseService, bind: Binding.callAsFunction,
    consumer: renderLabel, output: printMark, input: \.service,
    roles: Roles(DispatchSpec.self.decisionRole, DispatchSpec.self.consumerRole, DispatchSpec.self.outputRole)) {
    flow, request, owner, policy in
    let key = flow.input
    let recording = flow.record(policy) { id, offer, dropped in
        DecisionRecording(operationID: id, decision: { $0.rawValue },
            input: { $0[keyPath: key].rawValue }, output: { $0.rawValue },
            offer: offer, dropped: dropped)
    }
    return try DecisionFlow.observe(recording, decide: { flow.decision(request) },
        bind: flow.bind(owner), consume: { flow.output(flow.consumer($0)) })
}
~~~

The six inferred positions are ParcelOrder, Service, Binding, PrintJob, Service and Mark.
The two occurrences of Service happen to coincide in this example. The renderer's return
is inferred independently from the decision. The argument supplied to renderLabel is observed
before it reads the label override. The printer returns Mark. A refused load propagates its error.
Functions remain ordinary synchronous functions and the owner still implements callAsFunction.

## Run from a clean checkout

Use Swift 6.4 with the macOS 15 Debug configuration, Python 3.10+ and patch. From the repository root
provide new paths outside the checkout. The package manager needs access to [Developer's pins](../../Developer/Package.resolved).

~~~sh
python3 -B Experiments/DeclaredFlow/check.py "$WORK" --scratch-path "$SCRATCH" --cache-path "$CACHE"
~~~

A single positional WORK uses WORK/scratch and WORK/cache. Use a fresh scratch directory for the command.
The runner stages writable clients, package resources, negative controls and reports outside the checkout.
It invokes [the earlier comparison](../ObservedFlow/check.py) first, including the unchanged
[source trial](../../Examples/BoundDispatch/trial.py), reviewer, Swift tests, identity and intervention checks.
In WORK, reference/baseline and reference/macro hold those two clients. Each new form has its own
macro/Examples/BoundDispatch directory, source-lock.json, passport, local revision, catalog and operations.
See [fixture.patch](fixture.patch) for each adaptation to the client and the reused observation support.
SwiftPM uses one scratch path sequentially. Each form gets freshly checked staged inputs and a new Swift
compiler process for its typed dump. The role graph, port and resolved symbols are retained in resolved.json.

## What the site and role attributes contribute

The complete form adds two attached checks on the corresponding functions.

~~~swift
@Consumes(DispatchSpec.consumerRole, input: \PrintJob.service)
func renderLabel(_ job: PrintJob) -> Service { /* existing body */ }

@Produces(DispatchSpec.outputRole)
func printMark(_ service: Service) -> Mark { /* existing body */ }
~~~

The peer checks validate a typed role and a direct symbol against the pin. Consumes also checks the
declared input type and key path. They emit no declarations or samples. `@Consumes`, `@Produces` and `@DeclaredObject` are local experiments. The SDK supplies Implements, SpecScope and the Swift Testing trait.

| Folder in WORK | Source change | What changes |
| --- | --- | --- |
| full | All five links present | The selection and test are indexed. Both peer checks compile. |
| without-consumer | Drop Consumes from full | Identical observations. The source no longer asserts the particular key path. |
| without-output | Drop Produces from full | Identical observations. The local output symbol check disappears. |
| lean | Drop the second peer from either reduced form | Same nine answers. Roles and key path still come from the checked inputs. |
| scope | Replace Implements in lean with SDK SpecScope | Source kind changes to scope. Same dispatch chain. Scope entry instrumentation is a separate mechanism. |
| absent-Implements | Drop the site attribute from lean | The compiler and runtime can still form the chain. The existing index requires one linked decision site. |
| absent-Verifies | Keep the real Test, remove just its trait from lean | The xUnit case passes. The obligation has missing_binding. |
| absent-DeclaredObject | Drop the owner attribute from lean | The compiler loses dispatch and the stored reader. |

annotations.json records the five positive local identities. Each comparison.json retains the nine operations
and the bound and filtered selections. The bound test is passed and the filtered one is no_result.
Each client has independent operation identifiers, producer digests and local revisions. Comparison checks receipt parents,
ordered boundary names and values, effects, findings and handoff separately before normalizing the runs.
Local evidence remains provider_reported with admission not_evaluated. Removing a link can leave an executable
operation intact while losing the claim about a particular site or test.

| Input or fault | Expected finding |
| --- | --- |
| correct, standard | All three boundaries agree with their questions. |
| choice | All three wrong for a two-piece priority shipment. The handoff preserves the decision. |
| masked | Consumer input alone differs even with an EXPRESS mark. |
| output | Only the returned mark differs. |
| gap | Missing consumer input, one drop and two retained events. |
| off, direct | EXPRESS with empty journals and a pre-existing request. The cause of silence remains unknown from evidence alone. |
| refused | One decision, one read, explicit refusal, unchanged label, zero renders and writes. |

## Verification boundaries

1. The runner creates a synthetic source revision before local catalog projection. The CLI still checks
   [passport and plan](../../Examples/Dispatch/README.md) against the mapping and emits Catalog.generated.swift.
   SwiftPM embeds only Catalog.json and mapping.json as package resources for [PinnedFlow](Sources/PinnedFlow/Contract.swift).
   Before using identifiers, the host library verifies the mapping digest and restricts emitted spellings to simple ASCII.
   The producer also checks the actual catalog and link mapping at execution. This local trial trusts the compiler,
   the toolchain and the staged plugin. Its source digest does not attest a launched binary.
2. The owner macro receives syntax, the catalog namespace and these embedded inputs. Role references come from
   the three catalog anchors. The mapping supplies the member and the port. The unbound method comes from the
   attached struct. Swift type checking joins all the edges. The ontology provides neither an implementation
   of TemplateReading nor an oracle for the label. The target has no request alias, role table, expression-macro invocation or Flow.generated.swift.
3. [declared.py](declared.py) checks the typed peer initializer and actual closure, including SpecLinkRuntime,
   key path, selected free functions and generated roles. It checks that the sole stored reader is the actual
   argument of loadTemplate inside the binding method. It covers this compiler dump shape and Debug flags.
   It cannot establish general control-flow equivalence or rule out global authority.
4. `--client-snapshot` and `--client-report` check the real target, site, criterion and linked tests for all five
   successful forms. The existing `--emit-flow` whitelist rejects either new role attribute on a free function.
   Its separate signature check succeeds on lean and scope and writes a reference outside the client.
   The runtime still needs a separate [reviewer](../../Examples/Dispatch/Sources/ParcelReview/Review.swift)
   and an independent witness at renderer entry.

### Why a separate owner?

[SpecObject](../../Sources/SpecLink/SpecLink.swift) projects dependencies from an SDK site and instruments that
site's callable entry. The only site here is DispatchSpec.selection on chooseService. Its dependencies have no
templates. The passport has no binding site. [The real SDK control](Controls.swift) tries to read the port from
that site's generated dependencies and fails compilation. Assigning selection to Binding would record the wrong site. DeclaredObject reads the pinned client binding instead. It projects the single templates
reader, emits no site hit and supplies no port to the chooser. This limits the supplied interface.
The existing CLI in #56 supplies a usable binding without an owner marker. The measured need here is one
expansion trigger for this attached implementation. It gives a local address to the owner.

### Why keep an optional declaration?

The runner deliberately moves Produces onto another function. The compiler plugin reports the expected
output anchor. It also re-pins a mapping with the type-correct displayed member. The existing Consumes
key path conflicts with that new pin at compile time. Without that assertion the static role and key path
checks accept the new projection. The independent witness then rejects invalidProjection in the masked case.
Only the first event survives. See projection-control/resolved.json and the retained event.

[check.py](check.py) also changes the plugin's constructor, the actual invocation, and the type-correct
projection separately. It tests a different reader at the actual helper call, an incompatible binding result,
missing templates, excess dependencies, a write attempt, chooser access and input access. Stale catalog and
mapping bytes fail before normal publication. The type checker verifies compatibility. The domain witness decides which value really reached the renderer.

## Count the work

The [#57 method](../ObservedFlow/README.md) counts nonblank Swift lines excluding comment-only lines in
the domain, driver, tests and client wiring. It excludes the unchanged reviewer, generated catalog, build
support and harness. Counts for this fixture are 203 in #56 and 215 in #57. Here they are 213 full,
212 with either peer removed, 211 lean and 211 with SpecScope.

The lean client removes #57's explicit four function references, key path and manual stored reader.
The author writes one attached declaration with a catalog type, a binding type and its actual method.
Implements and the test obligation remain separate evidence decisions. The full form repeats a consumer role,
an output role, a job type and a member to gain local disagreement checks. The binding method still names
the reader where it is used. The composition root supplies a concrete implementation. The passport, plan,
mapping, local member choice, link fields, role vocabulary, permission, witness and expected behavior remain.

The plugin occupies 70 physical lines and the pinned input library adds 48. Macro declarations take 14 lines.
The comparison reuses the 80 nonblank support lines from #57 after removing its expression declaration.
The five positive matrices run ten Swift Testing selections. Each changed contract rebuilds compiler-side
inputs. These totals are specific to this staged fixture.
