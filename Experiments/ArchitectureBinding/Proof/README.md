# ArchitectureBinding · criterion bindings

This local profile exercises [0030](../../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0030.yaml)
on public fixtures. Four FeaturePassport v1 documents bind 22 individual claims
to five reviewed declarations. Each address contains a full Git revision, a
node ID, its exact file digest and one `/acceptance/N` pointer. Human reviewers
assess meaning and authority. The checker resolves the declared structure.
The `reviewed` state belongs to the graph node. Admission stays `not_evaluated`.

## Inspect the entire plan

From the repository root use Python 3.10+ with PyYAML, a full Git checkout
including the pinned commits and the official FeaturePassport executable.
The repository's [prepare script](../../../Tools/prepare.sh) pins that package.
Use a fresh build path on CI. Reuse the caller's checked build paths on a
development host.

```sh
sh Tools/prepare.sh
swift build --package-path Dependencies/FeaturePassport --product feature-passport
validator="$(swift build --package-path Dependencies/FeaturePassport --show-bin-path)/feature-passport"
python3 -B Tools/check-architecture-mapping.py --validator "$validator"
python3 -B Tools/test-architecture-mapping.py --validator "$validator"
```

The [checker](../../../Tools/check-architecture-mapping.py) runs
`feature-passport validate` on every pinned v1 passport and emits one JSON
object only after resolving the whole set. The [negative controls](../../../Tools/test-architecture-mapping.py)
accept an optional `--scratch DIR` for isolated copies and leave source files
untouched. They swap accepted pointers, combine claims, remove a binding,
change Git and input bytes, substitute another valid passport and alter
operation and report independently. They also exchange parent and child
pointers together with their claim text and binding references, invalidate
each graph edge, substitute a private trial ID and move selectors between
private-only and mixed checks. The 0030 controls pair selection with stale
inputs. Another pair shares one selector and loses its second binding.

## Follow a row

The package uses v2 [pointer lists](M5/mapping.json) with a mandatory
`node_id` on every entry. The checker combines it with the pointer before
matching any claim. The M5 passport references both
[0044](../../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0044.yaml)
and [0048](../../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0048.yaml).
0044 depends on 0048 and 0048 refines 0044. Each binding selects exactly
one of these contracts. The checker also compares the stable criterion ID
against the independently retained order in `CLAIMS` and the claim against
the full acceptance text.

For example, `same-address` resolves to 0048 `/acceptance/0` and
`local-declaration` resolves to 0044 `/acceptance/0`. Changing an ID's address
invalidates the join even if both texts and every child digest are updated.
M6, M7 and M8 each reference one node. All four milestones keep the v1
FeaturePassport and measurement plan formats. The driver receives the same
`architecture_mapping_v1` fields for all rows.

For example, [M5 mapping](M5/mapping.json) pins the full Git revision, the
[passport](M5/passport.json) bytes and the [plan](M5/plan.json) bytes. The
checker independently selects the expected milestone, node set, mapping digest,
stable operation and report kind. Each passport locator fixes the workspace,
node path, lifecycle state and exact node digest. Read a pointer against
those retained Git bytes. Each declaration and Swift source must still match
its working file byte for byte. A whitespace-only edit also invalidates it.
The v1 plan names the local check scope and binds the passport by digest.

The passport's test anchors supply fully qualified
`ArchitectureBindingTests.Suite/testMethod` selectors. The checker verifies
simple declarations with a lexical check limited to the pinned Swift files'
indentation, type blocks and method forms. It rejects a method found only in
another type. Comments, strings and compiler conditions need separate review.
Check SwiftPM discovery and fresh XCTest results separately. A selector
may exercise one part of several claims. Even a successful test supplies
only that observation. Production operation execution and full satisfaction
remain separate questions.

Always inspect every returned row, including repeated selectors. The host
must reconcile the union of selectors with discovery and outcomes. Check
`privateTrialRequired` independently of the selector list. M5 needs a separate
private trial with no public selector. M7 combines synthetic selectors and
a separate private comparison. The checker independently fixes `privateTrialID` for
`private-map` on 0044 `/acceptance/3` and `isolated-scale` on 0046
`/acceptance/2`. Only the synthetic fixtures belong in this repository.
The mapping reports `provider_reported` and `admission: not_evaluated`.

## Refresh after a reviewed change

1. Retain a commit containing the changed node and Swift sources. Review
   acceptance, lifecycle status, claims, exact selectors and production
   symbols against that commit. Review the affected criterion IDs, node addresses,
   contract references and stable positions in `CLAIMS` together.
2. Set the mapping's `revision` and each Swift anchor's `revision` to that
   full commit. Set each locator’s `review_state` and `spec_sha256` from
   its exact committed node bytes. Review each distinct operation and report.
3. Use `shasum -a 256 FILE` on each final file and prepend `sha256:` to its
   lowercase hex. Update `passport_digest` in the plan and mapping, then
   `plan_digest` in the mapping. Set the checked mapping digest in `PINS`
   last. Preserve the retained revision for historical reports.
4. Repeat validation, the negative controls, SwiftPM discovery and the
   selected checks. Keep any missing private trial explicit. A lifecycle
   edit also requires a new reviewed set of pins.
