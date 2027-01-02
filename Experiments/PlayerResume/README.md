# PlayerResume on one Mac

This local [0012 experiment](../../.specgraph-workspace/docs/proposals/0012-player-resume.md)
asks what appeared first after resume. The [frozen 0052 fixture](Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml)
pins the rule used by this SDK experiment. Its [FeaturePassport](passport.json)
includes a silent expired-token coverage control. The product requirement
lives in [Player](https://github.com/0al-spec/Player) at `PLAYER-SPEC-0001#/acceptance/0`.
The [current SpecLink node](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml)
covers the SDK contract. The harness reports each attempt
under its activation. Findings are provider-reported and admission stays
unevaluated.

For an offline comparison of the two builds see the
[versioned outcome export](../OutcomeHistory/README.md). It replays a
sealed format 2 run and checks the measured files against Git.

## Run once

Use an interactive macOS desktop with an unlocked Metal display, the Swift
toolchain specified in [Package.swift](Package.swift), Git and Python 3.10+
with its standard library. Run from this package in a Git checkout. Choose
private absolute paths on a writable build volume. Set `run` to a **fresh**
directory outside the checkout. Keep SwiftPM scratch space separate from the
run and allow the cache to supply the pinned dependencies. Use one collector
at a time. Each attempt launches a new process. A small AppKit window shows
the synthetic clips.

```sh
python3 -B pilot.py run "$run" --scratch-path "$scratch" --cache-path "$cache"
python3 -B pilot.py replay "$run"
python3 -B pilot.py replay "$run" --json
python3 -B pilot.py controls "$run"
```

The run command also accepts `--json`. Progress goes to stderr. Replay and
controls are read-only and need only the matching scripts and the complete
retained directory. Keep all retained files private for at most one day,
including the installed executables and checker. A failed collection leaves
its partial directory for diagnosis. Choose another directory for a fresh
run. A missing seal or inconsistent identity blocks replay.

## Which call produced the capture?

Draft passport `0.1.1` pins the Swift sources at
`0e1f36d3fe0b766c91ca1788a0bc0898603e944f` for the optional `launch`
field in [Entry.swift](Sources/PlayerResume/Entry.swift). The
[generated call experiment](../OutcomeGeneration/README.md) checks the
echo during the live call and removes it before passing the journal to
the archive collector. Offline replay cannot verify that exchange.

Standalone runs omit `launch`. The first-frame rule stays the same.
Archives using passport `0.1.0` remain readable when their source digests
match that revision.

## Read the evidence

1. Before building, `plan.json` pins the candidate bytes, passport, source
   digests, cases, rule, activation order, test selection, flags and allowed
   fields. New runs require format 2 and the pinned canonical node.
   The plan stores its repository path and the SHA-256 of the retained
   `candidate.yaml`. `commit` identifies the checkout HEAD. `dirty` covers
   the measured sources. The same video in this session gets its known position, including
   zero. Otherwise the saved API value applies. The inclusive tolerance is
   500 ms of media time.
2. Separate SwiftPM builds produce A and B. B forces the first start to zero.
   Each runs the two XCTest methods in the passport binding. The projections
   record the selected passing methods, test bundle digest, toolchain and
   executable digest. These tests stop at policy and call delivery. The pilot
   copies the executables byte for byte into two private directories in one
   local channel. `active.json` selects A, B disabled, B enabled and finally
   the installed A again. Each activation retains its own selector and logs.
3. The parent checks the selected file and activation around each child
   process, supplies a unique attempt and records a fresh launch. The child
   supplies a unique session and operation. Local TracePins UUIDs scope the
   in-process trace. The parent connects the actual binary and manifest
   through the plan digest, activation, command path and child response.
   Replay checks the linked decision, input and output, actual entry into
   play and the observer's operation and slot. An argument discrepancy
   remains visible independently of the first-frame verdict.
4. The observer reads the submitted drawable texture, decodes the video
   and 100 ms frame index from its marker and waits for the same drawable's
   presentation callback with positive presentation time. The probe can
   retry identical pixels after Metal reports a dropped drawable. It records
   that count. This boundary supports local Metal presentation only. It
   cannot establish viewer attention or production exposure. The local
   observer, slot assignment and producer are trusted. The seal detects
   changes under the retained inventory and supplies no external attestation.

## Compare two readers

The collector explicitly builds [ResumeOutcome](Sources/ResumeOutcome) from
the same package in A's host scratch directory. SwiftPM may build another
copy during B's tests. The collector invokes only the checked A product.
It sends all 20 validated journals in one batch in plan order,
including the disabled attempt. For each journal it supplies the run,
activation, build, attempt, flag, requested video and expected media time
fixed before launch. The Swift checker sees no Python verdicts. Python's
original rule and the independent controls still apply.

Before sealing, four separate numeric checks use an in-memory copy of the
reference request with a synthetic 42 s projection, even if the actual
first presentation was wrong or unobserved. Moving the target by ±500 and
±501 ms must make Swift accept both limits and reject both values just
outside. These checks add zero player launches and zero journal entries.

`outcomes.json` records the plan and checker digests. Each Swift answer
returns the attempt ID, observed operation ID and outcome. Python checks all
three before attaching the activation, shipped artifact and journal digest.
Missing, foreign, repeated, reordered or disagreeing answers stop collection
before the seal. Offline replay recomputes the
Python findings and compares them with the retained Swift answers.
It only hashes the private copy of `ResumeOutcome`. The producer and inputs
are shared, so agreement establishes local consistency.

Historical archives without a format field keep their original draft
revision and output. A replay rejects archives mixing draft data with
format 2 evidence. A new run always uses the canonical node.

Compare A's reference with enabled B's regression and rollback A. A later
matching presentation leaves a wrong first frame violated. A missing first
record leaves the outcome unknown even when a later observation exists.
Presentation errors have an explicit field. They can also prevent a full
collection. `other-video` establishes the original position in one process
before requesting the other clip. Its successor `new-session` launches the
original clip with a fresh session. The report retains both attempts.

The controls command checks the expected matrix, numeric limits and
in-memory substitutions against the retained run. Its rejected substitutions
and comparator checks are separate from the recorded executions. It exits
nonzero if a required control fails. The run and replay commands print
findings, including deliberate violations and gaps. Their exit codes
describe collection or replay integrity.
