# Which example catches a restart?

Local experiment for [0059](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0059.yaml).
The input to the comparator is a number. The input to the resume model is a
script of ordered slots. Neither supplies evidence of a physical display, a
real playback operation or a delivered build.

Use the repository checkout containing M12, Swift 6.4 and Python 3.9+.
Run from the repository root with a fresh work directory and a dedicated
scratch directory. The checkout, compiler and runner are trusted.

```sh
python3 -B Experiments/GeneratedPlayerTests/check.py \
  --work "$work" --scratch-path "$scratch" --cache-path "$cache"
```

The driver stages a separate client, uses the Developer package with its
SwiftProofBindings and ScenarioProjection products, and locks the package
pins. All generated tests and fault selections live under `$work`. The
driver builds with at most four jobs. It exits successfully only when the
control, expected failures and rejection checks match the reviewed matrix.
Individual mutation runs should fail real Swift Testing assertions.

## From declaration to result

1. [review.json](review.json) fixes inputs and literal expected triples
   (position, play argument, verdict), in milliseconds. A null argument
   denotes a comparator-only test. A null slot denotes a lost first sample.
   The examples are authored separately from the fixture. Editing the table
   requires reviewing the original cases and updating the pin in `pinned`.
   No runtime value can supply the oracle.
2. The [Swift executable](Sources/GeneratePlayerTests/main.swift) resolves the
   pinned 0052 node, scenario mapping, passport and outcome contract. M12
   yields the actual acceptance and ordered BDD addresses. The
   [emitter](Sources/GeneratePlayerTests/Emit.swift) creates one concrete
   `@Test` function per selected example. Each test carries the ordered
   scenario for context and selects one reviewed assertion. Additional
   steps in that scenario receive no automatic credit.
3. [inventory.py](inventory.py) checks every scenario ID, acceptance
   pointer and property list against the [reviewed map](../../Examples/PlayerResume/scenarios.json).
   It also verifies a separately pinned address projection, including scenarios
   outside the executable selection. Changing the LOSS criterion to KNOWN
   fails even when the generated declaration agrees with the redirected row.
   The reader independently parses the generated address
   constructors and compares each step index, pointer and text before
   discovery. It also decodes the literal oracle and the actual player input,
   including the order and number of slots. Controls redirect 41 499 to
   42 501 and remove the last slot in `reversed`. Both keep the reference
   verdict but lose the reviewed input. Extra and missing statements fail too.
   Dropping, swapping or rewriting the regression assertion
   blocks use of that case at `/specification/bdd_scenarios/4/steps/2`.
   The controls exercise changed YAML and changed generated Swift, including
   loss of every Then in the emitted template.
4. [check.py](check.py) compares the plan with SwiftPM discovery, selection,
   fresh Swift Testing xUnit results and one receipt per executed case.
   Each receipt carries a fresh run nonce, the loaded test image digest and
   the native test identity. The driver checks the image and sources
   before and after each invocation and compares the returned values
   and the test's expected triple with the original table. Each test prints
   the digest of its receipt with the run ID. The driver checks these markers
   in the live process output and pins the fresh XML and log before collection.
   The runner refuses an unexpected assertion, duplicate result, foreign target
   or stale run. All checks are local.

### Reviewing the projection

The `catalogSHA256` pin covers the decoded JSON object. On source review,
parse the pinned 0052 YAML separately from the Swift resolver. This revision
was checked with PyYAML's `safe_load`. For each of the twelve native scenarios
in source order, join the map by ID, take the criterion text at its absolute
acceptance pointer and number its own steps from zero. The projection includes
all 50 steps with their pointers and text, scenario IDs and titles, node ID and
revision, mapped properties and the configuration's passport and probe fields.
Compare the complete object with `addresses.json` before renewing the pin.
Compute SHA-256 over Python `json.dumps` with sorted keys, ASCII escapes,
compact separators and `allow_nan=False`, encoded as ASCII with no newline.
Preserve array order. The runtime check uses only the Python standard library.

## Counterexamples

| Seed | Detected by |
| --- | --- |
| `strict` replaces ≤ with < | `lower`, `upper` at 41 500 and 42 500 ms |
| `anyMatch` lets a later slot repair a miss | `restart`, `loss` |
| `ignoreVideo` accepts the same timestamp on another video | `wrongVideo` |
| `closeLoss` treats a missing first slot as success | `loss` |
| `forgetZero` treats remembered zero as missing | Escaped ten tests. Adding `knownZero` alone catches it |

The [published comparison](../../.specgraph-workspace/docs/reviews/player-resume-pilot.md)
identifies the original wrong start. `restart` retains its reviewed
[0052 assertion](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml#L96)
at `/acceptance/1`, scenario REGRESSION, step 3 (zero-based). The reviewed
`knownZero` extension separately uses the [known-time rule](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml#L69)
at `/acceptance/0`, scenario KNOWN, step 3. Both rows already have literals
in the pinned table before execution. The baseline deliberately excludes
only the latter to measure how much one retained example adds.

`restart` compares [0, 42000] with its literal oracle. `reversed` uses
[42000, 0]. A passing `loss` checks that the modeled verdict stays unknown.
The two just-outside controls are 41 499 and 42 501 ms.

Read `$work/summary.json` and each run's `inventory.json`, `list.txt`,
`results.xml` and `account.json`. The omission control deliberately
emits two of three reviewed tests. The selection control filters out
`restart`, then runs only that case in a new run. The three unbound rows
are explicit scope examples in the reviewed table. They track a missing
token binding, an unsupported availability step and an absent scope
expectation. These statuses express the limits of the selected model.
No green test fills them. Findings are `provider_reported`,
`bdd_verdict=not_evaluated` and `admission=not_evaluated`.
