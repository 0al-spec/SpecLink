# ArchitectureBinding · criterion bindings

This is a draft [0030](../../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0030.yaml)
exercise on public fixtures. Each passport criterion has one explicit
`/acceptance/N` address, one binding and a limited claim equal to that
acceptance item. Human reviewers assess the meaning of the link and the
adequacy of each check. A local resolution supplies no approval or admission.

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
operation and report independently.

## Follow a row

For example, [M5 mapping](M5/mapping.json) pins the full Git revision, the
[passport](M5/passport.json) bytes and the [plan](M5/plan.json) bytes. The
checker independently selects the expected milestone, node, mapping digest,
stable operation and report kind. The passport locator fixes the workspace,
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
a separate private comparison. Use the corresponding `privateTrialID` to
identify each gap. Only the synthetic fixtures belong in this repository.
The mapping reports `provider_reported` and `admission: not_evaluated`.

## Refresh after a reviewed change

1. Retain a commit containing the changed node and Swift sources. Review
   acceptance, lifecycle status, claims, exact selectors and production
   symbols against that commit. Update the affected criteria and pointers
   explicitly, including any newly split obligation.
2. Set the mapping's `revision` and each Swift anchor's `revision` to that
   full commit. Update `locator.review_state` and `locator.spec_sha256` on
   the exact committed node file. Review each distinct operation and report.
3. Use `shasum -a 256 FILE` on each final file and prepend `sha256:` to its
   lowercase hex. Update `passport_digest` in the plan and mapping, then
   `plan_digest` in the mapping. Set the checked mapping digest in `PINS`
   last. Preserve the retained revision for historical reports.
4. Repeat validation, the negative controls, SwiftPM discovery and the
   selected checks. Keep any missing private trial explicit. A lifecycle
   edit also requires a new reviewed set of pins.
