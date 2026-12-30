# Three repeated Swift types in BoundDispatch

The original M10 client has an order, a chooser, a binding object, a renderer and a printer. Three module aliases repeat Swift types already written on free functions. This opt-in experiment asks how much of that work the compiler can take over.

## Replay the pinned three-way comparison

The current [BoundDispatch](../../Examples/BoundDispatch/README.md) uses the regular source indexer. It reads the request spelling as well as the three formerly repeated types. The historical experiment depends on the hand-authored aliases in #55. Recreate that version in a separate directory using the same toolchain as Developer.

~~~sh
work="$(mktemp -d)"
mkdir "$work/source"
git archive cc2171948ad454fc9c2a97cd825f5ebd230a1f93 | tar -x -C "$work/source"
cd "$work/source"
python3 -B Experiments/FlowAliases/check.py "$work/aliases"
~~~

The command requires a local checkout containing the pinned commit. Pass --scratch-path and --cache-path to select dedicated SwiftPM locations. For the maintained client run the command in [BoundDispatch](../../Examples/BoundDispatch/README.md).

This command runs the repository's Tools/check-flow.py three times. Each run builds both Route adapters, the independent SwiftPM client, its products and the separate Dispatch reviewer. The SDK, manifests in the checkout, shipped macros, runtime, CI and default fixture keep their current behavior. The fixture is local and uses the pinned Developer runtime.

## What is actually removed

| Authored input | Explicit control | Compiler peer | Direct SwiftSyntax |
| --- | ---: | ---: | ---: |
| Alias declarations in Label.swift | 3 | 0 | 0 |
| Request structs | 1 | 1 | 1 |
| New author-written role attributes or alias arguments | 0 | 0 | 0 |
| New client manifest references after staging | 0 | 2 | 0 |
| Generated import and role attributes in Label.swift | 0 | 4 | 0 |
| Alias declarations seen by the compiler | 3 | 3 | 3 |

The three aliases occupy three nonblank lines. FlowRequest is a struct containing the two business inputs. It stays with the author. The experimental source is the original client after removing whole alias lines. The script checks the removal count, saves author.swift and supplies that file to both paths. The two generated clients share the same order, domain functions, binding, narrow dependency and independent expectations.

The opt-in macro client adds one SwiftPM package reference and one product reference, each on a new line. The stage injects an import and three role attributes. This yields one more source line at compiler input than the original file. The direct client keeps the original manifest and gains three generated Swift lines in a separate source file. Both alternatives remove three declarations for the author and add zero new domain values to the script.

## Which tool does the work

1. The local catalog command projects the existing Dispatch passport, plan and mapping. The [role index](Sources/RoleIndex/main.swift) resolves the three unique top-level functions by module, path and symbol. It parses Swift with SwiftParser and inspects syntax. The full client projection then pins the staged revision. The original spec-index enforces target membership, source paths and test bindings.
2. The syntax-only control writes three declarations to syntax-only.txt. It reads the chooser result, the consumer's first parameter and the printer result. Only the direct variant compiles these lines as FlowAliases.generated.swift. A separate spelling check compares each left-hand name with the independently read role signature on both the original and renamed source.
3. In the macro client the indexer inserts generated trial attributes into a staged copy before SwiftPM starts. The [surface](Sources/TrialSurface/TrialSurface.swift) declares three peer names. One [compiler plugin](Sources/FlowPeers/FlowPeers.swift) receives each declaration independently and expands its alias. The client compiles without the direct file. A second build renames exactly the three right-hand nominal types in the job and driver. FlowRequest and other declarations retain their names. The peer must compile both spellings. A second defaulted consumer argument still allows the original call. The indexer rejects this shape. A separate mutation after indexing tests the compiler peer's own rejection. The script restores the source and rebuilds.

The indexer writes two new outputs, leaving its input alone. The runner installs the annotated output only in the staged peer client. The indexer supports one Swift file with three ordinary synchronous, non-generic unary functions, positional arguments and explicit return types. It inspects syntax. Swift checks cross-function compatibility and the dependency graph. The existing @Implements attribute supplies the same static link in every variant.

## Cost of the comparison

The shared tooling adds a 28-line SwiftPM manifest and a 71-line role indexer. The opt-in peer implementation adds 39 lines for the plugin and nine for the surface. Counts include whitespace and comments. The comparison driver additionally maintains staging, failure injection and normalization of reports. Its exact size is visible with the following command.

~~~sh
wc -l Experiments/FlowAliases/check.py Experiments/FlowAliases/Package.swift Experiments/FlowAliases/Sources/*/*.swift
~~~

The peer path additionally needs a compiler plugin, a declaration module, three internal attributes, a second signature check and a second mapping from role to alias boundary. A compiler peer sees one function at a time. The cross-file catalog lookup and ambiguity check therefore still require a front end. The direct variant can emit the aliases during that pass without staging a modified Swift file for compilation. For these three declarations the direct path uses fewer moving parts.

The opt-in driver copies two fixture trees, runs the indexer, stages the plugin and checks equivalence. One extra fixture adjustment is specific to the peer path. BoundDispatch's relocation test slices the consumer between two function keywords. After insertion this would leave one peer at the wrong declaration and move the following attribute to the end of Run.swift. In the staged peer fixture only, the two slice boundaries use @TrialConsumer and @TrialOutput. Both duplicate and moved symbols must still fail with the original ambiguous-declaration diagnostic. The script refuses changed delimiters. The default and direct fixtures use the original probe unchanged.

The developer still chooses the business rule, object behavior, protocol, port ownership, providers, refusal, request type, projection member and vocabulary. The assembly and independent questions remain explicit. The narrow generated dependency surface does not control ambient access. Picking service instead of displayed still needs a reviewed declaration and the independent renderer witness.

## Inspect the results

The runner retains baseline, macro and syntax app trees. In each tree inspect Examples/BoundDispatch/operations. The matrix has nine operation questions and two Swift test selections per variant. Each sibling projection-control is a tenth, deliberately rejected operation. The direct bypass, disabled recording, masked substitution, missing input, decision fault, output fault, explicit refusal and two faithful calls all run. The unchanged trial also rejects stale and foreign binding, ambiguous anchors, an incompatible optional member, a type-correct misleading member and invalid dependency access.

comparison.json compares findings, matches, observed boundaries, delivery of the chosen value, the returned mark, refusal effects, recording-disabled behavior and both test results. The priority obligation passes in the bound run and remains without a result when filtered. Each operation has a fresh ID. Source, catalog and binary digests, raw event IDs, timestamps and test files keep their own identities. Every variant performs its own link and digest checks. The comparison concerns these local fixtures. Admission remains unevaluated.

This is a count of duplicate author input, with no measured claim about net build time or model work. A client still needs one opt-in invocation and the toolchain. The harness repeats package assembly, staging, indexing, generation, test filtering, record capture, independent review and all negative controls. It keeps every selector and outcome in the original trial.
