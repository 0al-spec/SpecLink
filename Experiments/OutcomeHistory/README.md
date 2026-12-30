# Outcome history for offline review

The [PlayerResume pilot](../PlayerResume/README.md) has two builds from
one source commit. Both receive 42 s. The first displayed frame differs.
An activation of the original binary after rollback has its own observations.

## Export

Use Python 3.10+ from a trusted checkout with the measured commit in its Git
history. Use a private, immutable format 2 archive. Obtain the expected
revision and **replay** SHA-256 independently, for example from the
[R3 and R4 record](../../.specgraph-workspace/docs/reviews/player-resume-outcome.md#replay-and-trust).
For a fresh run, record both pins at collection. From the repository root run

```sh
python3 -B Experiments/OutcomeHistory/export.py \
  --archive "$RUN" --revision "$MEASURED_COMMIT" \
  --replay-sha256 "$REPLAY_SHA256" --output "$PRIVATE/history.json"
```

The command creates one new mode 0600 file outside the archive. It prints
the export SHA-256 for an independent consumer pin. Keep the file private
under the pilot's one-day retention limit. The exporter calls the existing
Python replay locally. It never launches archived programs. It rejects
dirty runs and compares the complete measured source inventory with
regular blobs at the selected Git commit, including the passport and the
canonical node. The replay pin covers the program and checker digests.
This checks local consistency under the operator's pins. It cannot independently
prove the binary was built from these sources or authenticate the observer.
The collector accepts both passport revisions 0.1.0 and 0.1.1 with their
respective source pins. Replay cannot verify the optional live launch echo.

## Contract · `speclink.outcome_history.v1`

[history.py](history.py) assembles the inventory. [export.py](export.py)
owns all player-specific paths, target semantics, names and case selection.
Each document describes one local run, one policy, one specification node,
one passport shared across builds, and one focused criterion with integer
readings. Keep separate runs in separate documents.

- `trust=provider_reported`, `scope=local`, `admission=not_evaluated` are fixed.
  `provenance` pins repository, full Git commit, run, passport, spec bytes,
  measured sources, policy, plan, checker comparison and replay by digest.
  The commit and the node's content hash serve different purposes.
- `criteria` lists every passport criterion ID and acceptance pointer in
  passport order. For every activation the adapter must supply one row per
  criterion in `obligations`. The shared projection rejects missing and
  unexpected rows. When the source explicitly reports no tests or attempts,
  the adapter passes `{"tests": 0, "attempts": []}`. For example, PlayerResume
  verifies the expired-token row before exporting that empty record.
- `builds` pins each unique installed artifact, flags and test bundle.
  `activations` preserves order, enabled state, artifact and distinct
  activation identity. An activation can repeat a build. Never add together
  repeated build tests or infer a new build from an activation.
- `focus` selects a criterion, roles for the observation sketch, unit and
  condition digest. Every activation has one selected attempt for that
  criterion. PlayerResume preselects reference, flag-off, regression and
  restored. All share the same mode, media, initial state, API input and
  expected target. Other cases remain available as controls. The controlled
  dimensions are build and enabled state.
- Each attempt pins its ID, operation, journal and conditions. IDs are
  SHA-256 hashes of lowercase UUIDs. Only numeric readings, bounded codes
  and flags leave the journal. The outcome belongs to the first effect.
  A later frame cannot replace it. A different received value remains
  visible even when the effect meets the criterion. A disabled feature
  is `unavailable`. A missing first observation is `unknown`.
  A wrong video may have the expected timestamp and still be `violated`.

## Check

Run `python3 -B -m unittest discover -s Experiments/OutcomeHistory -v`.
CI uses synthetic input and a temporary Git repository. The local exporter
also replayed R3, R4 and three [0.1.1 archives](../../.specgraph-workspace/docs/reviews/generic-outcome.md#reproducibility)
at their respective commits. Each checked 74 measured source files and
retained all 20 attempts across four activations, including deliberate faults.
No new player launches count towards those totals.
