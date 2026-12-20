"""Write local FeaturePassport observations at the three real dry-run boundaries."""

import hashlib
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from uuid import uuid4


def sha(data):
    return hashlib.sha256(data).hexdigest()


def save(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")


class Capture:
    def __init__(self, output, commit, binary_sha):
        self.root = output
        self.root.mkdir(mode=0o700)
        here = Path(__file__).resolve().parent
        design = here.parents[1] / "Design/DecisionUse"
        passport = (design / "supervisor-passport.json").read_bytes()
        plan = (design / "supervisor-plan.json").read_bytes()
        self.plan_digest = "sha256:" + sha(plan)
        self.plan = json.loads(plan)
        metadata = json.loads(passport)["metadata"]
        self.passport = {key: metadata[key] for key in ("feature_id", "passport_id", "version")}
        self.passport["digest"] = "sha256:" + sha(passport)
        if sha(plan) != "9122fba6d0aec285e9324aed25a90e711c8acecfc9fde49070f87d28bd5ad6f2":
            raise ValueError("Unexpected Supervisor plan revision")
        if self.passport["digest"] != self.plan["passport_digest"]:
            raise ValueError("Supervisor passport does not match the plan")
        # Identify both the Swift selector and the Python host.
        manifest = self.root / "environment.json"
        save(
            manifest,
            {
                "specgraph_commit": commit,
                "binary_sha256": binary_sha,
                "python_sha256": sha(Path(sys.executable).read_bytes()),
                "observer": {
                    name: sha((here / name).read_bytes())
                    for name in ("pilot.py", "observer.py", "capture_use.py")
                },
            },
        )
        self.delivery = {
            "git_sha": commit,
            "environment": "local",
            "platform": "supervisor-dry-run",
            "artifact_digest": "sha256:" + sha(manifest.read_bytes()),
        }

    def start(self, name, decision, expected_id):
        return Operation(self, name, decision, expected_id)

    def finish(self):
        # Publish the manifest only after all comparisons and freshness checks.
        hashes = {
            path.relative_to(self.root).as_posix(): "sha256:" + sha(path.read_bytes())
            for path in self.root.glob("**/*")
            if path.is_file()
        }
        save(self.root / "pending.json", hashes)
        (self.root / "pending.json").rename(self.root / "complete.json")


class Operation:
    def __init__(self, capture, name, decision, expected_id):
        self.capture = capture
        self.root = capture.root / name
        self.root.mkdir()
        self.id = str(uuid4())
        self.previous = None
        self.state = decision["state_sha256"]
        save(
            self.root / "request.json",
            {
                "operation_id": self.id,
                "use_plan_digest": capture.plan_digest,
                "artifact_digest": capture.delivery["artifact_digest"],
                "expected_id": expected_id,
                "state_sha256": self.state,
                "snapshot_sha256": decision["snapshot_sha256"],
                "policy_sha256": decision["policy_sha256"],
                "binary_sha256": decision["binary_sha256"],
            },
        )

    def _record(self, role, sequence, attributes):
        site = self.capture.plan[role]
        event_id = str(uuid4())
        save(
            self.root / f"event-{sequence}.json",
            {
                "artifact_kind": "feature_observation",
                "schema_version": 1,
                "event_name": "fp.feature.code_path.executed",
                "feature_passport": {**self.capture.passport, "probe_id": site["probe_id"]},
                "implementation_element_id": site["element_id"],
                "delivery": self.capture.delivery,
                "runtime": {"operation_id": self.id, "invocation_id": str(uuid4())},
                "observation": {
                    "occurred_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                    "result": "success",
                    "attributes": {
                        "trace_sequence": str(sequence),
                        "state_sha256": self.state,
                        **attributes,
                    },
                },
                "integrity": {"event_id": event_id, "idempotency_key": event_id},
            },
        )
        self.previous = event_id

    def selection(self, response):
        # The verified Swift response actually passed into full_dry_run.
        self._record(
            "decision",
            1,
            {
                "selected_id": response["observation"]["selected_id"],
                **{
                    key: response[key]
                    for key in ("state_sha256", "snapshot_sha256", "binary_sha256", "policy_sha256")
                },
            },
        )

    def render(self, node):
        self._record("consumer", 2, {"decision_event_id": self.previous, "bound_id": node.id})

    def finish(self, result, state):
        code, text, error = result
        if code == 0 and not error:
            disposition = "emitted"
        elif code == 2 and error == "Dry-run selection failed: stale_preview\n":
            disposition = "stale_preview"
        else:
            raise ValueError("Unexpected Supervisor exit")
        output = text.encode("utf-8")
        # Synthetic documents only. The event carries no prompt text.
        (self.root / "stdout").write_bytes(output)
        save(
            self.root / "terminal.json",
            {
                "exit_code": code,
                "stderr": error,
                "final_state_sha256": state,
            },
        )
        self._record(
            "output",
            3,
            {
                "render_event_id": self.previous,
                "final_state_sha256": state,
                "disposition": disposition,
                "exit_code": str(code),
                "stdout_bytes": str(len(output)),
                "stdout_sha256": sha(output),
            },
        )
