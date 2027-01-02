---
name: speclink-player-example
description: Compare the runnable Player.resume() example with its target design at every SwiftProof milestone and whenever public APIs, bindings or scenarios change in SpecLink. Use for implementation and PR review, including changes outside Examples/PlayerResume.
---

# Review the Player example

1. Read the active milestone node and `SPECLINK-SPEC-0052.yaml` in
   `.specgraph-workspace/specs/nodes/`. Trace the affected scenario through
   `Examples/PlayerResume/{SpecScenarios.json,scenarios.json}`. Distinguish
   the position promise at `/acceptance/0` from the regression check at
   `/acceptance/1`.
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
   or admission.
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
