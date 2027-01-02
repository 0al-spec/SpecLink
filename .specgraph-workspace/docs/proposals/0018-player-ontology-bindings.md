# 0018 · Check the meaning of a Player binding before playback

**Proposed · 2 January 2027.** [Draft 0063](../drafts/0018/SPECLINK-SPEC-0063.yaml)
describes a local pilot before [M14](../../specs/nodes/SPECLINK-SPEC-0060.yaml).

A Swift adapter can name a real relation and still describe the wrong
operation. It can also request the right type of video and show a different
clip. Which mistake can an agent fix before running the player?

The `speclink` SpecDraft records the proposal at revision
`8bfeb18068644bf7a2386ba4d483a952` under `player-ontology-scope`,
`player-ontology-shape`, `player-ontology-feedback` and `player-ontology-deps`.

## What should the agent find?

Start from [0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml) and
[the Player contract](../../../Examples/PlayerResume/SpecScenarios.json).
Pin the node, passport `fp.speclink.player.resume`, binding `resume-position`,
criterion `player.resume.preserves-position` and site `ResumePosition.perform`.
Keep the position promise at `/acceptance/0` and its regression check at
`/acceptance/1` distinct.

Review two required uses in advance. Both share that site. Each has its
own address and projects roles from a Swift declaration into the
[playback vocabulary](../../../Examples/PlayerResume/Ontology/package.yaml).
All names below belong to `playback`.

| Use | Relation | Subject | Action and required fields | Object |
| --- | --- | --- | --- | --- |
| Request | `VideoResumption` | `Player` | `ResumeVideo(session: Ref<Session, String>)` | `Video` |
| Observation | `FramePresentation` | `Renderer` | `PresentFrame(positionMS: integer, video: Ref<Video, String>)` | `Frame` |

The site locates the command. In [PlaybackBridge](../../../Examples/PlayerResume/Sources/PlaybackModel/PlaybackBridge.swift)
the request describes a call retrospectively. Only the returned report
supplies the session ID. Player and renderer handles are local to the model.
The observation uses the first slot of that attempt, including its actual
video. An unobserved slot produces no presentation record.

The [SwiftPM plugin](../../../Examples/PlayerResume/Plugins/GeneratePlaybackOntology/plugin.swift)
uses the Ontology package's `ontologyc` to generate Swift types. The
[Player gate](../../../Tools/check-player-example.py) requires the manifest
and lock to pin the same remote revision. It generates fresh IR separately
with that compiler and runs `spec-ontology` before building `Current`.
The adapter is package-scoped. SpecLink checks its local mapping. Neither a universal
`perform` protocol nor one Swift type per ontology term is required.

## What can we check?

1. **Resolve the declaration.** Compare each expected use with the adapter
   source and the IR for `org.example.playback` at `0.1.0`. Resolve the
   qualified relation, all three roles, required fields and reference
   targets. A marker alone supplies no evidence of the role mapping.
   SwiftSyntax follows supported local `let` chains and checks explicit
   role types in the adapter. [CurrentUsage](../../../Examples/PlayerResume/Sources/SpecOntology/CurrentUsage.swift)
   checks that `Current.main` passes a local `PlaybackBridge.resume` result
   to `show`, which switches on `PlaybackBridge.first(report)` for that
   attempt. This checks source structure. It cannot establish execution.
2. **Compile the projection.** Type-check the Swift expressions that
   supply those roles. Passing a video reference as the resume session
   must fail. A well-typed presentation in the request slot still fails
   the first check.
3. **Observe the model.** Fix the target before resume. A known zero for
   this clip and session wins over 42 seconds from the API. With unknown
   history and a 42,000 ms target, accept 41,500 and 42,500 ms and reject
   either limit exceeded by 1 ms in the numeric comparator. Those four
   comparisons add no playback attempts. Check the first frame for this attempt
   independently of the decision, play argument and receipt. Another clip
   at 42,000 ms violates the promise. A missing first observation stays
   `unknown`. A later match repairs neither case.

## What should the agent change?

Run the [gate from the repository root](../../../Examples/PlayerResume/README.md#запуск)
with Swift 6.4 or newer. Inspect the [JSON report](../../../Examples/PlayerResume/Sources/SpecOntology/PlayerCheck.swift).
The two addresses end in `/resume` and `/present`, corresponding to
`PlaybackBridge.resume` and `PlaybackBridge.first`. A complete static match
has `required=2`, `matched=2` and zero `invalid`, `gaps` and `unresolved`.

- **Wrong relation.** SwiftPM compiles [a separate adapter](../../../Examples/PlayerResume/Tests/SpecOntologyTests/ForeignRelation.swift)
  that returns a complete `FramePresentation<String>` for the request.
  [The negative control](../../../Examples/PlayerResume/Tests/SpecOntologyTests/SpecOntologyTests.swift)
  reads that same source and expects `matched=1 invalid=1` against fixture
  IR. The working client keeps its original adapter. For a real mismatch,
  locate `bindings[]` by `address`, open `function` at `line` and compare
  `expected.id` with `observed.id`. Restore `playback:VideoResumption` and
  its roles at `/resume`. An absent relation may leave only `marker` and
  `diagnostic` as clues.
- **Missing use.** An absent method in an otherwise readable bridge counts
  as a gap. Repeating the other method cannot cover it. Switching on
  `report.first` directly leaves a `/present` gap at `Current.show`, even
  with a comment or an unused call to the adapter.
- **Unavailable evidence.** Missing or stale IR gives `unresolved=2`.
  Restore the input named in the report's `diagnostic`. Unsupported syntax
  can leave just one binding unresolved. Inspect its own `diagnostic`.

In preflight these findings yield local `needs_rework` and stop the gate before playback.
The counters describe what the checker could establish. Even two matches
cannot establish ID equality, a successful build or a correct first frame.
If the Swift build then fails, the gate reports `needs_rework` with
`stage=Current` and keeps the static result under `ontology`. Only a
successful build lets the gate run the client and check the model tests.
Running `Current` alone skips this preflight.

These measures describe two bindings. They establish no token savings,
physical display, M14 level or lifecycle transition. Local observations
remain `provider_reported` with admission `not_evaluated`.
