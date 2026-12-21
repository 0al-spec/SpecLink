import CatalogModel
import Foundation
import SpecEvidence
import Testing

@Test
func supervisorPlanHasLinkedProbesAndRequiresOneCompleteTask() throws {
    var fixture = try PromptFixture.synthetic()
    let valid = try fixture.report()
    #expect(valid.status == .consistent)
    #expect(valid.context.sources.map(\.resolution) == [.notRequested, .unsupportedLanguage, .unsupportedLanguage])
    #expect(valid.context.expectationDigest != nil)
    fixture.events.reverse()
    #expect(try fixture.report() == valid)
    fixture.events.reverse()
    let receipt = SupervisorTask.receipt
    for (key, value, field) in [("Spec node ID: SG-SPEC-9001", "Spec node ID: SG-SPEC-9002", "id"),
                                ("Title: Prepare a receipt", "Title: Prepare a shipment", "title"),
                                (receipt.goal, SupervisorTask.shipment.goal, "goal"),
                                (receipt.goal, receipt.goal + "\nExtra task", "goal"),
                                ("9001.yaml", "9002.yaml", "allowed_paths"),
                                ("Expected outputs:", "Allowed paths:", "sections")] {
        try fixture.publish(PromptFixture.document.replacingOccurrences(of: key, with: value))
        let result = try fixture.report()
        #expect(result.status == .inconsistent)
        #expect(result.findings.compactMap(\.field) == ["document." + field])
    }
}

@Test
func supervisorRejectsChangedIdentitiesBeforeComparingPayloads() throws {
    var crossed = try PromptFixture.synthetic()
    try crossed.change(2, "render_event_id", "foreign")
    try crossed.publish("private text")
    let report = try crossed.report()
    #expect(report.findings.map(\.reason) == [.brokenLink])
    try crossed.change(1, "decision_event_id", nil)
    #expect(try crossed.report().findings.map(\.reason) == [.missingField, .brokenLink])
    crossed.events.removeFirst()
    #expect(try crossed.report().findings.first?.boundary == .decision)

    for (key, value) in [("runtime.operation_id", "other"), ("delivery.git_sha", "another"),
                         ("integrity.event_id", "event-1"), ("runtime.invocation_id", "call-1"),
                         ("delivery.artifact_digest", "sha256:" + String(repeating: "9", count: 64))] {
        var f = try PromptFixture.synthetic()
        f.events[1] = try changing(f.events[1], key, to: value)
        #expect(throws: (any Error).self) { try f.report() }
    }
}

private let directory = ProcessInfo.processInfo.environment["SPECLINK_PROMPT_RUN"]

