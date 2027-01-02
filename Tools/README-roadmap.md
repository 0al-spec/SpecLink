# Inspect the canonical M11–M16 roadmap in SpecSpace

From the SpecLink root, set `sg` and `ss` to absolute paths to trusted SpecGraph
and SpecSpace checkouts. Use the Python environment from SpecGraph and the
prepared GraphSpace client from the [local preview](../.specgraph-workspace/docs/roadmap.md#local-preview).
Choose a fresh directory outside the SpecLink checkout for each snapshot.
The default command includes all canonical nodes. Add `--m11-m16` before
`"$sg"` to check the six adopted milestones against their
[0017 drafts](../.specgraph-workspace/docs/drafts/0017/) before publishing the same graph.

```sh
py="$sg/.venv/bin/python"
out="$(mktemp -d)"
"$py" -B Tools/preview-roadmap.py "$sg" "$out/roadmap" &&
mkdir "$out/dialogs" &&
"$py" -B "$ss/viewer/server.py" --host 127.0.0.1 --port 8001 \
  --dialog-dir "$out/dialogs" --specspace-state-dir "$out/state" \
  --spec-dir "$out/roadmap/specs/nodes" --runs-dir "$out/roadmap/runs"
```

In a second terminal, set the same `ss` and start the client. For the
[local M15 inspector](../Experiments/DeliveryLevels/Lenses.md#inspect-in-specspace),
use its Vite command instead. The roadmap snapshot alone contains no
playback observations.

```sh
cd "$ss/graphspace" && SPECSPACE_API_PORT=8001 npm run dev -- --host 127.0.0.1 --port 5175
```

Open [SpecSpace](http://127.0.0.1:5175/), expand the graph and choose **All** for
edges. Find [M13 · Generated Swift Testing cases](../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0059.yaml)
(0059). Its parent is 0013 and it depends on M12 (0058). Compare the criteria
and scenarios in the inspector with the canonical YAML.

Both canonical modes copy the YAML byte for byte. In `$out/roadmap/roadmap.json`,
check `canonical: true`, `admission: not_evaluated` and matching `sha256` and
`preview_sha256` for each node under `sources`.

`--m11-m16` requires all six adopted IDs (0057–0062) and records the archive
paths and digests separately under `adoption_0017_sources`. It compares titles,
inputs, links, ordered criteria and the full specification, including objective,
scope, scenario order and every BDD step. Lifecycle changes can advance independently.
For the original decision and its limits see the [adoption record](../.specgraph-workspace/docs/reviews/m11-m16-adoption.md).
`--draft` selects the historical Core preview.

Run `"$py" -B Tools/test-roadmap.py "$sg"` for all three modes.
