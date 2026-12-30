import Foundation
import SpecLinkRuntime

private struct Frame: Decodable {
    let operation, slot, media: String
    let positionMS: Int
}

private struct Link: Decodable {
    let operation, call, event, point: String
    let after: String?
}

// Project only the links and observations. The collector validates transport and pixel markers.
private struct Journal: Decodable {
    let run, activation, build, attempt, media, operation, source: String
    let enabled: Bool
    let calls: Int
    let samples: [Link]
    let handoff, firstError, laterError: String?
    let entryMS: Int?
    let prior: Prior?
    let frame, later: Frame?

    struct Prior: Decodable { let media: String }

    func validate() throws {
        if !enabled {
            guard source == "disabled", calls == 0, samples.isEmpty, handoff == nil, entryMS == nil,
                  prior == nil, frame == nil, later == nil, firstError == nil, laterError == nil else {
                throw InvalidJournal.disabled
            }
            return
        }
        guard calls == 1, source == "api" || source == "player", handoff == "linked",
              samples.map(\.point) == ["decision", "input", "output"],
              Set(samples.map(\.event)).count == 3 else { throw InvalidJournal.flow }
        var parent: String?
        for link in samples {
            guard link.operation == operation, link.call == samples[0].call, link.after == parent else {
                throw InvalidJournal.flow
            }
            parent = link.event
        }
        guard frame == nil || frame?.slot == "first", later == nil || later?.slot == "later",
              firstError == nil || (frame == nil && later == nil && laterError == nil),
              laterError == nil || later == nil else { throw InvalidJournal.presentation }
    }
}

private enum InvalidJournal: Error { case scope, flow, disabled, presentation, reusedID }
private enum Mismatch { case video, position }
private struct Response: Encodable { let attempt, operation, outcome: String }

private struct Request: Decodable {
    let run, activation, build, attempt, media: String
    let enabled: Bool
    let expectedMS: Int
    let journal: Journal

    func evaluate() throws -> Response {
        guard journal.run == run, journal.activation == activation, journal.build == build,
              journal.attempt == attempt, journal.enabled == enabled, journal.media == media else {
            throw InvalidJournal.scope
        }
        try journal.validate()
        let check = OutcomeCheck<String, (media: String, ms: Int), Frame, Mismatch>(
            scope: journal.operation, target: (media, expectedMS)
        ) { target, frame in
            guard frame.media == target.media else { return .violated(.video) }
            let delta = frame.positionMS.subtractingReportingOverflow(target.ms)
            guard !delta.overflow, (-500...500).contains(delta.partialValue) else { return .violated(.position) }
            return .met
        }
        var observations: [EffectObservation<String, Frame>] = []
        if let first = journal.frame {
            observations.append(.init(scope: first.operation, slot: .first, value: first))
        }
        if let later = journal.later {
            observations.append(.init(scope: later.operation, slot: .later, value: later))
        }
        let verdict = try check.check(observations, availability: enabled ? .enabled : .disabled)
        return Response(attempt: attempt, operation: journal.operation, outcome: verdict.status)
    }
}

do {
    let input = FileHandle.standardInput.readDataToEndOfFile()
    let batch = try JSONDecoder().decode([Request].self, from: input)
    var seen = Set<String>()
    let results = try batch.map { request in
        guard seen.insert(request.attempt.lowercased()).inserted,
              seen.insert(request.journal.operation.lowercased()).inserted else { throw InvalidJournal.reusedID }
        return try request.evaluate()
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(results))
} catch {
    FileHandle.standardError.write(Data("ResumeOutcome: \(error)\n".utf8))
    exit(1)
}
