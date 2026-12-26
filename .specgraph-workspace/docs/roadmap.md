# SpecLink product roadmap

Open [0016](drafts/SPECLINK-SPEC-0016.yaml) and follow the refinement tree. Each number below is the suffix of a stable SPECLINK-SPEC ID. All nodes are candidates. The [preview layout](roadmap.yaml) attaches the seven older roots without editing their pinned sources.

| Track | How to read it | What to check next |
| --- | --- | --- |
| [0017 · Decision foundations](drafts/SPECLINK-SPEC-0017.yaml) | 0001–0005 cover catalog, rule entry, Route, Supervisor and linked decision use. See the [pilot inventory](reviews/0007-core-mvp/inventory.md). | Compare a substituted consumer input with a missing one. |
| [0007 · Core MVP](drafts/SPECLINK-SPEC-0007.yaml) | 0007–0015 have a [criterion review](reviews/0007-core-mvp/review.md) at a specific revision. | Review the stale refusal boundary at 0008#/acceptance/1 and obtain an independent replay at 0015#/acceptance/3. |
| [0018 · Elegant Objects](drafts/SPECLINK-SPEC-0018.yaml) | 0019–0023 group fourteen findings from the architecture review of d67b7b0. The [earlier trials](reviews/0007-core-mvp/prompt-release.md) establish a baseline. | Start with 0019. Replay a known first match with a later gap and an unknown prefix before changing Route. |
| [0024 · Swift macros](drafts/SPECLINK-SPEC-0024.yaml) | 0025–0028 expand [M1–M4](../../Design/MacroRoadmap.md). Some manual mechanisms already exist. | M1 compares three declaration styles, including a filtered test and a foreign catalog. |
| [0029 · Product integration](drafts/SPECLINK-SPEC-0029.yaml) | 0006 covers optional diagnostics. 0030–0034 cover mapping, lenses, SIB, admission and distribution. | Check a versioned criterion mapping and structural signal independently. |

## Reading progress

The Core title summarizes the historical review across its subtree. Other Core titles count their own criteria. The inspector names the review revision and the zero-based pointers still open. Use the original draft and the review record for a decision. A fraction counts exercised cases only. It does not measure implementation completeness. The preview never creates acceptance evidence, claims a fresh test run or promotes a draft. The SpecSpace Gaps view also counts raw inputs and missing execution history.

Scope and release decisions remain open. [RFC 0245](https://github.com/0al-spec/SpecGraph/pull/971), [RFC 0244](https://github.com/0al-spec/SpecGraph/pull/970) and [SpecSpace #468](https://github.com/0al-spec/SpecSpace/pull/468) are design dependencies. The [telemetry proposal](proposals/0006-speclink-opentelemetry.md) is optional. A proposed dependency edge expresses a prerequisite for a trial. A related link supplies context only.

## Local preview

From a full SpecLink clone with the revision named in the Core review, use a trusted SpecGraph checkout with its Python environment and a prepared SpecSpace checkout. Tested with SpecGraph `a7531de8` and SpecSpace `11ba73c0`. Point `sg` and `ss` to their absolute paths. Use a fresh output directory. The following commands keep the API on loopback and separate its writable scratch directory from the source files.

```sh
py="$sg/.venv/bin/python"
out="$(mktemp -d)"
"$py" -B Tools/preview-roadmap.py "$sg" "$out/roadmap" &&
mkdir "$out/dialogs" &&
"$py" -B "$ss/viewer/server.py" --host 127.0.0.1 --port 8001 \
  --dialog-dir "$out/dialogs" --specspace-state-dir "$out/state" \
  --spec-dir "$out/roadmap/specs/nodes" --runs-dir "$out/roadmap/runs"
```

In a second terminal run `cd "$ss/graphspace" && SPECSPACE_API_PORT=8001 npm run dev -- --host 127.0.0.1 --port 5175` with the same SpecSpace checkout. Open [SpecSpace](http://127.0.0.1:5175/). Select All, Dagre, Core, Curve. Collapse the five tracks above and fit the view for an overview. Expand Swift macros and select 0025 to see M1 and its native scenario. The Links and All edge presets reveal additional references.

The builder reads the source drafts, verifies the Core inventory, checks graph membership with the product advisor and writes a fresh preview. It leaves the source workspace's `specs/` untouched. Never copy the display titles or derived parent edges back into pinned inputs. Input paths refer to the original workspace. The generated `roadmap.json` records source and preview hashes and the criterion review. The scenario projections use the exact preview bytes. Regenerate in a fresh directory after changes and point the API at it. The running server displays a snapshot.

The planning index describes the draft subtree in isolation. It has no implementation baseline. Work rows do not count completed or outstanding changes in the Swift source. Activity and proposal trace records cover this isolated workspace only. No application credentials, production telemetry or public endpoint are needed.

## Structural checks

Run `"$py" -B Tools/test-roadmap.py "$sg"` for the projection and negative controls. From the generated workspace run `"$py" -B "$sg/tools/supervisor.py" --target-spec SPECLINK-SPEC-0016 --observe-graph-health --output-mode full`. Repeat for a child to inspect local findings. The root alone does not summarize all child warnings.

In the initial projection, 0001 and 0003 each contain six criteria and 0005 contains seven. These exceed the Supervisor's five-criterion atomicity threshold. Review their boundaries before splitting. Reordering existing criteria could invalidate external references.
