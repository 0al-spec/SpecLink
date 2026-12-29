# Proposal · Per-build bindings for review

**Experimental, local only.** A reviewer wants to know which declaration implements
a criterion, whether a consumer received the chosen value and what it returned.
A single successful return can hide a changed input. Keep those answers separate.

## Readiness test

Change one role in a review selection. Recompute the selection and pair checksums.
The consumer must still reject the pair before writing a report. In a second
control, swap two legal roles. Checking the vocabulary alone would miss this.

SpecLink derives a receipt from the prepared client independently of any selection.
Give the consumer its expected SHA-256 through a trusted channel separate from
the pair. A digest from the same editable bundle cannot establish authority.
The producer never reads the review selection. The consumer can also use the
receipt directly and omit a redundant selection.

## One build, one receipt

Run from this repository with Python 3.10 or newer. Use a trusted, immutable
local build directory with the original paths recorded by Swift. Supply a fresh
output path in a private directory. The command reads files without building
the client, running its code or contacting a service.

```sh
python3 -B Experiments/SymbolBindings/export.py \
  --client "$CLIENT" --graph "$SYMBOL_GRAPH" --binary "$BINARY" \
  --repository "$REPOSITORY" --revision "$GIT_SHA" \
  --profile "$BUILD_PROFILE" --variant "$VARIANT" \
  --case correct --case masked --case output --case gap \
  --output "$PRIVATE/after.bindings.json"
```

The command prints the receipt digest on success. Repeat for the other build.
Omit all `--case` flags for static bindings alone. For each linked, assessed
value, the provider report must explicitly display the same code. For unassessed
values after a gap or refusal, a present field with `null` means the value was
withheld. An absent field means the event was missing. A trusted operator
may supply exact public codes from the profile, e.g. `--display-code output=EXPRESS`
and `--display-code decision=express`. This grants no verdict.

The unit tests use a synthetic client and need only the Python standard library.

```sh
python3 -B -m unittest discover -s Experiments/SymbolBindings -v
```

### Inputs and scope

This prototype reads the staged `observed_use` client layout exercised by
[#58](https://github.com/0al-spec/SpecLink/pull/58) and
[#59](https://github.com/0al-spec/SpecLink/pull/59). The standalone exporter
does not add those trials to the package or require their branches to merge.

- `passport.json`, `plan.json`, `mapping.json`, `Catalog.json` and `source-lock.json`
  must agree with `operations/inputs/` and the staged catalog.
  Schema versions are JSON integers. The local `observed_use` plan requires
  `"inputs": []` and a binding with no external contract references.
- The plan assigns `decision`, `consumer` and `output`. The passport supplies
  element identifiers, roles and anchors. An element with passport role
  `policy` can occupy the `decision` slot. The consumer must declare exactly
  one `consumes` edge to the decision and the output exactly one to the
  consumer. Other relations can coexist. Each probe must require both
  `operation_id` and `invocation_id` and declare the sequence, value and
  applicable parent link. These checks run before reading the journal,
  including for static exports and inputs with freshly computed pins.
- `binding.json` and the mapping can name an additional owner. It must agree
  with the catalog, the passport, `operations/bound/snapshot.json` and the
  graph's `memberOf` edge. A method can exist before it acquires this binding.
- The lock, snapshot, `package.json` target and Swift Symbol Graph must locate
  the same source declaration. The profile accepts one repository, one criterion
  per receipt, local catalogs v4/v7, unary Swift functions and an optional owner
  method. Ambiguous names, duplicate IDs, foreign source locations and changed
  inputs fail the export. Graph locations are zero-based. Receipt locations
  are one-based at the symbol name.
- Each selected `operations/<case>/` supplies a request, event files and a
  `use.json` report or a refusal with effects. Requests must name the binary
  digest, fixture revision, plan, criterion and binding. Events must agree on
  the operation and invocation, probe, element, sequence and parent links.
  Owner entries also require a matching snapshot site and unique operation
  prefix. A refusal requires a single decision event, matching effects and
  no `use.json`. Its verdicts stay empty even with an explicit display code.
  The exporter accepts at most 32 cases.

### What a reviewer can claim

`speclink.symbol_bindings.v1` records the operator's Git revision and build
labels, fixture revision, graph and binary digests, passport and criterion,
input pins, role assignments and the selected observations. Each operation
carries a digest of the evidence files read for it. Keep the receipt private.
It contains source locations, criterion text and short observed values.

| Observation | Meaning |
|---|---|
| Bound symbol | The declaration matches the recorded role and source anchor. |
| Owner entry | The owner journal records a hit for that operation. |
| Received / changed | The linked input equals / differs from the actual decision, even when the output is missing. |
| Output | The value reported by the consumer. The provider profile judges its meaning. |
| Missing input / refusal | No delivery claim. An allowed value can remain visible without a verdict. |

The first two codes are also checked against the request. A wrong decision can
reach its consumer unchanged. The output can match expectations after an input
substitution. Neither observation cancels the other.

**Boundary.** The operator supplies Git identity. The fixture revision identifies
prepared inputs. Files and evidence can be checked for consistency without
proving who built the binary or which Git tree produced it. All observations
remain `provider_reported` with admission `not_evaluated`. Production use would
require a trusted build producer, independently distributed pins, and a policy
for authorizing evidence. This proposal changes no canonical gate or runtime.
