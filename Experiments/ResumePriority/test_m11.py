"""Offline controls. No Swift build, execution or retained witness."""
from argparse import Namespace
import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from uuid import uuid4

import intent
import m11


def fixture():
    def frame(slot, time):
        return dict(slot=slot, operation=str(uuid4()), media="clip-a", positionMS=0,
                    marker="1010100000000000", presentedTime=time, droppedBeforePresentation=0)

    prior, first = frame("prior", 1.0), frame("first", 2.0)
    return dict(run=str(uuid4()), operation=first["operation"], apiMS=42000, playerFirstMS=0,
                apiFirstMS=42000, prior=prior, first=first)


def synthetic_notes():
    nodes, history = [], []
    for name, speaker, revision in intent.ORIGINS:
        source = dict(ref="synthetic:" + name, quote="fixture É · " + name, speaker=speaker)
        nodes.append(dict(id=name, sources=[source.copy()]))
        history.append(dict(revision=revision, parent_revision=history[-1]["revision"] if history else None,
                            source=source))
    return dict(artifact_kind="conversation_notes", schema_version=1, canonical=False, omitted_nodes=0,
                nodes=nodes, revision=history[-1]["revision"], history=list(reversed(history)))


class IntentTests(unittest.TestCase):
    def test_fail_closed_on_missing_ambiguous_or_changed_attribution(self):
        def change_both(notes):
            for source in [notes["nodes"][0]["sources"][0], notes["history"][-1]["source"]]:
                source["speaker"] = "agent"

        for change in (
            lambda d: d.update(canonical=True), lambda d: d.update(omitted_nodes=1),
            lambda d: d["nodes"].pop(), lambda d: d["nodes"].append(d["nodes"][0]),
            lambda d: d["nodes"][0]["sources"].append(d["nodes"][1]["sources"][0]),
            lambda d: d["nodes"][0]["sources"][0].update(ref="foreign"),
            lambda d: d["history"][-1]["source"].update(quote="substituted"),
            lambda d: d["history"][0].update(parent_revision=d["revision"]),
            lambda d: d["history"].pop(), change_both,
            lambda d: d["nodes"].append(dict(id="other", sources=d["nodes"][1]["sources"])),
        ):
            data = synthetic_notes()
            change(data)
            with self.assertRaises((ValueError, KeyError)):
                intent.project(data)

    def test_projection_preserves_only_reviewed_addresses_and_exact_citation_hashes(self):
        notes = synthetic_notes()
        result, words = intent.project(notes)
        self.assertEqual(result["node_sha256"], m11.REVISION)
        self.assertEqual(result["criterion"], m11.POSITION)
        self.assertEqual(words, [n["sources"][0]["quote"] for n in notes["nodes"]])
        for entry, (name, speaker, revision), node in zip(result["entries"], intent.ORIGINS, notes["nodes"]):
            self.assertEqual(entry, dict(id=name, speaker=speaker, revision=revision,
                                         source_sha256=m11.digest(intent.encode(node["sources"][0]))))

    def test_new_private_file_and_explicit_local_view_only(self):
        notes = synthetic_notes()
        notes["nodes"].append(dict(id="unrelated", sources=[dict(ref="x", quote="hidden", speaker="agent")]))
        raw = json.dumps(notes).encode()
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "review.json"

            def cli(payload, *flags):
                return subprocess.run([sys.executable, "-B", intent.__file__, "--output", target, *flags],
                                      input=payload, capture_output=True, timeout=15)

            default = cli(raw)
            self.assertEqual(default.returncode, 0)
            original = target.read_bytes()
            self.assertEqual(default.stdout, (m11.digest(original) + "\n").encode())
            self.assertEqual(default.stderr, b"")
            self.assertEqual(stat.S_IMODE(target.stat().st_mode), 0o600)
            self.assertNotIn(b"synthetic", original)
            self.assertNotIn(b"fixture", original)
            self.assertNotEqual(cli(raw).returncode, 0)
            self.assertEqual(target.read_bytes(), original)
            target.unlink()
            duplicate = cli(b'{"revision":"hidden",' + raw[1:])
            self.assertNotEqual(duplicate.returncode, 0)
            self.assertNotIn(b"hidden", duplicate.stderr + duplicate.stdout)
            self.assertFalse(target.exists())
            viewed = cli(raw, "--show-words")
            self.assertEqual(target.read_bytes(), original)
            self.assertEqual(json.loads(viewed.stdout.splitlines()[1]), intent.project(notes)[1])
            self.assertNotIn(b"hidden", viewed.stdout + viewed.stderr)


class ExampleTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.intent = m11.generate(self.root / "review")
        self.example = self.root / "review/ResumePriority.swift"

    def test_preview_does_not_run_or_supply_a_result(self):
        self.assertEqual(self.intent, dict(example_sha256=m11.digest(self.example.read_bytes()),
                                           expected_ms=dict(player_first=0, api_first=42000), state="unexecuted"))
        self.assertEqual(m11.inspect_example(self.example), self.intent)
        self.assertEqual(list(self.example.parent.iterdir()), [self.example])
        self.assertEqual(self.example.read_bytes().count(b"player.resume("), 1)

    def test_require_review_before_any_subprocess_or_claim(self):
        output = self.root / "attempt"
        args = Namespace(example=self.example, reviewed_example_sha256=None, output=output)
        original = self.example.read_bytes()
        altered = original.replace(b"42_000", b"41_000")
        with patch.object(m11, "pinned_inputs") as provenance:
            for source, approval in [(original, None), (original, "0" * 64), (altered, m11.digest(original)),
                                     (altered, m11.digest(altered)), (original + b"\n", m11.digest(original))]:
                self.example.write_bytes(source)
                args.reviewed_example_sha256 = approval
                with self.subTest(approval=approval), self.assertRaises(ValueError):
                    m11.run(args)
                self.assertFalse(output.exists())
            provenance.assert_not_called()

    def test_private_entry_reuses_the_reviewed_types(self):
        m11.verify_passport(m11.REPO)
        entry = "Experiments/PlayerResume/Sources/PlayerResume/Entry.swift"
        raw = (m11.REPO / entry).read_bytes()
        package = m11.stage(self.root / "mirror", {entry: m11.digest(raw)})
        sources = package / "Sources/PlayerResume"
        self.assertEqual((sources / "Entry.swift").read_bytes(), raw.split(b"\n@main\n")[0])
        self.assertEqual((sources / "ResumePriority.swift").read_bytes(), self.example.read_bytes())
        self.assertEqual((m11.REPO / entry).read_bytes(), raw)

    def test_verify_runner_and_measured_inventory_even_when_status_is_clean(self):
        entry = m11.ENTRY_SOURCE
        pins = dict(commit="b" * 40, dirty=False, sources={m11.NODE: m11.REVISION})
        runner = self.root / m11.RUNNER
        runner.parent.mkdir(parents=True)
        node = self.root / m11.NODE
        node.parent.mkdir(parents=True)
        node.write_bytes(b"fixture")
        runner.symlink_to(node)
        with patch.object(m11, "REPO", self.root.resolve()), patch.object(m11, "verify_passport"), \
                patch.object(m11, "provenance", return_value=pins), patch.object(m11, "verify") as check:
            with self.assertRaisesRegex(ValueError, "regular"):
                m11.pinned_inputs()
            check.assert_not_called()
            runner.unlink()
            runner.write_bytes(b"local runner")
            check.side_effect = ValueError("incomplete source inventory")
            with self.assertRaisesRegex(ValueError, "incomplete source inventory"):
                m11.pinned_inputs()
            _, commit, sources, scope = check.call_args.args
            self.assertEqual(commit, pins["commit"])
            self.assertEqual(sources[m11.RUNNER], m11.digest(runner.read_bytes()))
            self.assertTrue(scope(m11.RUNNER) and scope(entry))
            self.assertNotIn(entry, sources)
            self.assertFalse(scope("Experiments/ResumePriority/preview.swift"))

    def test_precommit_both_expectations_and_reserve_one_attempt_even_on_failure(self):
        args = Namespace(example=self.example, reviewed_example_sha256=self.intent["example_sha256"],
                         output=self.root / "attempt", scratch_path=self.root / "scratch", cache_path=self.root / "cache")
        pins = dict(commit="b" * 40, runner_sha256="a" * 64, sources={m11.NODE: m11.REVISION})

        def unavailable(output, *_):
            plan = json.loads((output / "plan.json").read_bytes())
            self.assertEqual(plan["expected_ms"], self.intent["expected_ms"])
            self.assertEqual(plan["reviewed_example_sha256"], self.intent["example_sha256"])
            raise RuntimeError("no display")

        with patch.object(m11, "pinned_inputs", return_value=pins), patch.object(m11, "measure", side_effect=unavailable) as run:
            with self.assertRaisesRegex(RuntimeError, "no display"):
                m11.run(args)
            with self.assertRaises(FileExistsError):
                m11.run(args)
            run.assert_called_once()
            self.assertFalse((args.output / "witness.json").exists())

    def test_offline_driver_links_plan_executable_and_one_child(self):
        output = self.root / "attempt"
        scratch = self.root / "scratch"
        scratch.mkdir()
        alias = self.root / "alias"
        alias.symlink_to(scratch, target_is_directory=True)
        args = Namespace(example=self.example, reviewed_example_sha256=self.intent["example_sha256"],
                         output=output, scratch_path=alias / "nested", cache_path=self.root / "cache")
        raw = fixture()
        children = []

        def fake_capture(command, env):
            if command == ["swift", "--version"]:
                return "fixture"
            if command[0] == "swift":
                products = command[command.index("--scratch-path") + 1] / "debug"
                if "--show-bin-path" in command:
                    return str(products)
                products.mkdir(parents=True)
                (products / "PlayerResume").write_bytes(b"offline fixture")
                return ""
            children.append(command)
            self.assertTrue((output / "build.json").is_file())
            return json.dumps(raw)

        entry = "Experiments/PlayerResume/Sources/PlayerResume/Entry.swift"
        pins = dict(commit="b" * 40, runner_sha256="a" * 64, sources={m11.NODE: m11.REVISION,
                                                       entry: m11.digest((m11.REPO / entry).read_bytes())})
        with patch.object(m11, "pinned_inputs", return_value=pins), patch.object(m11, "capture", fake_capture):
            result = m11.run(args)
        self.assertEqual(len(children), 1)
        build = json.loads((output / "build.json").read_bytes())
        self.assertEqual(build["plan_sha256"], m11.digest((output / "plan.json").read_bytes()))
        self.assertEqual(build["artifact_sha256"], m11.digest(b"offline fixture"))
        self.assertEqual(result["witness_sha256"], m11.digest((output / "witness.json").read_bytes()))
        self.assertEqual(json.loads((output / "witness.json").read_bytes()),
                         m11.witness(raw, pins["commit"], build["artifact_sha256"]))

    def test_reject_product_symlink_escapes_before_launch(self):
        outside = self.root / "outside"
        outside.mkdir()
        (outside / "PlayerResume").write_bytes(b"foreign")

        def fake_capture(command, env):
            self.assertEqual(command[0], "swift")
            build = command[command.index("--scratch-path") + 1]
            products = build if redirect == "build" else build / "debug"
            if "--show-bin-path" in command:
                return str(products)
            if redirect == "program":
                products.mkdir(parents=True)
                (products / "PlayerResume").symlink_to(outside / "PlayerResume")
            else:
                products.parent.mkdir(exist_ok=True)
                products.symlink_to(outside, target_is_directory=True)
            return ""

        with patch.object(m11, "capture", fake_capture), patch.object(m11, "stage", return_value=self.root):
            for redirect in ("build", "directory", "program"):
                with self.subTest(redirect=redirect), self.assertRaisesRegex(ValueError, "unexpected Swift product"):
                    m11.measure(self.root, self.root, self.root / "cache", {})

    def test_presentation_is_independent_of_either_expectation(self):
        record = fixture()
        record["first"].update(positionMS=42000, marker=f"{42:06b}{420:010b}")
        first = m11.witness(record, "b" * 40, "c" * 64)
        self.assertEqual(first["first"]["position_ms"], 42000)
        self.assertEqual(first["first"]["operation"], first["operation"])
        self.assertEqual(first["expected_ms"], self.intent["expected_ms"])
        self.assertEqual(first, m11.witness(record, "b" * 40, "c" * 64))

    def test_require_v4_for_run_and_both_operations(self):
        for invalid in ("12345678-1234-1234-1234-123456789012", "12345678-1234-1234-8234-123456789012",
                        "12345678-1234-4234-1234-123456789012"):
            for slot, field in [(None, "run"), (None, "operation"), ("prior", "operation")]:
                record = fixture()
                (record[slot] if slot else record)[field] = invalid
                record["first"]["operation"] = record["operation"]
                with self.subTest(slot=slot, field=field, invalid=invalid), self.assertRaises(ValueError):
                    m11.witness(record, "b" * 40, "c" * 64)

    def test_reject_foreign_or_missing_frames_and_changed_plan(self):
        for field, values in [
            ("prior", dict(media="clip-b")), ("prior", dict(positionMS=42000, marker=f"{42:06b}{420:010b}")),
            ("first", dict(operation=str(uuid4()))), ("first", dict(slot="later")),
            ("first", dict(positionMS=42000)), ("first", dict(presentedTime=1.0)),
            ("first", dict(presentedTime=float("inf"))), ("first", dict(droppedBeforePresentation=5)),
            (None, dict(apiFirstMS=0)), (None, dict(playerFirstMS=False)), (None, dict(apiMS=0))
        ]:
            record = fixture()
            (record[field] if field else record).update(values)
            with self.subTest(field=field, values=values), self.assertRaises(ValueError):
                m11.witness(record, "b" * 40, "c" * 64)


if __name__ == "__main__":
    unittest.main()
