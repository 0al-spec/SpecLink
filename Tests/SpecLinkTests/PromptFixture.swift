import CatalogModel
import Foundation
import SpecEvidence
import Testing

extension SupervisorTask {
    static let receipt = Self(id: "SG-SPEC-9001", title: "Prepare a receipt", goal: "List the returned items.")
    static let edited = Self(id: "SG-SPEC-9001", title: "Prepare a receipt", goal: "List the refunded items.")
    static let shipment = Self(id: "SG-SPEC-9002", title: "Prepare a shipment", goal: "Print the destination label.")
}

/// File assembly only. Both the optional capture and synthetic controls use
/// the public library as an application would.
struct PromptFixture {
    var passport, plan, environment, request: Data
    var events: [Data]
    var terminal, stdout: Data?

    init(read: (String) throws -> Data) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Design/DecisionUse")
        passport = try Data(contentsOf: root.appendingPathComponent("supervisor-passport.json"))
        plan = try Data(contentsOf: root.appendingPathComponent("supervisor-plan.json"))
        environment = try read("environment.json")
        request = try read("request.json")
        terminal = try read("terminal.json")
        stdout = try read("stdout")
        events = try (1...3).map { try read("event-\($0).json") }
    }

    func report(_ task: SupervisorTask = .receipt) throws -> UseReport {
        try UseVerifier.supervisor(task: task, passport: passport, usePlan: plan, environment: environment,
                                   request: request, observations: { events }, terminal: { terminal }, stdout: { stdout })
    }

    mutating func change(_ index: Int, _ key: String, _ value: String?) throws {
        events[index] = try changing(events[index], "observation.attributes." + key, to: value)
    }

    mutating func publish(_ text: String) throws {
        let bytes = Data(text.utf8)
        stdout = bytes
        try change(2, "stdout_bytes", String(bytes.count))
        try change(2, "stdout_sha256", String(Catalog.sha256(bytes).dropFirst(7)))
    }

    static let document = """
    Selected spec node: SG-SPEC-9001 — Prepare a receipt
    Would execute prompt for: SG-SPEC-9001
    You are refining a specification node in SpecGraph.
    Spec node ID: SG-SPEC-9001
    Title: Prepare a receipt
    Goal:
    List the returned items.
    Allowed paths:
    - specs/nodes/SG-SPEC-9001.yaml
    Expected outputs:
    """

    static func synthetic() throws -> Self {
        let version = "a7531de82c0fd30160fd0c08c6c3cb76497c21b1"
        let hash = String(repeating: "1", count: 64)
        func encode(_ value: [String: Any]) throws -> Data {
            try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        }
        let build = try encode(["binary_sha256": hash, "specgraph_commit": version])
        let artifact = Catalog.sha256(build)
        var fixture = try Self { _ in Data() }
        fixture.environment = build
        fixture.request = try encode([
            "operation_id": "example", "artifact_digest": artifact, "use_plan_digest": Catalog.sha256(fixture.plan),
            "expected_id": SupervisorTask.receipt.id, "policy_sha256": hash, "binary_sha256": hash,
            "snapshot_sha256": hash, "state_sha256": hash
        ])
        fixture.terminal = try encode(["exit_code": 0, "stderr": "", "final_state_sha256": hash])
        let roles: [(String, String, [String: String])] = [
            ("select", "selection", ["binary_sha256": hash, "policy_sha256": hash,
                                     "snapshot_sha256": hash, "selected_id": SupervisorTask.receipt.id]),
            ("render", "render", ["decision_event_id": "event-1", "bound_id": SupervisorTask.receipt.id]),
            ("publish", "output", ["render_event_id": "event-2", "disposition": "emitted", "exit_code": "0",
                                    "final_state_sha256": hash, "stdout_bytes": "0", "stdout_sha256": hash])
        ]
        let digest = Catalog.sha256(fixture.passport)
        fixture.events = try roles.enumerated().map { index, role in
            let number = index + 1
            var fields = role.2
            fields["state_sha256"] = hash
            fields["trace_sequence"] = String(number)
            return try encode([
                "artifact_kind": "feature_observation", "schema_version": 1, "event_name": "fp.feature.code_path.executed",
                "implementation_element_id": role.0,
                "feature_passport": ["digest": digest, "feature_id": "feature.demo.supervisor-prompt",
                                     "passport_id": "fp.demo.supervisor-prompt", "version": "0.1.0",
                                     "probe_id": "demo.prompt." + role.1],
                "delivery": ["artifact_digest": artifact, "environment": "local",
                             "platform": "supervisor-dry-run", "git_sha": version],
                "runtime": ["operation_id": "example", "invocation_id": "call-\(number)"],
                "integrity": ["event_id": "event-\(number)", "idempotency_key": "event-\(number)"],
                "observation": ["attributes": fields, "occurred_at": "2026-12-01T00:00:00Z", "result": "success"]
            ])
        }
        try fixture.publish(document)
        return fixture
    }
}