@Test(.enabled(if: directory != nil))
func replaySupervisorUse() throws {
    let root = URL(fileURLWithPath: try #require(directory), isDirectory: true)
    let files = try verifiedCapture(root)
    var operations = Set<String>()
    func load(_ name: String) throws -> PromptFixture {
        let record = try PromptFixture { file in
            try #require(files[file == "environment.json" ? file : "\(name)/\(file)"])
        }
        struct Request: Decodable { let operation_id: String }
        let request = try CheckedJSON.decode(Request.self, from: record.request)
        guard operations.insert(request.operation_id).inserted else {
            throw Catalog.Problem("Repeated operation in Supervisor capture")
        }
        return record
    }
    let tied = try load("tied")
    let switched = try load("switched")
    let restored = try load("restored")
    let revised = try load("revised")
    let edit = try load("change_during_render")
    let rerank = try load("switch_during_render")
    for (record, task) in [(tied, SupervisorTask.receipt), (switched, .shipment),
                           (restored, .receipt), (revised, .edited)] {
        #expect(try record.report(task).status == .consistent)
    }
    struct State: Decodable { let state_sha256, snapshot_sha256: String }
    struct Terminal: Decodable { let final_state_sha256: String }
    func state(_ record: PromptFixture) throws -> State {
        try CheckedJSON.decode(State.self, from: record.request)
    }
    #expect(try state(tied).state_sha256 == state(restored).state_sha256)
    let tiedOutput = try #require(files["tied/stdout"])
    #expect(tiedOutput == (try #require(files["restored/stdout"])))
    #expect(try state(tied).snapshot_sha256 != state(switched).snapshot_sha256)
    #expect(try state(tied).snapshot_sha256 == state(revised).snapshot_sha256)
    #expect(try state(tied).state_sha256 != state(revised).state_sha256)
    for (name, record, next) in [("change_during_render", edit, revised), ("switch_during_render", rerank, switched)] {
        let end = try CheckedJSON.decode(Terminal.self, from: #require(files["\(name)/terminal.json"]))
        #expect(try state(record).state_sha256 == state(tied).state_sha256)
        #expect(try end.final_state_sha256 == state(next).state_sha256)
        #expect(try record.report().status == .stale)
    }
    let wrongNode = try load("wrong_node").report()
    #expect(wrongNode.status == .inconsistent && wrongNode.findings.first?.field == "bound_id")
    var substituted = try load("wrong_goal")
    let wrongGoal = try substituted.report()
    #expect(wrongGoal.status == .inconsistent && wrongGoal.findings.compactMap(\.field) == ["document.goal"])
    substituted.terminal = .missing
    let incomplete = try substituted.report()
    #expect(incomplete.status == .inconsistent)
    #expect(incomplete.findings.compactMap(\.field) == ["terminal.json", "document.goal"])
    #expect(operations.count == 8)
    var crossed = tied
    let other = try #require(restored.report().events.first { $0.sequence == 2 })
    try crossed.change(2, "render_event_id", other.eventID)
    #expect(try crossed.report().findings.map(\.reason) == [.brokenLink])
    var lost = edit
    lost.stdout = .missing
    #expect(try lost.report().status == .missingEvidence)
    var leaked = edit
    try leaked.publish("Selected spec node: SG-SPEC-9001\n")
    #expect(try leaked.report().status == .inconsistent)
    #expect(try leaked.report().findings.first?.reason == .leakedOutput)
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
func refusalRetainsIndependentLeakEvidenceWhenTerminalIsLost() throws {
    var f = try PromptFixture.synthetic()
    let active = try f.report()
    #expect(active.artifacts.map(\.name) == ["terminal.json", "stdout"])
    #expect(active.artifacts.last?.digest == Catalog.sha256(Data(PromptFixture.document.utf8)))
    f.terminal = .missing
    #expect(try f.report().status == .missingEvidence)
    try f.change(2, "disposition", "stale_preview")
    let report = try f.report()
    #expect(report.status == .inconsistent)
    #expect(report.findings.map(\.reason) == [.leakedOutput, .missingFile])
    #expect(report.artifacts.map(\.name) == ["stdout"])
    #expect(!String(decoding: try JSONEncoder().encode(report), as: UTF8.self).contains(SupervisorTask.receipt.goal))
}

@Test
func missingTerminalPreservesIndependentPublicationContradictions() throws {
    var f = try PromptFixture.synthetic()
    f.terminal = .missing
    try f.change(2, "state_sha256", String(repeating: "9", count: 64))
    try f.change(2, "stdout_bytes", "5")
    try f.change(2, "stdout_sha256", String(repeating: "0", count: 64))
    let report = try f.report()
    #expect(report.status == .inconsistent)
    #expect(report.findings.map(\.reason) == [.missingFile, .mismatch, .mismatch, .mismatch])
    #expect(report.findings.compactMap(\.field) == ["terminal.json", "state_sha256", "stdout_bytes", "stdout_sha256"])
    #expect(report.findings.allSatisfy { $0.boundary == .output && $0.sequence == 3 })
    f.events.reverse()
    #expect(try f.report() == report)

    // Do not use a publication from a broken event chain for these comparisons.
    try f.change(0, "render_event_id", "unrelated")
    #expect(try f.report().findings.map(\.reason) == [.brokenLink, .missingFile])
}

@Test
func missingTerminalAndStdoutCannotEstablishARefusal() throws {
    var f = try PromptFixture.synthetic()
    f.terminal = .missing
    f.stdout = .missing
    #expect(try f.report().status == .missingEvidence)
    try f.change(2, "disposition", "stale_preview")
    try f.change(2, "exit_code", "2")
    try f.change(2, "final_state_sha256", String(repeating: "9", count: 64))
    let report = try f.report()
    #expect(report.status == .inconsistent)
    #expect(report.findings.map(\.reason) == [.missingFile, .missingFile, .mismatch, .mismatch])
    #expect(report.findings.compactMap(\.field) == ["stdout", "terminal.json", "stdout_bytes", "stdout_sha256"])

    // The declaration is now consistent with a refusal. Neither side file was retained.
    try f.change(2, "stdout_bytes", "0")
    try f.change(2, "stdout_sha256", String(Catalog.sha256(Data()).dropFirst(7)))
    let gap = try f.report()
    #expect(gap.status == .missingEvidence)
    #expect(gap.findings.map(\.reason) == [.missingFile, .missingFile])
    #expect(gap.artifacts.isEmpty)
}

@Test
func linkedEmissionStillChecksTheOriginalGoalWithoutATerminal() throws {
    var f = try PromptFixture.synthetic()
    let different = PromptFixture.document.replacingOccurrences(of: SupervisorTask.receipt.goal,
                                                                 with: SupervisorTask.shipment.goal)
    try f.publish(different)
    f.terminal = .missing
    let report = try f.report()
    #expect(report.status == .inconsistent)
    #expect(report.findings.map(\.reason) == [.missingFile, .mismatch])
    #expect(report.findings.compactMap(\.field) == ["terminal.json", "document.goal"])
    #expect(report.artifacts.map(\.name) == ["stdout"])

    try f.change(2, "render_event_id", "unrelated")
    #expect(try f.report().findings.map(\.reason) == [.brokenLink, .missingFile])
}
