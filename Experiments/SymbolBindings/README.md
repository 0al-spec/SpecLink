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
Omit all `--case` flags for static bindings alone. The unit tests use a synthetic
client and need only the Python standard library.

```sh
python3 -B -m unittest discover -s Experiments/SymbolBindings -v
```

### Inputs and scope

This prototype reads the staged `observed_use` client layout exercised by
[#58](https://github.com/0al-spec/SpecLink/pull/58) and
[#59](https://github.com/0al-spec/SpecLink/pull/59). The standalone exporter
does not add those trials to the package or require their branches to merge.

- `passport.json</bt>, `plan.json</bt>, `mapping.json</bt>, `Catalog.json</bt> and `source-lock.json</bt>
  must agree with `operations/inputs/</bt> and the staged catalog.
  The plan assigns `decision</bt>, `consumer</bt> and `output</bt>. The passport supplies
  element identifiers, roles and anchors. An element with passport role
  `policy</bt> can occupy the `decision</bt> slot.
- `binding.json</bt> and the mapping can name an additional owner. It must agree
  with the catalog, the passport, `operations/bound/snapshot.json</bt> and the
  graph's `memberOf</bt> edge. A method can exist before it acquires this binding.
- The lock, snapshot, `package.json</bt> target and Swift Symbol Graph must locate
  the same source declaration. The profile accepts one repository, one criterion
  per receipt, local catalogs v4/v7, unary Swift functions and an optional owner
  method. Ambiguous names, duplicate IDs, foreign source locations and changed
  inputs fail the export. Graph locations are zero-based. Receipt locations
  are one-based at the symbol name.
- Each selected `operations/<case>/</bt> supplies a request, event files and a
  `use.json</bt> report or a refusal with effects. Requests must name the binary
  digest, fixture revision, plan, criterion and binding. Events must agree on
  the operation and invocation, probe, element, sequence and parent links.
  Owner entries also require a matching snapshot site and unique operation
  prefix. The exporter accepts at most 32 cases.

### What a reviewer can claim

`speclink.symbol_bindings.v1</bt> records the operator's Git revision and build
labels, fixture revision, graph and binary digests, passport and criterion,
input pins, role assignments and the selected observations. Each operation
carries a digest of the evidence files read for it. Keep the receipt private.
It contains source locations, criterion text and short observed values.

| Observation | Meaning |
|---|---|
| Bound symbol | The declaration matches the recorded role and source anchor. |
| Owner entry | The owner journal records a hit for that operation. |
| Received / changed | The input equals / differs from the actual decision on a complete chain. |
| Output | The value reported by the consumer. The provider profile judges its meaning. |
| Gap / refusal | No delivery claim. A later value can remain visible without a verdict. |

The first two codes are also checked against the request. A wrong decision can
reach its consumer unchanged. The output can match expectations after an input
substitution. Neither observation cancels the other.

**Boundary.** The operator supplies Git identity. The fixture revision identifies
prepared inputs. Files and evidence can be checked for consistency without
proving who built the binary or which Git tree produced it. All observations
remain `provider_reported</bt> with admission `not_evaluated</bt>. Production use would
require a trusted build producer, independently distributed pins, and a policy
for authorizing evidence. This proposal changes no canonical gate or runtime.
