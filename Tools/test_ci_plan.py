"""Exercise real git histories offline. Only the Actions REST responses are simulated."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import ci_plan as ci


class PlanTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        work = Path(temporary.name)
        previous = Path.cwd()
        self.addCleanup(os.chdir, previous)
        os.chdir(work)
        ci.git("init", "-q", "-b", "main")
        self.base = self.commit("README.md")
        ci.git("update-ref", "refs/remotes/origin/main", self.base)
        mock = patch.object(ci, "api", return_value={"total_count": 0, "workflow_runs": []})
        self.api = mock.start()
        self.addCleanup(mock.stop)

    def commit(self, name):
        path = Path(name)
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("a") as output:
            print("change", file=output)
        ci.git("add", "-A")
        ci.git("-c", "user.name=CI", "-c", "user.email=ci@example.org", "-c", "commit.gpgSign=false",
               "commit", "-qm", "test")
        return ci.git("rev-parse", "HEAD").decode().strip()

    def pr(self, head, before=None, *, stack=None, draft=False, target=None, parent=None):
        target = target or self.base
        tree = ci.git("merge-tree", "--write-tree", parent or target, head).decode().strip()
        merge = ci.git("-c", "user.name=CI", "-c", "user.email=ci@example.org", "commit-tree",
                       tree, "-p", parent or target, "-p", head, "-m", "test").decode().strip()
        event = dict(number=68, action="synchronize" if before else "opened", before=before,
                     pull_request=dict(base=dict(ref="main" if target == self.base else "code", sha=target),
                                       head=dict(sha=head), stack=stack, draft=draft))
        return event, merge

    def test_docs_push_and_pr(self):
        for name in ("DeclaredFlow", "DeliveryLevels", "FlowChecks", "ObservedFlow", "SpecObjectFlow", "TicketGate"):
            with self.subTest(experiment=name):
                docs = self.commit(f"Experiments/{name}/README.md")
                self.assertEqual(ci.plan({"before": self.base}, docs)[0], set())
                self.assertEqual(ci.plan(*self.pr(docs))[0], set())
        self.assertEqual(ci.plan(*self.pr(self.commit("Design/StackCI.md")))[0], set())
        self.api.assert_not_called()

    def test_deleted_code_rename_and_unknown_paths(self):
        code = self.commit("Sources/Model.swift")
        Path("Sources/Model.swift").rename("SpecLink-API.md")
        self.assertEqual(ci.changes(code, self.commit("README.md")), {"Sources/Model.swift"})
        for path in ("THIRD-PARTY-NOTICES.md", ".specgraph-workspace/README.md", "Fixtures/README.md",
                     "Experiments/Unknown/README.md", "Experiments/ArchitectureBinding/README.md",
                     "Design/note.json", "new\nfile.md", ci.WORKFLOW):
            with self.subTest(path=path):
                self.assertIn("catalog", ci.plan({"before": code}, self.commit(path))[0])
        self.assertEqual(ci.required({ci.WORKFLOW}, True), ci.ALL)

    def test_client_paths_and_directory_boundaries(self):
        developer = {"client-developer-install", "client-macro-trial", "client-flow"}
        for paths, clients in (
            (("Examples/Dispatch", "Examples/Dispatch/check.sh"), {"client-dispatch", "client-flow"}),
            (("Experiments/TraceAdapter/TicketGate/Package.swift",), {"client-trace-adapter"}),
            (("Package.swift", "Experiments/TraceAdapter/Package.swift", "Experiments/TraceAdapter/Sources/Probe.swift"),
             {"client-trace-adapter", "client-delivery-levels"}),
            (("Developer/Package.swift", "Developer/Package.resolved"), developer | {
                "client-parcel-proof", "client-generated-player-tests", "client-player-example",
            }),
            (("Sources/SpecIndex/File.swift",), developer | {"client-parcel-proof"}),
            (("Sources/CatalogGenerator/tool",), developer),
            (("Sources/SpecLinkRuntime/Probe.swift",), developer | {"client-trace-adapter", "client-delivery-levels"}),
            (("Plugins/Plugin.swift",), {"client-developer-install", "client-macro-trial"}),
            (("Examples/Lane/test", "Tools/check-developer-install.py", "Experiments/SupervisorPrompt/test",
              "Design/DecisionUse/test.json"), {"client-developer-install"}),
            (("Examples/MacroTrial/test", "Examples/Route/test", "Tools/check-macro-trial.py"), {"client-macro-trial"}),
            (("Examples/RouteObservation/test", "Examples/BoundDispatch/test", "Tools/check-flow.py"), {"client-flow"}),
            (("DeveloperKit/test", "Examples/DispatchExtra/test", "Examples/RouteEffects/test", "Package.swift.old",
              "Experiments/TraceAdapter2/test", "Sources/Other/Spec.swift", "Sources/Other/$(echo bad)"), set()),
        ):
            for path in paths:
                with self.subTest(path=path):
                    self.assertEqual(ci.required({path}, True), {"catalog"} | clients)
                    self.assertEqual(ci.required({path}, False), {"catalog"})
        for path in (ci.WORKFLOW, "Tools/ci_plan.py", "Tools/test_ci_plan.py"):
            self.assertEqual(ci.required({path}, True), ci.ALL)
            self.assertEqual(ci.required({path}, False), {"catalog", "static-binding", "binding-receipts"})

    def test_player_example_inputs_and_unrelated_player_files(self):
        for path in (
            "Examples/PlayerResume/Current.swift", "Examples/PlayerResume/Target.swift",
            "Examples/PlayerResume/Package.swift", "Examples/PlayerResume/Package.resolved",
            "Examples/PlayerResume/Sources/SpecOntology/PlayerCheck.swift",
            "Examples/PlayerResume/Tests/SpecOntologyTests/SpecOntologyTests.swift",
            "Examples/PlayerResume/Tests/PlayerResumeTests/ReviewedResumeTests.swift",
            "Tools/check-player-example.py", "Tools/test-player-example.py",
            "Experiments/OutcomeGeneration/Package.swift", "Experiments/OutcomeGeneration/Sources/Demo/Player.swift",
            "Experiments/OutcomeGeneration/Plugins/OutcomeGeneration/plugin.swift",
            "Experiments/OutcomeGeneration/Sources/OutcomeGenerator/Binding.swift", "Experiments/TicketGate/passport.json",
            "Sources/SpecScenarios/Driver.swift", "Sources/SpecLinkMacros/SpecLinkMacros.swift",
            "Examples/PlayerResume/SpecScenarios.json", "Examples/PlayerResume/scenarios.json",
            "Experiments/GeneratedPlayerTests/review.json", "Experiments/OutcomeGeneration/Sources/Demo/Video.swift",
            "Experiments/OutcomeGeneration/contracts.json", "Experiments/OutcomeGeneration/bindings.json",
            "Sources/SwiftProofBindings/Addresses.swift", "Sources/ScenarioProjection/Projection.swift",
            "Plugins/GenerateSpecScenarios/Plugin.swift", ".specgraph-workspace/specgraph.project.yaml",
        ):
            with self.subTest(path=path):
                self.assertIn("client-player-example", ci.required({path}, True))
                self.assertNotIn("client-player-example", ci.required({path}, False))
        for path in ("Examples/PlayerResumeOld/Current.swift", "Examples/PlayerResume/README.md",
                     "Examples/PlayerResume/Target.swift.old", "Experiments/GeneratedPlayerTests/check.py",
                     "Experiments/GeneratedPlayerTests/review.json.bak", "Experiments/OutcomeGeneration/Sources/Driver",
                     "Experiments/PlayerResume/collect.py", "Plugins/GenerateSpecCatalog/Plugin.swift"):
            with self.subTest(path=path):
                self.assertNotIn("client-player-example", ci.required({path}, True))

    def test_player_example_runs_on_ready_tip_with_guide_only_top(self):
        docs = self.commit("Examples/PlayerResume/README.md")
        self.assertEqual(ci.plan(*self.pr(docs))[0], set())
        self.assertEqual(ci.plan(*self.pr(self.commit("Sources/Other/File.swift")))[0], {"catalog"})
        lower = self.commit("Examples/PlayerResume/Current.swift")
        head = self.commit("README.md")
        stack = dict(number=4, position=1, size=2, base=dict(ref="main", sha=self.base))
        self.assertEqual(ci.plan(*self.pr(lower, stack=stack))[0], set())
        self.assertEqual(ci.plan(*self.pr(head, draft=True))[0], set())
        tip = self.pr(head, lower, target=lower, stack=dict(stack, position=2))
        self.assertEqual(ci.plan(*tip)[0], {"catalog", "client-player-example"})
        self.assertEqual(ci.plan({"before": self.base}, head)[0], {"catalog"})
        self.api.assert_not_called()

    def test_ontology_only_changes_are_scoped_to_the_player_example(self):
        for path in ("Examples/PlayerResume/Ontology/package.yaml",
                     "Examples/PlayerResume/Plugins/GeneratePlaybackOntology/Plugin.swift"):
            self.assertEqual(ci.required({path}, True), {"catalog", "client-player-example"})
        for path in ("Examples/PlayerResume/OntologyDraft/package.yaml", "Examples/PlayerResume/PluginsOld/Plugin.swift"):
            self.assertNotIn("client-player-example", ci.required({path}, True))

    def test_proof_clients_follow_shared_tools_and_consumer_inputs(self):
        parcel = {"client-parcel-proof"}
        player = {"client-generated-player-tests"}
        for paths, clients in (
            (("Examples/ParcelProof/Package.resolved", "Tools/check-parcel-proof.py", "Tools/parcel_setup.py",
              "Examples/Dispatch/passport.json", "Examples/Dispatch/plan.json", "Examples/Dispatch/mapping.json",
              "Sources/ParcelProofGenerator/Proof.swift", "Tools/prepare.sh",
              "Sources/SpecTesting/SpecTesting.swift", "Sources/SpecCatalog/SpecCatalog.swift",
              ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0050.yaml"), parcel),
            (("Experiments/GeneratedPlayerTests/review.json", "Experiments/GeneratedPlayerTests/Package.resolved",
              ".specgraph-workspace/specgraph.project.yaml", "Examples/PlayerResume/SpecScenarios.json",
              "Examples/PlayerResume/scenarios.json", "Experiments/OutcomeGeneration/Sources/Demo/Video.swift",
              "Experiments/OutcomeGeneration/bindings.json", "Experiments/OutcomeGeneration/contracts.json"), player),
            (("Developer/Plugins", "Developer/Sources", "Plugins/GenerateSpecCatalog/Plugin.swift",
              "Plugins/GenerateSpecScenarios/Plugin.swift", "Sources/SwiftProofBindings/Addresses.swift",
              "Sources/ScenarioProjection/Node.swift",
              "Sources/CatalogModel/File.swift", "Sources/OutcomeCommand/OutcomeCommand.swift"), parcel | player),
            (("Examples/Dispatch/Proof.json", "Examples/Dispatch/plan.json.old", "Tools/parcel_setup.py.old",
              "Examples/ParcelProofExtra/test", "Experiments/GeneratedPlayerTests2/test",
              "Experiments/OutcomeGeneration/Proof/contracts.json", "Sources/SwiftProofBindingsOld/test",
              "Plugins/OtherPlugin/Plugin.swift", ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0059.yaml"), set()),
        ):
            for path in paths:
                with self.subTest(path=path):
                    self.assertEqual(ci.required({path}, True) & (parcel | player), clients)
                    self.assertEqual(ci.required({path}, False), {"catalog"})

    def test_parcel_artifact_test_selects_only_the_parcel_client(self):
        path = "Tools/test-parcel-proof.py"
        head = self.commit(path)
        jobs, _ = ci.plan(*self.pr(head))
        self.assertEqual(jobs, {"catalog", "client-parcel-proof"})
        self.assertEqual(json.loads(ci.outputs(jobs)["clients"]), ["client-parcel-proof"])
        self.assertEqual(ci.plan(*self.pr(head, draft=True))[0], set())
        self.assertEqual(ci.plan({"before": self.base}, head)[0], {"catalog"})
        self.assertEqual(ci.required({path + ".old"}, True), {"catalog"})

    def test_reviewed_restart_source_triggers_only_the_generated_player_client(self):
        review = self.commit(".specgraph-workspace/docs/reviews/player-resume-pilot.md")
        self.assertEqual(ci.plan(*self.pr(review))[0], {"catalog", "client-generated-player-tests"})
        self.assertEqual(ci.plan(*self.pr(review, draft=True))[0], set())
        self.assertEqual(ci.plan({"before": self.base}, review)[0], {"catalog"})
        other = self.commit(".specgraph-workspace/docs/reviews/player-resume-pilot-old.md")
        self.assertEqual(ci.required(ci.changes(review, other), True), {"catalog"})

    def test_player_inputs_scope_offline_controls_and_generated_tests(self):
        receipts = {"catalog", "binding-receipts"}
        resume = receipts | {"resume-priority"}
        player = resume | {"client-generated-player-tests", "client-player-example"}
        self.assertEqual(ci.required({"Experiments/PlayerResume/pilot.py"}, True), player)
        self.assertEqual(ci.required({"Experiments/PlayerResume/pilot.py"}, False), receipts)
        fixture = "Experiments/PlayerResume/Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml"
        for path in ("Experiments/PlayerResume/passport.json", fixture):
            self.assertEqual(ci.required({path}, True), player | {"client-delivery-levels"})
            self.assertEqual(ci.required({path}, False), receipts)
        for pr in (True, False):
            self.assertEqual(ci.required({".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml"}, pr), {"catalog"})
        self.assertEqual(ci.required({"Experiments/PlayerResume/collect.py"}, True), resume)
        for module in ("history.py", "sources.py", "export.py"):
            path = f"Experiments/OutcomeHistory/{module}"
            self.assertEqual(ci.required({path}, True), receipts | {"resume-priority"})
            self.assertEqual(ci.required({path}, False), receipts)
        for path in ("Experiments/OutcomeHistory/test_history.py", "Experiments/PlayerResume/controls.py"):
            for pr in (True, False):
                self.assertEqual(ci.required({path}, pr), receipts)

    def test_delivery_levels_scope_and_player_links(self):
        client = {"catalog", "client-delivery-levels"}
        for name in ("Package.swift", "Package.resolved", "Sources/DeliveryLevels/Observation.swift",
                     "Sources/DeliveryReport/Driver.swift", "Sources/PlayerResume/Player.swift",
                     "Tests/DeliveryLevelsTests/DeliveryLevelsTests.swift", "pilot.py", "collect.py", "test_pilot.py", "policy.json",
                     "argument_check.py", "test_argument_check.py", "lenses.py", "test_lenses.py"):
            path = f"Experiments/DeliveryLevels/{name}"
            with self.subTest(path=path):
                self.assertEqual(ci.required({path}, True), client)
                self.assertEqual(ci.required({path}, False), {"catalog"})
        for spec in ("0060", "0061"):
            self.assertEqual(ci.required({f".specgraph-workspace/specs/nodes/SPECLINK-SPEC-{spec}.yaml"}, True), client)
        for source in ("Sources/PlayerResume/Entry.swift", "Sources/PlayerResume/Player.swift", "Sources/PlayerResume/Presentation.swift",
                       "Sources/PlayerResume/Recording.swift", "Tests/PlayerResumeTests/PlayerResumeTests.swift", "passport.py"):
            path = f"Experiments/PlayerResume/{source}"
            self.assertEqual(ci.required({path}, True), client | {"binding-receipts", "resume-priority"})
        for path in ("Experiments/DeliveryLevelsOld/pilot.py", "Experiments/PlayerResume/Package.swift",
                     "Experiments/PlayerResume/Sources/ResumeOutcome/Presentation.swift",
                     "Experiments/TraceAdapter/Tests/SpecLinkTraceTests/Trace.swift",
                     ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0060.yaml.old",
                     ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0061.yaml.old"):
            self.assertNotIn("client-delivery-levels", ci.required({path}, True))
        head = self.commit("Experiments/DeliveryLevels/Package.resolved")
        self.assertEqual(ci.plan(*self.pr(head, draft=True))[0], set())
        self.assertEqual(ci.plan(*self.pr(head))[0], client)

    def test_proof_stack_defers_swift_but_runs_offline_controls(self):
        lower = self.commit("Experiments/ResumePriority/test_m11.py")
        self.commit("Examples/ParcelProof/Sources/ParcelKit/Label.swift")
        head = self.commit("Experiments/GeneratedPlayerTests/Package.swift")
        stack = dict(number=3, position=1, size=2, base=dict(ref="main", sha=self.base))
        self.assertEqual(ci.plan(*self.pr(lower, stack=stack))[0], {"resume-priority"})
        self.assertEqual(ci.plan(*self.pr(head, draft=True))[0], {"resume-priority"})
        tip = self.pr(head, lower, target=lower, stack=dict(stack, position=2))
        self.assertEqual(ci.plan(*tip)[0], {
            "catalog", "resume-priority", "client-parcel-proof", "client-generated-player-tests",
        })
        self.assertEqual(ci.plan({"before": self.base}, head)[0], {"catalog"})
        self.api.assert_not_called()

    def test_matrix_only_contains_selected_clients(self):
        self.assertEqual(ci.outputs(set())["clients"], "[]")
        self.assertEqual(ci.outputs({"catalog"})["clients"], "[]")
        plan = ci.outputs(ci.required({"Examples/Dispatch/file"}, True))
        self.assertEqual(json.loads(plan["clients"]), ["client-dispatch", "client-flow"])
        self.assertEqual(plan["catalog"], "true")
        self.assertEqual(plan["static-binding"], "false")
        self.assertEqual(plan["binding-receipts"], "false")
        self.assertEqual(plan["resume-priority"], "false")
        self.assertEqual(ci.outputs(ci.ALL)["resume-priority"], "true")
        clients = json.loads(ci.outputs(ci.ALL)["clients"])
        self.assertEqual(len(clients), 9)
        self.assertIn("client-delivery-levels", clients)

    def test_rename_between_clients_selects_both(self):
        old = Path("Examples/Dispatch/a\nfile")
        self.base = self.commit(old)
        new = Path("Examples/MacroTrial/file")
        new.parent.mkdir(parents=True)
        old.rename(new)
        head = self.commit("README.md")
        self.assertEqual(ci.plan(*self.pr(head))[0], {"catalog", "client-dispatch", "client-flow", "client-macro-trial"})

    def test_client_readmes_only_trigger_trials_in_a_mixed_diff(self):
        docs = self.commit("Examples/Dispatch/README.md")
        self.assertEqual(ci.plan(*self.pr(docs))[0], set())
        code = self.commit("Sources/Other.swift")
        self.assertEqual(ci.plan(*self.pr(code))[0], {"catalog", "client-dispatch", "client-flow"})
        self.assertEqual(ci.plan({"before": self.base}, code)[0], {"catalog"})

    def test_docs_only_reuse_needs_the_original_successful_code_run(self):
        code = self.commit(ci.WORKFLOW)
        docs = self.commit("README.md")
        more = self.commit("Design/StackCI.md")
        jobs = ci.ALL
        run = dict(id=77, run_number=10, run_attempt=2, head_sha=code, event="pull_request", path=ci.WORKFLOW,
                   display_title=f"Swift PR 68 base {self.base}", status="completed", conclusion="success")
        results = [dict(name=name, status="completed", conclusion="success") for name in sorted(jobs)]

        def proof(record, tested=results):
            self.api.side_effect = [dict(total_count=1, workflow_runs=[record]), dict(jobs=tested)]

        for head, before in ((docs, code), (more, docs)):
            proof(run)
            self.assertEqual(ci.plan(*self.pr(head, before))[0], set())
            self.assertIn(f"head_sha={code}", self.api.call_args_list[-2].args[0])
            self.assertIn("runs/77/attempts/2/jobs", self.api.call_args.args[0])
        for change in (dict(head_sha=docs), dict(status="in_progress"), dict(path="other"),
                       dict(display_title=f"Swift PR 69 base {self.base}"),
                       dict(display_title=f"Swift PR 68 base {docs}"),
                       dict(conclusion="failure"), dict(conclusion="cancelled")):
            with self.subTest(change=change):
                proof(dict(run, **change))
                self.assertEqual(ci.plan(*self.pr(more, docs))[0], jobs)
        for job in results:
            others = [row for row in results if row != job]
            for change in (None, dict(name=job["name"] + "-other"), dict(status="in_progress"),
                           dict(conclusion="skipped"), dict(conclusion="cancelled"), dict(conclusion="failure")):
                with self.subTest(job=job["name"], change=change):
                    proof(run, others if change is None else others + [dict(job, **change)])
                    self.assertEqual(ci.plan(*self.pr(more, docs))[0], jobs)

    def test_docs_in_another_client_reuse_only_the_original_trials(self):
        code = self.commit("Package.swift")
        docs = self.commit("Examples/Dispatch/README.md")
        run = dict(id=77, run_number=10, run_attempt=1, head_sha=code, event="pull_request", path=ci.WORKFLOW,
                   display_title=f"Swift PR 68 base {self.base}", status="completed", conclusion="success")
        catalog = dict(name="catalog", status="completed", conclusion="success")
        trace = dict(catalog, name="client-trace-adapter")
        delivery = dict(catalog, name="client-delivery-levels")
        for results in ([catalog, trace, delivery], [catalog, trace], [catalog, delivery], [catalog]):
            self.api.side_effect = [dict(total_count=1, workflow_runs=[run]), dict(jobs=results)]
            expected = set() if trace in results and delivery in results else {
                "catalog", "client-trace-adapter", "client-delivery-levels", "client-dispatch", "client-flow",
            }
            self.assertEqual(ci.plan(*self.pr(docs, code))[0], expected)

    def test_reuse_ignores_base_only_guides_but_requires_the_original_pr_clients(self):
        fork = self.base
        self.base = self.commit("Examples/Dispatch/README.md")
        ci.git("switch", "-q", "-c", "trial", fork)
        self.commit("Examples/MacroTrial/README.md")
        code = self.commit("Package.swift")
        docs = self.commit("README.md")
        jobs = {"catalog", "client-trace-adapter", "client-delivery-levels", "client-macro-trial"}
        self.assertEqual(ci.plan(*self.pr(code))[0], jobs)
        run = dict(id=77, run_number=10, run_attempt=1, head_sha=code, event="pull_request", path=ci.WORKFLOW,
                   display_title=f"Swift PR 68 base {self.base}", status="completed", conclusion="success")
        for missing in (None, "client-macro-trial", "client-trace-adapter", "client-delivery-levels"):
            with self.subTest(missing=missing):
                results = [dict(name=name, status="completed", conclusion="success") for name in jobs if name != missing]
                self.api.side_effect = [dict(total_count=1, workflow_runs=[run]), dict(jobs=results)]
                self.assertEqual(ci.plan(*self.pr(docs, code))[0], jobs if missing else set())

    def test_ordinary_code_pr_cannot_defer(self):
        code = self.commit("Experiments/SymbolBindings/export.py")
        docs = self.commit("README.md")
        event, checkout = self.pr(docs, code)
        for action in ("opened", "ready_for_review", "reopened"):
            event["action"] = action
            self.assertEqual(ci.plan(event, checkout), ({"catalog", "binding-receipts"}, self.base))
        self.api.assert_not_called()

    def test_missing_evidence_and_code_edits_run_again(self):
        code = self.commit("Package.swift")
        docs = self.commit("README.md")
        self.assertEqual(ci.plan(*self.pr(docs, code))[0], {"catalog", "client-trace-adapter", "client-delivery-levels"})
        self.api.reset_mock()
        updated = self.commit("Package.swift")
        self.assertEqual(ci.plan(*self.pr(updated, docs))[0], {"catalog", "client-trace-adapter", "client-delivery-levels"})
        self.api.assert_not_called()
        self.api.side_effect = subprocess.TimeoutExpired("gh", 12)
        self.assertEqual(ci.select(*self.pr(docs, code))[0], ci.ALL)
        self.assertEqual(ci.select({"before": "0" * 40}, docs)[0], {"catalog", "static-binding", "binding-receipts"})

    def test_draft_before_native_stack_linking(self):
        lower = self.commit("Package.swift")
        head = self.commit("Experiments/SymbolBindings/export.py")
        event, checkout = self.pr(head, target=lower, draft=True)
        self.assertEqual(ci.plan(event, checkout)[0], {"binding-receipts"})
        event["action"] = "ready_for_review"
        event["pull_request"]["draft"] = False
        self.assertEqual(ci.select(event, checkout), (ci.ALL, ""))
        self.api.assert_not_called()

    def test_ready_tip_covers_lower_code_even_with_a_docs_only_top(self):
        lower = self.commit("Examples/RouteObservation/main.swift")
        head = self.commit("Design/StackCI.md")
        stack = dict(number=2, position=1, size=2, base=dict(ref="main", sha=self.base))
        self.assertEqual(ci.plan(*self.pr(lower, stack=stack))[0], set())
        tip = self.pr(head, lower, target=lower, stack=dict(stack, position=2))
        self.assertEqual(ci.plan(*tip), ({"catalog", "client-flow"}, self.base))
        self.api.assert_not_called()

    def test_stack_workflow_change_and_incomplete_metadata(self):
        lower = self.commit(ci.WORKFLOW)
        head = self.commit("Experiments/ObservedFlow/README.md")
        stack = dict(number=2, position=1, size=2, base=dict(ref="main", sha=self.base))
        self.assertEqual(ci.plan(*self.pr(lower, draft=True))[0], {"binding-receipts", "resume-priority"})
        self.assertEqual(ci.plan(*self.pr(lower, stack=stack))[0], {"binding-receipts", "resume-priority"})
        for parent in (lower, self.base):
            event, checkout = self.pr(head, lower, target=lower, parent=parent, stack=dict(stack, position=2))
            self.assertEqual(ci.plan(event, checkout), (ci.ALL, self.base))
            event["action"] = "ready_for_review"
            self.assertEqual(ci.plan(event, checkout), (ci.ALL, self.base))
        self.api.assert_not_called()
        self.assertEqual(ci.select(*self.pr(head, target=lower)), (ci.ALL, ""))
        for invalid in (dict(stack, position=0), dict(stack, size=0), dict(stack, base={}),
                        dict(stack, base=dict(ref="main", sha=lower)), {}):
            self.assertEqual(ci.select(*self.pr(head, target=lower, stack=invalid)), (ci.ALL, ""))


if __name__ == "__main__":
    unittest.main(buffer=True)
