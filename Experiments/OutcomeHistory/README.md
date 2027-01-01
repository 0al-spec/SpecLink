# Outcome history for offline review

The [PlayerResume pilot](../PlayerResume/README.md) runs two builds from
one commit. The first activation of A includes two attempts with the same
42 s target and the same `conditions_sha256`. Only one enters the comparison.

| Plan case (`scenario_id`) | Condition hash prefix | `selected` | Purpose |
|---|---|---|---|
| `reference` | `a05dcccc682d` | `true` | Establish the initial result for A |
| `new-session` | `a05dcccc682d` | `false` | Check that prior playback in another process has no effect |

The hash covers mode, media, API position, prior state and expected target.
The exporter uses a predefined selection for each activation. For the
initial activation, `selected_scenario_id` is `reference` regardless of
either outcome.

## Export

Use Python 3.10+ in a trusted checkout with the measured commit in its Git
history. Start with a private, immutable PlayerResume format 2 archive.
Obtain the full commit ID and **replay** SHA-256 independently at collection
or from a [pinned run record](../../.specgraph-workspace/docs/reviews/player-resume-outcome.md#replay-and-trust).
From the repository root run

```sh
python3 -B Experiments/OutcomeHistory/export.py \
  --archive "$RUN" --revision "$MEASURED_COMMIT" \
  --replay-sha256 "$REPLAY_SHA256" --output "$PRIVATE/history.json"
```

Choose a new path outside the archive. The exporter creates a mode 0600
file and prints its **export** SHA-256 for the consumer. Keep the archive
and export private under the pilot's one-day retention limit.

**Upgrading from v1.** Run the same command on the pinned format 2
archive with the original revision and replay pins. Pin the new export
separately. A v1 file alone lacks the case codes. Never backfill them
from order, outcomes or matching conditions. Re-exporting the same run
provides no independent observations.

## Contract · `speclink.outcome_history.v2`

One document describes one run with a shared specification node, passport,
policy and focused criterion. `builds` binds each artifact to its flags and
test bundle. Activation order, availability and artifact identities survive
export. Only bounded codes and approved readings leave the journal.

- [The exporter](export.py) checks each plan case name against the
  [experiment matrix](../PlayerResume/pilot.py) and replay. Each attempt,
  including every control, carries that name as `scenario_id`. It must
  match `[a-z][a-z0-9_-]{0,63}` in full and be unique within one criterion
  in one activation. Other criteria, activations and runs may reuse it.
- Each activation declares `selected_scenario_id` for `focus.criterion`.
  [The projection](history.py) requires exactly one attempt with
  `selected=true` for that criterion, matching the declared case and
  `focus.conditions_sha256`. All other attempts have `selected=false`.
  PlayerResume selects `reference`, `flag-off`, `regression` and `restored`
  in activation order. Rollback to A has a fresh activation and attempt.
- Plan codes are local to the experiment. SpecGraph addresses BDD scenarios
  separately at the pinned revision. For example, [SPECLINK-RESUME-0052-SCOPE](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml#L72)
  describes two launches. The export records the node `SPECLINK-SPEC-0052`
  and criterion pointers such as `/acceptance/0`. The optional [BDD
  projection](#bdd-scenarios) joins those cases without changing v2.
- Each activation lists all passport criteria in order. A missing row
  invalidates the input. Only an explicit observation inventory can supply
  `{"tests": 0, "attempts": []}` for expired-token handling.
  Count build tests once even when a build returns. Keep controls in coverage and compare only selected
  attempts. A different play input can still yield the correct first frame.
  A missing first reading leaves `unknown` even if a later frame matches.
  Confirmed disablement gives `unavailable`.

## BDD scenarios

For the pinned PlayerResume passport 0.1.1, the [Swift generator](../../Sources/ScenarioProjection)
reads the native SpecGraph scenarios and [case map](../../Examples/PlayerResume/scenarios.json).
Use the same trusted checkout as the [Swift tests](../../Examples/PlayerResume/README.md).
Use a fresh archive from the [generated Player run](../OutcomeGeneration/README.md).
The earlier R3 and R4 pins support history v2 only. Their passport and
plan source differ from the revisions in this map. Build the tool outside
the archive and give [the reader](scenarios.py) its absolute path.

```sh
umask 077
swift build --package-path Developer --product spec-scenarios --force-resolved-versions
BIN=$(swift build --package-path Developer --show-bin-path)
"$BIN/spec-scenarios" --outcome-catalog Examples/PlayerResume/SpecScenarios.json \
  > "$PRIVATE/catalog.json"
python3 -B Experiments/OutcomeHistory/scenarios.py \
  --archive "$RUN" --revision "$MEASURED_COMMIT" \
  --replay-sha256 "$REPLAY_SHA256" --spec-scenarios "$BIN/spec-scenarios" \
  --output "$PRIVATE/scenarios.json"
```

This replays the verified inputs for v2 and writes a separate
`speclink.outcome_scenarios.v1` document under the same retention limit.
The node, passport and plan source must match the measured run. The map
and generator inputs are pinned separately at read time. The current selectors
contain only a profile and a passport digest. For an older catalog with authored
adapters, use its original bindings, contracts, manifest and Swift declaration
together. A change to the generator inputs changes the catalog pin even when
all twelve scenario keys agree. Use
`history_sha256` to match the v2 export and `catalog_sha256` to match
the exact bytes of `catalog.json`. `--outcome-catalog` requires an Outcome
profile. The detailed `spec-scenarios --explain` output includes declaration
metadata and has a different digest.

Earlier clients can still supply `--generator "$BIN/ScenarioGenerator"`
from the PlayerResume package. Its `--explain` output matches the v1
catalog above. For each side of a HyperReview `outcome-diff`, retain the
v2 history, scenario projection, raw catalog and independent SHA-256 pins
for the history and projection. Never share the private run archives.

Each row names the canonical scenario in `id` and its test key in `key`.
Each observation retains its local case code in `scenario_id`. For example,
`REGRESSION` addresses `/acceptance/1`, while the position measurement
addresses `/acceptance/0`. The same attempt can inform both `REGRESSION`
and `ROLLBACK`. Count distinct attempts using `attempt_count`.
`other-api` stays in `unmapped`. `FOREIGN`, `INVENTORY` and `REPLAY`
need checks beyond individual attempts, so their observation lists stay
empty. The expired-token criterion remains unobserved. The projection
reports `bdd_verdict=not_evaluated` and `admission=not_evaluated`.

## Trust and checks

The exporter rejects dirty runs, checks measured files against Git and
replays locally without executing archived programs. `provenance` pins the
repository, commit, sources, node, passport, policy, plan, comparison and
replay. Run, activation, attempt and operation IDs are SHA-256 hashes of
lowercase UUIDs. For independent comparisons, keep separate exports and
pins. Never reuse attempt IDs, operations or journals across runs, even
for controls. Matching digests cannot authenticate the observer, prove
the binary's origin or repeat the live launch check. The reader accepts
passport revisions 0.1.0 and 0.1.1 with their respective source pins.

Results stay `scope=local`, `trust=provider_reported` and
`admission=not_evaluated`. Run the [synthetic checks](test_export.py)
with `python3 -B -m unittest discover -s Experiments/OutcomeHistory -v`.
