# 0015 · What can Swift derive from one reviewed contract?

**Proposed local experiment.** The [three-domain trial](../reviews/generic-outcome.md)
required the same Swift names and probe selection in two places. A command
that simply passed a request to the device also needed a handwritten
`@SpecObject`. [Draft 0055](../drafts/0015/SPECLINK-SPEC-0055.yaml) asks
which declarations can disappear while preserving the checks.

## Select a contract once

A reviewed contract per profile names the allowed Swift types, call shape,
command mode and observation roles. Validate its criterion, binding and
probe against the pinned FeaturePassport. Keep the probe level separate
from the required level. For example, the player presentation probe is
L7 even though the passport requires L8.

The selection contains only `profile` and `passportDigest`. Reject an
extra owner, criterion or probe even if it repeats the reviewed value.
The digest identifies the selected bytes. The contract still needs review.

| Mode | Author supplies | Generator supplies |
| --- | --- | --- |
| `forwarded` | A device implementing the typed operation | A concrete internal `@SpecObject` whose `callAsFunction` passes `Device.Request` to the device and returns `Device.Reply` |
| `custom` | A handwritten `@SpecObject` with domain behavior | The checked call around that command, preserving its typed reply |

Keep the public calls `try Admit(request)` and `try player.resume()`.
Exercise a custom command in a separate print client. Make its behavior
distinguishable from plain forwarding. Both modes use the same evaluator.
The author still supplies the independent target rule, scope and sensor,
the first-effect comparison and the report projection.

## Inspect the derivation

Use `--explain` on the same inputs as generation. Check the resolved
criterion, binding, probe, roles, evidence levels, Swift call and command
mode against the contract and emitted Swift. Distinguish the types Swift
resolves from facts the author supplies. An explanation establishes no
execution or observation.

Count top-level fields per profile across the two input rows. The
[previous design](0014-generic-outcome.md) at `c32199c9` used 17 contract
fields and 10 selection fields (27 total). Test whether 18 contract
fields and two selection fields (20 total) preserve the same controls.
List the handwritten work that remains. The count measures declarations only.

## Draft review

Repeat the [0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml) live comparison
and rollback. Keep injected readings and numeric limits separate from real
launches. A generated command still needs an independent first observation.

| Pointer | Scenario suffixes | Question |
| --- | --- | --- |
| `/acceptance/0` | `SELECT`, `REJECT` | Can a selection silently change the reviewed binding? |
| `/acceptance/1` | `FORWARD`, `CUSTOM`, `TYPE` | Which command ran and which reply did it return? |
| `/acceptance/2` | `EXPLAIN`, `DRIFT` | Can the review output disagree with generation? |
| `/acceptance/3` | `GATE`, `FRAME`, `SESSION`, `ROLLBACK`, `FAULTS` | Did the ordinary calls preserve first-effect semantics? |
| `/acceptance/4` | `COUNT` | What did the author stop repeating? |
