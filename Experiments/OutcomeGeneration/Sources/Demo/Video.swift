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

enum VideoReason: String { case media, position }
enum VideoError: Error { case scopeMismatch, invalidFlow, state, boundary }

@MainActor
@SpecObject(ResumePosition.perform)
struct Resume {
    func callAsFunction(_ request: VideoRequest) throws -> Bool {
        try deps.device.perform(request)
    }
}

@MainActor
final class VideoDevice: OutcomeDevice {
    enum Channel {
        case live
        case model([EffectObservation<String, VideoEffect>])
    }
    private let channel: Channel

    init(_ channel: Channel = .live) { self.channel = channel }

    enum State {
        case initial
        case pinned(VideoTarget)
        case requested(VideoTarget)
        case observed(VideoTarget, operation: String)
    }
    private(set) var state = State.initial

    func availability(_ request: VideoRequest) -> OutcomeAvailability {
        request.enabled ? .enabled : .disabled
    }

    func expected(_ request: VideoRequest) throws -> VideoTarget {
        guard case .initial = state else { throw VideoError.state }
        let expected: VideoTarget
        if let prior = request.prior, prior.media == request.media, let time = prior.positionMS {
            expected = VideoTarget(media: request.media, expectedSource: "player", expectedMS: time)
        } else {
            expected = VideoTarget(media: request.media, expectedSource: "api", expectedMS: request.apiMS)
        }
        state = .pinned(expected)
        return expected
    }

    // Release the collector only once the target is fixed. The collector owns
    // process launch and sends the captured journal separately on the next line.
    func perform(_ request: VideoRequest) throws -> Bool {
        guard case let .pinned(target) = state else { throw VideoError.state }
        state = .requested(target)
        if case .model = channel { return request.enabled }
        try send(Ready(attempt: request.attempt, media: target.media,
                       expectedMS: target.expectedMS, expectedSource: target.expectedSource))
        return true
    }

    func observe(_ request: VideoRequest) throws -> [EffectObservation<String, VideoEffect>] {
        guard case let .requested(target) = state else { throw VideoError.state }
        if case let .model(readings) = channel {
            state = .observed(target, operation: "model")
            return readings
        }
        let journal = try VideoJournal(readMessage(), for: request)
        let effects = try journal.observations()
        state = .observed(target, operation: journal.operation)
        return effects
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
    let attempt, operation, outcome, finding: String
    let expectedMS: Int
    let expectedSource, media: String
    let calls: Int
    let criterion, digest, catalogDigest: String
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
package func checkAttempt() throws {
    let request = try JSONDecoder().decode(VideoRequest.self, from: readMessage())
    let device = VideoDevice()
    let result = try ResumePosition.check(request, using: device)
    guard case let .observed(target, operation) = device.state else { throw VideoError.state }
    let finding: String
    switch result.verdict {
    case .violated(let reason): finding = reason.rawValue
    default: finding = result.verdict.status
    }
    try send(CheckedVideo(
        attempt: request.attempt, operation: operation, outcome: result.verdict.status, finding: finding,
        expectedMS: target.expectedMS, expectedSource: target.expectedSource, media: target.media,
        calls: result.entries, criterion: result.criterion, digest: result.digest,
        catalogDigest: ResumePosition.perform.catalogDigest
    ))
}

// Numeric controls, independent of the 100 ms granularity of the rendered fixture.
package func checkVideo() throws -> Int {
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
