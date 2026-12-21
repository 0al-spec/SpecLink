import CatalogModel
import Foundation
@testable import SpecEvidence
import Testing

@Test
func supervisorPlanHasLinkedProbesAndRequiresOneCompleteTask() throws {
    let replay = try PromptReplay()
    #expect(replay.plan.consumer.element_id == "render")
    let text = """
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
    let receipt = PromptTask.receipt
    try receipt.check(Data(text.utf8))
    for (key, value) in [("Spec node ID: SG-SPEC-9001", "Spec node ID: SG-SPEC-9002"),
                         ("Title: Prepare a receipt", "Title: Prepare a shipment"),
                         (receipt.goal, PromptTask.shipment.goal), (receipt.goal, receipt.goal + "\nExtra task"),
                         ("9001.yaml", "9002.yaml"), ("Expected outputs:", "Allowed paths:")] {
        let changed = text.replacingOccurrences(of: key, with: value)
        #expect(throws: Catalog.Problem.self) { try receipt.check(Data(changed.utf8)) }
    }
}

private let directory = ProcessInfo.processInfo.environment["SPECLINK_PROMPT_RUN"]

/// Only the explicitly selected fresh capture can exercise the integration.
/// The project does not ship an agent workspace, binary or recorded journal.
@Test(.enabled(if: directory != nil))
func replaySupervisorUse() throws {
    let root = URL(fileURLWithPath: try #require(directory), isDirectory: true)
    let files = try verifiedCapture(root)
    let environment = try #require(files["environment.json"])
    let replay = try PromptReplay()
    var operations = Set<String>()
    func load(_ name: String) throws -> PromptReplay.Record {
        let record = try PromptReplay.Record { file in
            try #require(files["\(name)/\(file)"])
        }
        try #require(operations.insert(record.request.operation_id).inserted)
        return record
    }
    let tied = try load("tied")
    let switched = try load("switched")
    let restored = try load("restored")
    let revised = try load("revised")
    let edit = try load("change_during_render")
    let rerank = try load("switch_during_render")

    for (record, task) in [(tied, PromptTask.receipt), (switched, .shipment), (restored, .receipt), (revised, .edited)] {
        #expect(try replay.verify(record, environment: environment, task: task) == .emitted)
    }
    #expect(tied.request.state_sha256 == restored.request.state_sha256)
    #expect(tied.stdout == restored.stdout)
    #expect(tied.request.snapshot_sha256 != switched.request.snapshot_sha256)
    #expect(tied.request.snapshot_sha256 == revised.request.snapshot_sha256)
    #expect(tied.request.state_sha256 != revised.request.state_sha256)
    for (record, next) in [(edit, revised), (rerank, switched)] {
        #expect(record.request.state_sha256 == tied.request.state_sha256)
        #expect(record.terminal.final_state_sha256 == next.request.state_sha256)
        #expect(try replay.verify(record, environment: environment, task: .receipt) == .stale)
    }

    func reject(_ record: PromptReplay.Record, _ reason: String) {
        let error = #expect(throws: Catalog.Problem.self) {
            try replay.verify(record, environment: environment, task: .receipt)
        }
        #expect(error?.description.contains(reason) == true)
    }
    reject(try load("wrong_node"), "bound_id mismatch")
    reject(try load("wrong_goal"), "Unexpected goal")

    // The first and last tasks and states agree. Only the event reference differs.
    var crossed = tied
    let other = try CheckedJSON.decode(Identity.self, from: restored.input)
    crossed.output = try changing(crossed.output, "observation.attributes.render_event_id", to: other.integrity.event_id)
    reject(crossed, "render_event_id mismatch")

    var missingLink = tied
    missingLink.input = try changing(missingLink.input, "observation.attributes.decision_event_id", to: nil)
    let gap = #expect(throws: MissingDecisionEvidence.self) {
        try replay.verify(missingLink, environment: environment, task: .receipt)
    }
    #expect(gap?.description.contains("decision_event_id") == true)

    var missing = edit
    missing.stdout = nil
    #expect(throws: MissingDecisionEvidence.self) {
        try replay.verify(missing, environment: environment, task: .receipt)
    }
    // Recompute both output fields. A self-consistent leak is still a leak.
    var leaked = edit
    let bytes = Data("Selected spec node: SG-SPEC-9001\n".utf8)
    leaked.stdout = bytes
    let length = try changing(leaked.output, "observation.attributes.stdout_bytes", to: String(bytes.count))
    leaked.output = try changing(length, "observation.attributes.stdout_sha256",
                                 to: String(Catalog.sha256(bytes).dropFirst(7)))
    reject(leaked, "leaked stdout")
}

private struct Identity: Decodable {
    struct Integrity: Decodable { let event_id: String }
    let integrity: Integrity
}

private func verifiedCapture(_ root: URL) throws -> [String: Data] {
    let bytes = try Data(contentsOf: root.appendingPathComponent("complete.json"))
    let hashes = try CheckedJSON.decode([String: String].self, from: bytes)
    let runs = ["tied", "switched", "restored", "revised", "wrong_node", "wrong_goal",
                "change_during_render", "switch_during_render"]
    let files = ["request.json", "terminal.json", "stdout", "event-1.json", "event-2.json", "event-3.json"]
    let expected = runs.flatMap { run in files.map { "\(run)/\($0)" } } + ["environment.json"]
    try #require(Set(hashes.keys) == Set(expected))
    for run in runs {
        let found = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(run).path)
        try #require(Set(found) == Set(files))
    }
    var verified: [String: Data] = [:]
    for name in expected {
        let data = try Data(contentsOf: root.appendingPathComponent(name))
        try #require(hashes[name] == Catalog.sha256(data), "Changed capture file \(name)")
        verified[name] = data
    }
    return verified
}

@Test
func staleRequiresAPositiveRefusalAndRetainedEmptyBytes() throws {
    let state = String(repeating: "a", count: 64)
    let changed = String(repeating: "b", count: 64)
    let end = PromptRelease.Terminal(exit_code: 2, stderr: "Dry-run selection failed: stale_preview\n",
                                     final_state_sha256: changed)
    func findings(_ file: Data?, declared: Data, disposition: String = "stale_preview") -> [UseFinding] {
        let record = UseComparison([
            "disposition": disposition, "exit_code": "2", "final_state_sha256": changed,
            "stdout_bytes": String(declared.count),
            "stdout_sha256": String(Catalog.sha256(declared).dropFirst(7))
        ], .output, sequence: 3)
        return PromptRelease(initialState: state, terminal: end, stdout: file).assess(record)
    }
    #expect(findings(Data(), declared: Data()).map(\.reason) == [.staleRefusal])
    #expect(findings(nil, declared: Data()).map(\.reason) == [.missingFile])
    #expect(findings(Data(), declared: Data(), disposition: "emitted").map(\.reason) == [.mismatch])
    let leak = Data("private output".utf8)
    let leaked = findings(leak, declared: leak)
    #expect(leaked.first?.reason == .leakedOutput)
    #expect(!leaked.contains { $0.reason == .staleRefusal })
    let gap = findings(nil, declared: leak)
    #expect(gap.contains { $0.reason == .missingFile } && gap.contains { $0.reason == .mismatch })
    let missing = PromptRelease(initialState: state, terminal: nil, stdout: Data()).assess(nil)
    #expect(missing.map(\.reason) == [.missingFile])
    #expect(!String(decoding: try JSONEncoder().encode(leaked), as: UTF8.self).contains("private output"))
}
