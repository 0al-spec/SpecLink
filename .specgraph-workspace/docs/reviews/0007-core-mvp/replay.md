# Replay the Core MVP inventory

[Inventory](inventory.md) · [Proposal 0007](../../proposals/0007-core-mvp.md)

Run the examples in Bash from the SpecLink checkout. Use a trusted SpecGraph
checkout at `a7531de82c0fd30160fd0c08c6c3cb76497c21b1` with its Python
environment. Set `SG` to that checkout and `TMPDIR` to a private scratch
directory. Keep the generated journals local.

## Review the new graph

```bash
sg=$(cd "${SG:-../SpecGraph}" && pwd)
py="$sg/.venv/bin/python"
"$py" -B Tools/check-core-roadmap.py "$sg"
```

[The review driver](../../../../Tools/check-core-roadmap.py) checks the
proposed subtree using SpecGraph's YAML lint, product candidate check and
native BDD reader. It copies candidate data into an isolated preview for
the product advisor and Supervisor. No file is added to the project's
`specs/nodes`. The check needs neither Swift nor a GitHub connection.

Expected on this revision

- 9 drafts, 6 leaves and 15 native scenarios. No missing graph edge,
  dependency cycle or Supervisor structural signal in this subtree.
- Leaves 0009 and 0014 have no declared prerequisites. This is a property
  of the draft graph. The advisor recommends `none` for these `idea` nodes.
  The product candidate check returns `review_candidate`. Prioritizing Core 1
  is the proposal author's recommendation.
- Earlier drafts 0001, 0003 and 0005 separately triggered `oversized_spec`
  with 6, 6 and 7 acceptance criteria against the effective limit of 5.
  Their original files remain intact. The new structure separates the
  outcomes to review. No threshold was changed.

To inspect a specific draft directly, run

```bash
"$py" -B "$sg/tools/product_workspace_next_moves.py" \
  --workspace-root .specgraph-workspace \
  --candidate-file docs/drafts/SPECLINK-SPEC-0009.yaml
```

These checks establish structure. The remaining sections reproduce behavior.
Use the [implementation baseline](https://github.com/0al-spec/SpecLink/tree/7cb23c31ad0f95db86bb60ac704383939e743712)
for historical comparisons. Keep the implementation and this review distinct.

## Exercise Route and the tests

```bash
set -eu
work=$(mktemp -d "${TMPDIR:?}/core-mvp.XXXXXXXX")
sh Tools/prepare.sh
sh Tools/check-preparation.sh
sh Tools/check.sh --expect-fixture full
sh Tools/check.sh --expect-fixture filtered --filter picksFirstAvailable
sh Tools/check-injection.sh
sh Tools/check-use.sh "$work"
```

Each `check.sh` attempt prints its own report path. Inspect that report's
`findings` and its sibling `tests.xml`. The last command uses a fresh
directory for the mixed control. It creates a verified run and a separate
copy of the substituted input. In this same shell run

```bash
bin=$(swift build --package-path Host --show-bin-path)
out="$work/observed"
selected=("$out"/selected.*)
test "${#selected[@]}" -eq 1
route=Examples/Route
status=0
"$bin/spec-index" --verify-use "$route/Workspace" "$route/Observed/passport.json" \
  "$route/mapping.json" "$selected/request.json" "$route/Observed/plan.json" \
  "$selected"/trace/event-[1234].json "$out/substituted.json" \
  > "$work/mixed.stdout" 2> "$work/mixed.stderr" || status=$?
printf 'exit %s\n' "$status"
cat "$out/substituted.stderr" "$work/mixed.stderr"
```

The first diagnostic names the bad input with the output present. Omitting the
output on the baseline gives exit 2, empty stdout and only the missing output
diagnostic. Compare with `SPECLINK-MVP-MIXED` in [Core 1](../../drafts/SPECLINK-SPEC-0009.yaml).

## Check the scenario dialect

```bash
PYTHONPATH="$sg/tools" "$py" -B - <<'PY'
from pathlib import Path
from native_bdd import load_native_bdd

path = Path("Examples/Route/Workspace/specs/nodes/DEMO-SPEC-0001.yaml")
source = path.read_text(encoding="utf-8")
extension = "      requires: [roads.read]\n"
if source.count(extension) != 1:
    raise SystemExit("Expected the original Route extension")
for text in (source, source.replace(extension, "")):
    result = load_native_bdd(text, profile="bdd_scenarios_v1")
    print(result.presence.value, result.findings)
PY
```

The first call reports `unsupported_field`, the second can read one scenario.
The in-memory edit is a diagnostic control only. It changes the specification
bytes and removes the declared capability. Keep the original pin intact.

## Try an independent SwiftPM client

This section reproduces the original failure on the historical revision.
For the dependency-free product see [Core 5](core-5.md).

Use a local bare clone to exercise Git resolution without relying on the
preparation state of the development checkout. This control requires the
baseline commit in local Git history. Use the same fresh `work` from above.

```bash
pin=7cb23c31ad0f95db86bb60ac704383939e743712
git clone --bare --no-local . "$work/SpecLink.git"
git --git-dir="$work/SpecLink.git" cat-file -e "$pin^{commit}"
client="$work/Client"
mkdir -p "$client/Sources/Client"
cat > "$client/Package.swift" <<SWIFT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(
    name: "Client", platforms: [.macOS(.v13)],
    dependencies: [.package(url: "file://$work/SpecLink.git", revision: "$pin")],
    targets: [.executableTarget(name: "Client", dependencies: [
        .product(name: "SpecLink", package: "SpecLink")
    ])]
)
SWIFT
cat > "$client/Sources/Client/main.swift" <<'SWIFT'
import SpecLink
let result = DecisionFlow.run(
    decide: { 4 }, bind: { $0 }, consume: { $0 + 1 },
    onDecision: { _ in 1 }, onInput: { _, _ in 2 }, onReturn: { _, _ in }
)
precondition(result == 5)
SWIFT
swift build --package-path "$client" --scratch-path "$work/ClientBuild" \
  --cache-path "$work/ClientCache" --disable-experimental-prebuilts
```

The last command intentionally exposes the baseline installation failure.
Confirm the specific local-package diagnostic for `featurepassport`. A missing
Git revision or failed fetch is a different problem. A future passing trial
must run the client and check its actual dependencies as described in
[Core 5](../../drafts/SPECLINK-SPEC-0014.yaml).

## Exercise the Supervisor separately

Follow the [isolated Supervisor instructions](../../../../Experiments/SupervisorPrompt/README.md),
including `--capture-use` and the Swift replay with `SPECLINK_PROMPT_RUN`.
Require a fresh capture directory, the completion manifest and a passing
`replaySupervisorUse()`. A default Swift test run skips the live replay.
No agent should receive the synthetic document.
