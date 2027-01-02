# M15 · Why can a passing test coexist with a wrong first frame?

This local [0061 pilot](../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0061.yaml)
follows one promise from the [frozen 0052 fixture](../PlayerResume/Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml)
across seven read-only lenses. In the planned B1 regression,
the test expects 42 seconds at `play`. A first frame at zero would still
violate the criterion even if the next frame showed 42.

See the [local review](../../.specgraph-workspace/docs/reviews/m15-product-lenses.md) for the measured run and its limits.

## Collect and replay

From the SpecLink root use the [M14 prerequisites](README.md#reproduce-from-the-repository-root).
Set `out` to a new absolute directory outside both checkouts and separate
from `work`, `scratch` and `cache`. Keep the files private for at most one day.

```sh
umask 077
mkdir "$out" &&
python3 -B Experiments/DeliveryLevels/lenses.py collect \
  --source "$(git rev-parse HEAD)" --work "$work" \
  --scratch-path "$scratch" --cache-path "$cache" > "$out/lenses.json" &&
shasum -a 256 "$out/lenses.json"
```

On success, save the printed SHA-256 hex and the final JSON line from
stderr separately from the files. Use that original hex as `hex` in both
readers. If the bytes change, stop and investigate. Set `digest`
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

Use [SpecSpace #470](https://github.com/0al-spec/SpecSpace/pull/470)
at `e29e09cb556fc02d982134cc4f6b0e8468906042`. Start the
[historical roadmap backend](../../Tools/README-roadmap.md#historical-m15-graph)
on port 8001. It needs the 0052 bytes from SpecLink `a1b533d`. The current
SDK node has the same ID but a different digest. With that graph the
inspector should report `unavailable`. Keep the original pins.

In another terminal set `ss` to the absolute SpecSpace checkout and `out` to the lens
output directory. Use the original regular file (up to 16 KiB, no links).
Restart the local Vite dev server to load a different file.

```sh
file="$out/lenses.json"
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
python3 -B -c 'import hashlib, pathlib, sys
data = pathlib.Path(sys.argv[1]).read_bytes()
if hashlib.sha256(data).hexdigest() != sys.argv[2]:
    sys.exit("Lens digest mismatch")
sys.stdout.buffer.write(data)' "$out/lenses.json" "$hex" |
jq -ne --arg id B1 '
  input as $doc |
  [$doc.activations | to_entries[] | select(.value.id == $id)] |
  select(length == 1) | .[0] as $row |
  ($doc | del(.activations)) +
  {address: ("/activations/" + ($row.key | tostring)), activation: $row.value}'
```

The address uses the original array index (`/activations/3` for `B1`).
Switch both views to `A2`. Require a fresh operation even with the same
build as `A1`. Attempt and operation aliases are local to `projectionDigest`.
Compare the criterion, revision, operation, first gap, provenance and
admission. Missing fields carry no observation. The expired-token
obligation remains under `unverified`. Findings remain `provider_reported`
with production coverage and admission `not_evaluated`.
