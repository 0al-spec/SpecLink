import CatalogModel
import Foundation
@testable import SpecEvidence

/// Test-only adapter for the approved pair of Supervisor fixtures. No source
/// resolution or acceptance of a SpecGraph contract is implied by this replay.
struct PromptReplay {
    static let revision = "a7531de82c0fd30160fd0c08c6c3cb76497c21b1"
    static let planDigest = "sha256:9122fba6d0aec285e9324aed25a90e711c8acecfc9fde49070f87d28bd5ad6f2"
    static let links = DecisionUsePlan.Links(input: "decision_event_id", output: "render_event_id")

    let passport: Data
    let plan: DecisionUsePlan

    init() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Design/DecisionUse")
        passport = try Data(contentsOf: root.appendingPathComponent("supervisor-passport.json"))
        let bytes = try Data(contentsOf: root.appendingPathComponent("supervisor-plan.json"))
        plan = try DecisionUsePlan.read(bytes, digest: Self.planDigest, passportDigest: Catalog.sha256(passport),
                                        binding: "prompt-binding", criterion: "prompt-agrees")
        guard plan.profile == "supervisor_prompt_v1", plan.inputs.isEmpty else {
            throw Catalog.Problem("Expected a Supervisor plan with no route attempts")
        }
        try plan.checkBindings(declarations(passport), links: Self.links)
    }

    struct Request: Decodable {
        let operation_id, use_plan_digest, artifact_digest, expected_id: String
        let state_sha256, snapshot_sha256, policy_sha256, binary_sha256: String
    }

    struct Terminal: Decodable {
        let exit_code: Int
        let stderr, final_state_sha256: String
    }

    struct Record {
        let request: Request
        let terminal: Terminal
        var decision, input, output: Data
        var stdout: Data?

        init(read: (String) throws -> Data) throws {
            request = try CheckedJSON.decode(Request.self, from: read("request.json"))
            terminal = try CheckedJSON.decode(Terminal.self, from: read("terminal.json"))
            decision = try read("event-1.json")
            input = try read("event-2.json")
            output = try read("event-3.json")
            stdout = try read("stdout")
        }
    }

    enum Outcome { case emitted, stale }

    func verify(_ record: Record, environment: Data, task: PromptTask) throws -> Outcome {
        struct Environment: Decodable {
            let specgraph_commit, binary_sha256: String
        }
        let build = try CheckedJSON.decode(Environment.self, from: environment)
        let request = record.request
        let final = record.terminal
        let digests = [request.state_sha256, request.snapshot_sha256, request.policy_sha256,
                       request.binary_sha256, final.final_state_sha256]
        guard request.use_plan_digest == Self.planDigest,
              request.artifact_digest == Catalog.sha256(environment),
              build.specgraph_commit == Self.revision, request.binary_sha256 == build.binary_sha256,
              digests.allSatisfy({ Catalog.isSHA256("sha256:" + $0) }),
              !request.operation_id.isEmpty, request.expected_id == task.id else {
            throw Catalog.Problem("Mismatched Supervisor run inputs")
        }
        let context = ObservationContext(operationID: request.operation_id, artifactDigest: request.artifact_digest,
            revision: Self.revision, delivery: .init(environment: "local", platform: "supervisor-dry-run",
                                                   releaseID: nil, buildNumber: nil))
        // Deliver the result first to exercise correlation independent of file order.
        let packets = [record.output, record.decision, record.input]
        let trace = try DecisionTrace(context.read(packets, passport: passport), count: 3)
        let use = try trace.use(plan, startingAt: 1, links: Self.links)
        let decision = use.decision.observed
        let input = use.input.observed
        let output = use.output.observed
        for event in [decision, input, output] {
            try event.require("state_sha256", equals: request.state_sha256)
        }
        try decision.require("snapshot_sha256", equals: request.snapshot_sha256)
        try decision.require("binary_sha256", equals: request.binary_sha256)
        try decision.require("policy_sha256", equals: request.policy_sha256)
        try decision.require("selected_id", equals: task.id)
        try input.require("bound_id", equals: task.id)
        try output.require("final_state_sha256", equals: final.final_state_sha256)
        try output.require("exit_code", equals: String(final.exit_code))
        guard let bytes = record.stdout else { throw MissingDecisionEvidence("stdout") }
        try output.require("stdout_bytes", equals: String(bytes.count))
        try output.require("stdout_sha256", equals: String(Catalog.sha256(bytes).dropFirst(7)))

        if final.final_state_sha256 != request.state_sha256 {
            try output.require("disposition", equals: "stale_preview")
            guard final.exit_code == 2, final.stderr == "Dry-run selection failed: stale_preview\n",
                  bytes.isEmpty else { throw Catalog.Problem("Invalid stale refusal or leaked stdout") }
            return .stale
        }
        try output.require("disposition", equals: "emitted")
        guard final.exit_code == 0, final.stderr.isEmpty else { throw Catalog.Problem("Unexpected exit") }
        try task.check(bytes)
        return .emitted
    }
}

