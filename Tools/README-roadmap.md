# M11–M16 draft preview in SpecSpace

From the SpecLink root, set `sg` and `ss` to absolute paths to trusted SpecGraph
and SpecSpace checkouts. Use the Python environment from SpecGraph and the
prepared GraphSpace client from the [local preview](../.specgraph-workspace/docs/roadmap.md#local-preview).
Choose a fresh directory outside the SpecLink checkout for each snapshot.

```sh
py="$sg/.venv/bin/python"
out="$(mktemp -d)"
"$py" -B Tools/preview-roadmap.py --m11-m16 "$sg" "$out/roadmap" &&
mkdir "$out/dialogs" &&
"$py" -B "$ss/viewer/server.py" --host 127.0.0.1 --port 8001 \
  --dialog-dir "$out/dialogs" --specspace-state-dir "$out/state" \
  --spec-dir "$out/roadmap/specs/nodes" --runs-dir "$out/roadmap/runs"
```

In a second terminal, set the same `ss` and start the client.

```sh
cd "$ss/graphspace" && SPECSPACE_API_PORT=8001 npm run dev -- --host 127.0.0.1 --port 5175
```

Open [SpecSpace](http://127.0.0.1:5175/), expand the graph and choose **All** for
edges. Find `M13 · Draft` (0059). Its parent is 0013 and it depends on M12
(0058). Compare the criteria and scenarios in the inspector with
[the six source drafts](../.specgraph-workspace/docs/drafts/0017/).

The preview copies 52 canonical nodes byte for byte. Only the titles of the six
projected drafts gain a **Draft** label. Their authored relationships, criteria
and BDD scenarios come from the YAML. In `$out/roadmap/roadmap.json`, check
`canonical: false`, `admission: not_evaluated` and the source path, `sha256` and
`preview_sha256` for each node. Drafts retain `status: idea` and
`draft_status: pre_canonical`. The default mode shows the canonical graph alone.
`--draft` selects the historical Core preview.

Run `"$py" -B Tools/test-roadmap.py "$sg"` for all three modes.
