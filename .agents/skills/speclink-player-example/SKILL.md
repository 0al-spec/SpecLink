---
name: speclink-player-example
description: Compare the runnable Player.resume() example with its target design at every SwiftProof milestone and whenever public APIs, bindings or scenarios change in SpecLink. Use for implementation and PR review, including changes outside Examples/PlayerResume.
---

# Review the Player example

1. Read the active milestone node and `SPECLINK-SPEC-0052.yaml` in
   `.specgraph-workspace/specs/nodes/` for SDK scope. Trace the example through
   `Examples/PlayerResume/{SpecScenarios.json,scenarios.json}` to the
   [frozen 0052 fixture](../../../Experiments/PlayerResume/Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml).
   Its `/acceptance/0` names the position promise and `/acceptance/1` the
   regression check. Keep those pins and findings separate from the current
   SDK node and [Player](https://github.com/0al-spec/Player) `PLAYER-SPEC-0001#/acceptance/0`.
2. Compare `Current.swift`, `Target.swift`, `Tests/` and `README.md` in that
   example. Follow what the author writes, what the generator supplies,
   what the app calls and what the observer can see. Keep Current runnable
   through public APIs. Target is excluded from SwiftPM. Change it only
   for a reviewed design decision. Fix generator inputs or templates and
   regenerate. Never edit generated files.
3. Compare observed attempts with the tests and README. Fix the expectation
   independently before resume. A known position for this video and session
   wins, including zero. Otherwise use the saved API time. For each attempt,
   separate decision, play argument and receipt from the first presentation.
   Check that first frame for the requested video and time (±500 ms inclusive).
   A later match cannot repair a wrong start or resolve a missing first
   observation (`unknown`).
4. Check milestone claims against `.specgraph-workspace/docs/reviews/`.
   M11 compares readings of the same facts. M12 demonstrates typed wiring
   in ParcelProof. M13 generates selected model tests. A scenario key or
   passing model test cannot establish full BDD execution, actual display
   or admission. For M15 use the [matching graph snapshot](../../../Experiments/DeliveryLevels/Lenses.md#inspect-in-specspace).
   Expect `unavailable` when the current SDK node replaces the pinned node.
5. Run Current and the tests from the repository root using the CI check.
   Set `scratch` and `cache` to separate SwiftPM paths for this checkout
   of `Examples/PlayerResume`. Follow the local TB5 policy where applicable.

   ```sh
   python3 -B Tools/check-player-example.py --scratch-path "$scratch" --cache-path "$cache"
   ```

   For binding changes, also inspect `spec-scenarios --explain` using the
   Developer package command in `Examples/PlayerResume/README.md`.

In the PR, name the milestone or trigger, the gap closed or remaining,
the files updated or why no change was needed, and the relevant commands,
outcomes or blockers. A review can leave both examples unchanged.

## Check the two ontology bindings

Use the step 5 gate (Swift 6.4+). Preflight checks the real bridge against
fresh IR from pinned `ontologyc` before building `Current`. Expect two matches.
SwiftPM also compiles [a separate wrong adapter](../../../Examples/PlayerResume/Tests/SpecOntologyTests/ForeignRelation.swift).
`compilableForeignRelation()` checks that same source against fixture IR.
Expect `matched=1 invalid=1` at `/resume` inside the test. Leave `Current` intact.

Trace typed `let` chains in the adapter and direct uses in `Current.swift`.
Follow a `PlaybackBridge.resume` result into `show` and its report into
`switch PlaybackBridge.first(report)`. Reading `report.first` instead leaves
a `/present` gap even with an unused call. Keep unsupported flows marked
`unresolved` separate from confirmed bypasses. Syntax cannot prove execution.

Inspect `address`, `function`, `line`, `expected`, `observed` and `diagnostic`. Restore
unresolved inputs before claiming a mismatch. Report bindings, build and
model verdicts separately. No display, admission or M14 claim follows.
