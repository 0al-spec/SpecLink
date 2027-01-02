# M13 · Which test caught the missing zero?

**Ten tests passed even when the player model forgot zero.** None
asked what happens when this video is paused at the beginning and
the API still says 42 seconds. Adding `knownZero` alone exposed the
fault. The control resumed at zero. The faulty model chose 42 seconds.
The [reviewed table][table] already contained the expected result.

This local [0059][59] check ran on macOS with Apple Swift 6.4 using
[GeneratedPlayerTests at `34c009da`][client] and the [Developer package
at `9f6bbed3`][developer]. The control passed all 11 generated Swift
Testing cases. Three of the 14 planned rows stayed open.

## Which change did each test detect?

Each row changes one behavior in the [Swift model][model]. The listed
tests passed on the control and failed their reviewed assertions with
that defect enabled.

| Control behavior | Seeded defect | Tests that caught it |
| --- | --- | --- |
| Include both ±500 ms limits | `strict` uses `<` instead of `≤` | `lower`, `upper` |
| Judge the first slot | `anyMatch` accepts a later correction | `restart`, `loss` |
| Require the requested video | `ignoreVideo` accepts another video at the right time | `wrongVideo` |
| Keep a missing first observation unknown | `closeLoss` reports success | `loss` |
| Prefer a known zero over saved time | `forgetZero` falls back to the saved value | `knownZero` alone, after the ten-test baseline |

The [M11 review](m11-semantic-diff.md) asks whether changing the rule
would hide a restart. Here `restart` tests the same distinction against
[0052][52] `/acceptance/1`. For a 42 s target, `[0, 42000]` ms violates
the rule while `[42000, 0]` ms meets it. The separate `knownZero` case
uses `/acceptance/0`. The author fixed each expected position, argument
and verdict independently of the model and the playback journal.
Two full matrices used 22 distinct run IDs and produced byte-identical
Swift and catalogs. A separate cross-check matched `restart` and
`knownZero` to M11 by 0052 scenario, inputs and verdict without importing
an oracle from M11. These counts include **zero M11 playback attempts**.

## Checks against 0059

Scenario names below omit `SPECLINK-TESTS-0059-`. Each generated case
checks one selected assertion. Carrying the rest of the scenario as
context gives those steps no execution credit.

| Criterion | Scenarios | Evidence |
| --- | --- | --- |
| `/acceptance/0` | `INVENTORY`, `STEPS` | [M12][58] supplies typed criterion and step addresses through [SwiftProofBindings][bindings]. The [independent inventory][inventory] checked 12 declarations and 50 ordered steps. It rejected redirecting `LOSS` from `/acceptance/3` to `/acceptance/0`. Dropping, swapping or rewriting the `REGRESSION` assertion exposed the first difference at `/specification/bdd_scenarios/4/steps/2` even with unchanged test IDs and count. |
| `/acceptance/1` | `BOUNDARY`, `ORDER` | At 42,000 ms, the numeric comparator accepted 41,500 and 42,500 and rejected 41,499 and 42,501. Replacing 41,499 with 42,501 or truncating the reversed sequence preserved the verdict but failed input validation. Expectations derived from the player or a journal were rejected. |
| `/acceptance/2` | `INVENTORY`, `FILTER`, `ORDER` | The [runner][runner] matched the plan to generated source, discovery, selection, xUnit results and per-case receipts in the `GeneratedPlayerTests` target. Checks rejected mismatched runs, revisions, loaded test images, fault selections, XML and logs. A passing control could not cover the mutant. |
| `/acceptance/3` | `SURVIVOR` | Repeating generation produced identical address catalogs and Swift source. The ten-test baseline missed `forgetZero`. The full suite detected all five seeded defects in separate runs. |

### Three different ways to miss a result

- **Omitted.** For a three-case plan the generator emitted only `lower`
  and `upper`. Both passed. The inventory named `restart` as `omitted`.
- **Filtered.** The full suite generated `restart` but skipped it. Ten
  cases passed and `restart` had `no_result`. Running only `restart`
  then gave it a pass and left the other ten at `no_result`.
- **Lost observation.** The `loss` test ran and passed because the model
  returned `unknown` for `[null, 42000]`. The first slot remained missing.

The three open rows were `token` (`missing_binding`), `delivery`
(`unsupported_step`) and `foreign` (`missing_expectation`). No other
test filled them.

[Repeat the experiment][run] and compare `summary.json` with each
`account.json`. This checks a hand-reviewed table, numeric inputs and
scripted slots in a local Swift client. It supplies no general translation
from prose, live display observation or delivery evidence. Findings remain
`provider_reported` with `bdd_verdict` and `admission` at `not_evaluated`.

[52]: https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml
[58]: ../../specs/nodes/SPECLINK-SPEC-0058.yaml
[59]: ../../specs/nodes/SPECLINK-SPEC-0059.yaml
[client]: https://github.com/0al-spec/SpecLink/tree/34c009daac5951cb653fd2dbdd612a89dd9c06f6/Experiments/GeneratedPlayerTests
[developer]: https://github.com/0al-spec/SpecLink/tree/9f6bbed3c664adfd05e4e7b5db400f68f4308174/Developer
[run]: ../../../Experiments/GeneratedPlayerTests/README.md
[table]: ../../../Experiments/GeneratedPlayerTests/review.json
[model]: ../../../Experiments/GeneratedPlayerTests/Sources/PlayerFixture/Player.swift
[runner]: ../../../Experiments/GeneratedPlayerTests/check.py
[inventory]: ../../../Experiments/GeneratedPlayerTests/inventory.py
[bindings]: ../../../Sources/SwiftProofBindings/Addresses.swift
