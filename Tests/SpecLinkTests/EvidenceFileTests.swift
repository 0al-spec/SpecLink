import Foundation
import SpecEvidence
import Testing

private struct ReadFailure: Error {}

@Test
func supervisorReadsEachFileOnceAndOnlyAfterItsPrerequisites() throws {
    let fixture = try PromptFixture.synthetic()
    var order: [String] = []
    func review(_ terminal: () throws -> EvidenceFile,
                _ stdout: () throws -> EvidenceFile, events: [Data]) throws -> UseReport {
        try UseVerifier.supervisor(
            task: .receipt, passport: fixture.passport, usePlan: fixture.plan,
            environment: fixture.environment, request: fixture.request,
            observations: { order.append("events"); return events },
            terminal: { order.append("terminal"); return try terminal() },
            stdout: { order.append("stdout"); return try stdout() }
        )
    }

    let record = fixture.terminal
    let output = fixture.stdout
    let full = try review({ record }, { output }, events: fixture.events)
    #expect(full == (try fixture.report()))
    #expect(order == ["events", "terminal", "stdout"])

    order = []
    #expect(throws: (any Error).self) {
        try review({ record }, { output }, events: [Data()])
    }
    #expect(order == ["events"])

    order = []
    #expect(throws: (any Error).self) {
        try review({ .retained(Data()) }, { output }, events: fixture.events)
    }
    #expect(order == ["events", "terminal"])

    order = []
    #expect(throws: ReadFailure.self) {
        try review({ throw ReadFailure() }, { output }, events: fixture.events)
    }
    #expect(order == ["events", "terminal"])

    order = []
    #expect(throws: ReadFailure.self) {
        try review({ .missing }, { throw ReadFailure() }, events: fixture.events)
    }
    #expect(order == ["events", "terminal", "stdout"])
}

@Test
func evidenceFilesOnlyReadLocalURLs() throws {
    let remote = try #require(URL(string: "https://example.invalid/stdout"))
    #expect(throws: CocoaError.self) { try EvidenceFile(contentsOf: remote) }
}
