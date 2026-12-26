"""Check the original bytes under SpecGraph's own profile, without rewriting the node."""

import sys
from pathlib import Path

root, node_path, node_id, scenario_id, *flags = sys.argv[1:]
if flags not in ([], ["--specified-trial"]):
    raise SystemExit("Unexpected native BDD reader options")
status = "specified" if flags else "reviewed"
tools = Path(root).resolve(strict=True) / "tools"
if not (tools / "native_bdd" / "__init__.py").is_file():
    raise SystemExit("Expected a SpecGraph checkout with native_bdd")
sys.path.insert(0, str(tools))

from native_bdd import load_native_bdd
from spec_yaml import load_yaml_text

source = Path(node_path).read_bytes().decode("utf-8")
result = load_native_bdd(source, profile="bdd_scenarios_v1")
if result.findings:
    raise SystemExit(", ".join(f"{item.code} at {item.path}" for item in result.findings))
if sum(s.id == scenario_id for s in result.scenarios) != 1:
    raise SystemExit("Expected one selected native BDD scenario")
node = load_yaml_text(source)
if (node.get("id"), node.get("kind"), node.get("status")) != (node_id, "spec", status):
    raise SystemExit("Native node identity or status mismatch")
print("sha256:" + result.source_sha256)