/// The fixed fixture supplies local bindings for both languages. Read the
/// declarations from the pinned bytes instead of assigning edges from events.
private func declarations(_ passport: Data) throws -> [String: DecisionUsePlan.Probe] {
    struct Document: Decodable {
        struct Element: Decodable {
            struct Use: Decodable { let relation, element_id: String }
            let id, role: String
            let uses: [Use]?
        }
        struct Probe: Decodable {
            let id, event: String
            let element_ids, required_runtime_fields, attributes: [String]
        }
        struct Implementation: Decodable { let elements: [Element] }
        struct Evidence: Decodable { let probes: [Probe] }
        struct Spec: Decodable {
            let implementation: Implementation
            let evidence: Evidence
        }
        let spec: Spec
    }
    let spec = try CheckedJSON.decode(Document.self, from: passport).spec
    var result: [String: DecisionUsePlan.Probe] = [:]
    for element in spec.implementation.elements where element.role != "test" {
        let probes = spec.evidence.probes.filter {
            $0.event == "fp.feature.code_path.executed" && $0.element_ids == [element.id]
        }
        guard probes.count == 1, let probe = probes.first else { throw Catalog.Problem(element.id) }
        result[element.id] = .init(id: probe.id, requiredRuntimeFields: Set(probe.required_runtime_fields),
                                   allowedAttributes: Set(probe.attributes),
                                   consumes: (element.uses ?? []).filter { $0.relation == "consumes" }.map(\.element_id))
    }
    return result
}

struct PromptTask: Sendable {
    let id, title, goal: String
    static let receipt = Self(id: "SG-SPEC-9001", title: "Prepare a receipt", goal: "List the returned items.")
    static let edited = Self(id: "SG-SPEC-9001", title: "Prepare a receipt", goal: "List the refunded items.")
    static let shipment = Self(id: "SG-SPEC-9002", title: "Prepare a shipment", goal: "Print the destination label.")

    /// Match the original synthetic fixture, independently of both selector headers.
    func check(_ bytes: Data) throws {
        guard let text = String(data: bytes, encoding: .utf8) else { throw Catalog.Problem("Invalid UTF-8") }
        let parts = text.components(separatedBy: "You are refining a specification node in SpecGraph.")
        guard parts.count == 2 else { throw Catalog.Problem("Expected one prompt") }
        let headers = parts[0].components(separatedBy: "\n")
        guard headers.filter({ $0.hasPrefix("Selected spec node: ") }) == ["Selected spec node: \(id) — \(title)"],
              headers.filter({ $0.hasPrefix("Would execute prompt for: ") }) == ["Would execute prompt for: \(id)"]
        else { throw Catalog.Problem("Unexpected prompt headers") }
        let lines = parts[1].split(separator: "\n").map(String.init)
        guard lines.prefix(2).elementsEqual(["Spec node ID: \(id)", "Title: \(title)"]),
              lines.filter({ $0.hasPrefix("Spec node ID: ") || $0.hasPrefix("Title: ") }).count == 2
        else { throw Catalog.Problem("Unexpected document identity") }
        let names = ["Goal:", "Allowed paths:", "Expected outputs:"]
        guard lines.filter(names.contains) == names, let start = lines.firstIndex(of: names[0]),
              let paths = lines.firstIndex(of: names[1]), let end = lines.firstIndex(of: names[2])
        else { throw Catalog.Problem("Missing or ambiguous sections") }
        guard lines[(start + 1)..<paths].elementsEqual([goal]) else { throw Catalog.Problem("Unexpected goal") }
        guard lines[(paths + 1)..<end].elementsEqual(["- specs/nodes/\(id).yaml"]) else {
            throw Catalog.Problem("Unexpected allowed path")
        }
    }
}
