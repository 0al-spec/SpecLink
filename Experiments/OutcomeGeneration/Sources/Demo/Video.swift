import Foundation
import SpecLink

struct VideoRequest: Decodable, Equatable {
    struct Prior: Decodable, Equatable {
        let media: String
        let positionMS: Int?
    }

    let run, activation, attempt, build, mode, media: String
    let enabled: Bool
    let apiMS: Int
    // The player process is the session. A prior belongs to this launch only.
    let prior: Prior?
    var scope: String { attempt }
}

struct VideoTarget {
    let media, expectedSource: String
    let expectedMS: Int
}

struct VideoEffect {
    let media: String
    let positionMS: Int
}

enum VideoReason { case media, position }
enum VideoError: Error { case scopeMismatch, invalidFlow, state, boundary }

@MainActor
@SpecObject(VideoCheck.perform)
struct Resume {
    func callAsFunction(_ request: VideoRequest) throws -> Bool {
        try deps.device.perform(request)
    }
}

@MainActor
final class VideoDevice {
    private(set) var target: VideoTarget?
    private(set) var operation: String?
    private(set) var calls = 0

    func availability(_ request: VideoRequest) -> OutcomeAvailability {
        request.enabled ? .enabled : .disabled
    }

    func expected(_ request: VideoRequest) throws -> VideoTarget {
        guard target == nil else { throw VideoError.state }
        let expected: VideoTarget
        if let prior = request.prior, prior.media == request.media, let time = prior.positionMS {
            expected = VideoTarget(media: request.media, expectedSource: "player", expectedMS: time)
        } else {
            expected = VideoTarget(media: request.media, expectedSource: "api", expectedMS: request.apiMS)
        }
        target = expected
        return expected
    }

    // Release the collector only once the target is fixed. The collector owns
    // process launch and sends the captured journal separately on the next line.
    func perform(_ request: VideoRequest) throws -> Bool {
        guard let target, calls == 0 else { throw VideoError.state }
        calls += 1
        try send(Ready(attempt: request.attempt, media: target.media,
                       expectedMS: target.expectedMS, expectedSource: target.expectedSource))
        return true
    }

    func observe(_ request: VideoRequest) throws -> [EffectObservation<String, VideoEffect>] {
        guard calls == 1, operation == nil else { throw VideoError.state }
        let journal = try VideoJournal(readMessage(), for: request)
        operation = journal.operation
        return try journal.observations()
    }

    nonisolated static func compare(_ target: VideoTarget, _ actual: VideoEffect) -> EffectMatch<VideoReason> {
        guard actual.media == target.media else { return .violated(.media) }
        let delta = actual.positionMS.subtractingReportingOverflow(target.expectedMS)
        guard !delta.overflow, (-500...500).contains(delta.partialValue) else { return .violated(.position) }
        return .met
    }
}

private struct Ready: Encodable {
    let ready = true
    let attempt, media: String
    let expectedMS: Int
    let expectedSource: String
}

private struct CheckedVideo: Encodable {
    let attempt, operation, outcome: String
    let expectedMS: Int
    let expectedSource, media: String
    let calls: Int
    let criterion, digest: String
}

private func readMessage() throws -> Data {
    guard let line = readLine() else { throw VideoError.state }
    return Data(line.utf8)
}

private func send(_ message: some Encodable) throws {
    var data = try JSONEncoder().encode(message)
    data.append(0x0A)
    try FileHandle.standardOutput.write(contentsOf: data)
}

@MainActor
func checkAttempt() throws {
    let request = try JSONDecoder().decode(VideoRequest.self, from: readMessage())
    let device = VideoDevice()
    let result = try VideoCheck.check(request, using: device, availability: device.availability(request))
    guard let target = device.target, let operation = device.operation else { throw VideoError.state }
    try send(CheckedVideo(
        attempt: request.attempt, operation: operation, outcome: result.verdict.status,
        expectedMS: target.expectedMS, expectedSource: target.expectedSource, media: target.media,
        calls: device.calls, criterion: result.criterion, digest: result.digest
    ))
}

// Numeric controls, independent of the 100 ms granularity of the rendered fixture.
func checkVideo() throws -> Int {
    let target = VideoTarget(media: "clip-a", expectedSource: "api", expectedMS: 42_000)
    let cases = [(-501, false), (-500, true), (500, true), (501, false)]
    for (offset, allowed) in cases {
        let effect = VideoEffect(media: target.media, positionMS: target.expectedMS + offset)
        switch (VideoDevice.compare(target, effect), allowed) {
        case (.met, true), (.violated(.position), false): break
        default: throw VideoError.boundary
        }
    }
    return cases.count
}
