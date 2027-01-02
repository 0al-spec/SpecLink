# M15 · Why can a passing test coexist with a wrong first frame?

This local [0061 pilot](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0061.yaml)
follows one [0052](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml)
promise across seven read-only lenses. In the planned B1 regression,
the test expects 42 seconds at `play`. A first frame at zero would still
violate the criterion even if the next frame showed 42.

## Collect and replay

From the SpecLink root use the [M14 prerequisites](README.md#reproduce-from-the-repository-root).
Set `out` to a new absolute directory outside both checkouts and separate
from `work`, `scratch` and `cache`. Keep the files private for at most one day.

```sh
umask 077
mkdir "$out"
python3 -B Experiments/DeliveryLevels/lenses.py collect \
  --source "$(git rev-parse HEAD)" --work "$work" \
  --scratch-path "$scratch" --cache-path "$cache" > "$out/lenses.json"
```

On success, save the final JSON line from stderr separately. Set `digest`
to its `digest` value and `arguments_digest` to `argumentsDigest`, including
both `sha256:` prefixes. They pin the private rollout and argument tests
respectively. Replay with the matching checkout and trusted reader.

```sh
python3 -B Experiments/DeliveryLevels/lenses.py replay \
  --evidence "$work/evidence" --digest "$digest" \
  --arguments "$work/arguments.json" --arguments-digest "$arguments_digest" \
  --reporter "$scratch/reporter/delivery-report" > "$out/replay.json" &&
cmp "$out/lenses.json" "$out/replay.json"
```

Replay adds no executions. Give the viewer and agent only the scoped
`lenses.json` under `local-reviewer-v1`. Keep the two inputs and logs private.

## Inspect in SpecSpace

Use the SpecSpace `codex/m15-product-lenses` branch. Start the
[roadmap backend](../../Tools/README-roadmap.md) on port 8001. In another
terminal set `ss` to the absolute SpecSpace checkout and `out` to the lens
output directory. Use the original regular file (up to 16 KiB, no links).
Pin it with a separate hex digest. Restart the local Vite dev server to
load a different file.

```sh
file="$out/lenses.json"
hex=$(shasum -a 256 "$file" | awk '{print $1}')
cd "$ss/graphspace" &&
SPECSPACE_LENSES_FILE="$file" SPECSPACE_LENSES_SHA256="$hex" \
  SPECSPACE_API_PORT=8001 npm run dev -- --host 127.0.0.1 --port 5175
```

Open [GraphSpace](http://127.0.0.1:5175/), select `SPECLINK-SPEC-0052`
and inspect `/acceptance/0` with activation `B1`.

| Lens | What to compare |
| --- | --- |
| Intent | The adopted first-frame rule, requested video and inclusive ±500 ms tolerance. |
| Implementation | The declaration revision, `Player.resume(run:present:)` binding and source built for this rollout. |
| Verification | A [separate argument check](Sources/PlayerResume/ArgumentCheck.swift) for each binary, stopping before presentation. Its zero substitution should fail the argument check. |
| Delivery | Configuration, built and installed digests, relative rollout interval and flag. |
| Runtime | The selected operation’s decision, actual play input and playback effect. |
| Outcome | Expected and first observed positions. A missing first slot stays unknown even with a later match. |
| Quality | Live SIB is uncollected. A measured zero and an incompatible snapshot are separate fixture cases. |

## Compare the agent read

Read the same file with `jq`. Select one activation without carrying over
an earlier operation. In the inspector, compare **Sources and policy**
and the selected finding with the same fields here.

```sh
jq -e --arg id B1 '.activations |= map(select(.id == $id)) |
  select((.activations | length) == 1)' "$out/lenses.json"
```

Switch both views to `A2`. Require a fresh operation even with the same
build as `A1`. Attempt and operation aliases are local to `projectionDigest`.
Compare the criterion, revision, operation, first gap, provenance and
admission. Missing fields carry no observation. The expired-token
obligation remains under `unverified`. Findings remain `provider_reported`
with production coverage and admission `not_evaluated`.
