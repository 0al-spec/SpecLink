import Foundation
import SpecLink

struct VideoRequest: Sendable, Decodable, Equatable {
    struct Prior: Sendable, Decodable, Equatable {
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

public enum VideoReason: String, Sendable { case media, position }
enum VideoError: Error { case scopeMismatch, invalidFlow, state, boundary }

@MainActor
@SpecObject(ResumePosition.perform)
struct Resume {
    func callAsFunction(_ request: VideoRequest) throws -> PlaybackReceipt {
        try deps.device.perform(request)
    }
}

@MainActor
final class VideoDevice: OutcomeDevice {
    enum Channel {
        case live
        case local(PlaybackMode)
    }
    private let channel: Channel

    let launch = UUID().uuidString.lowercased()
    let entryPoint: String

    init(_ channel: Channel, entryPoint: String) {
        self.channel = channel
        self.entryPoint = entryPoint
    }

    func scope(for request: VideoRequest) -> String { request.attempt }

    enum State {
        case initial
        case pinned(VideoTarget)
        case requested(VideoTarget, VideoCapture)
        case observed(VideoTarget, VideoCapture)
    }
    private(set) var state = State.initial

    func availability(_ request: VideoRequest) -> OutcomeAvailability {
        request.enabled ? .enabled : .disabled
    }

    func expected(_ request: VideoRequest) throws -> VideoTarget {
        guard case .initial = state else { throw VideoError.state }
        guard (0...60_000).contains(request.apiMS), !request.media.isEmpty,
              (0...60_000).contains(request.prior?.positionMS ?? 0) else { throw VideoError.invalidFlow }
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
    func perform(_ request: VideoRequest) throws -> PlaybackReceipt {
        guard case let .pinned(target) = state else { throw VideoError.state }
        let capture: VideoCapture
        switch channel {
        case .live:
            try send(Ready(launch: launch, attempt: request.attempt, media: target.media,
                           expectedMS: target.expectedMS, expectedSource: target.expectedSource))
            let journal = try VideoJournal(readMessage(), for: request, launch: launch)
            capture = try VideoCapture.live(request, journal: journal)
        case .local(let mode):
            capture = VideoCapture.local(request, mode: mode)
        }
        state = .requested(target, capture)
        return capture.receipt
    }

    func observe(_ request: VideoRequest) throws -> [EffectObservation<String, VideoEffect>] {
        guard case let .requested(target, capture) = state, capture.request == request else {
            throw VideoError.state
        }
        state = .observed(target, capture)
        return capture.effects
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
    let launch: String
    let attempt, media: String
    let expectedMS: Int
    let expectedSource: String
}

private struct CheckedVideo: Encodable {
    let report: PlaybackReport

    private struct Frame: Encodable {
        let media: String
        let positionMS: Int
    }

    private enum CodingKeys: CodingKey {
        case attempt, operation, outcome, finding, expectedMS, expectedSource, media, calls
        case criterion, digest, catalogDigest, run, activation, build, session, launch
        case entryPoint, entryOperation, playCalls, source, decisionMS, inputMS, receipt, transfer, first, later
    }

    func encode(to encoder: Encoder) throws {
        func frame(_ state: PlaybackReadingState) -> Frame? {
            guard case let .observed(media, ms) = state else { return nil }
            return Frame(media: media, positionMS: ms)
        }
        func position(_ value: PlayPosition) -> Int? {
            guard case let .at(ms) = value else { return nil }
            return ms
        }
        let receipt: Int?
        switch report.receipt {
        case .notSent: receipt = nil
        case .sent(let accepted): receipt = accepted ? 1 : 0
        }
        let finding: String
        switch report.verdict {
        case .violated(let reason): finding = reason.rawValue
        default: finding = report.verdict.status
        }
        var output = encoder.container(keyedBy: CodingKeys.self)
        try output.encode(report.run, forKey: .run)
        try output.encode(report.activation, forKey: .activation)
        try output.encode(report.build, forKey: .build)
        try output.encode(report.session, forKey: .session)
        try output.encode(report.launch, forKey: .launch)
        try output.encode(report.attempt, forKey: .attempt)
        try output.encode(report.operation, forKey: .operation)
        try output.encode(report.verdict.status, forKey: .outcome)
        try output.encode(finding, forKey: .finding)
        try output.encode(report.expectedMS, forKey: .expectedMS)
        try output.encode(report.expectedSource.rawValue, forKey: .expectedSource)
        try output.encode(report.media, forKey: .media)
        try output.encode(report.entries, forKey: .calls)
        try output.encode(report.criterion, forKey: .criterion)
        try output.encode(report.digest, forKey: .digest)
        try output.encode(ResumePosition.perform.catalogDigest, forKey: .catalogDigest)
        try output.encode(report.entryPoint, forKey: .entryPoint)
        try output.encode(report.entryOperation, forKey: .entryOperation)
        try output.encode(report.commands, forKey: .playCalls)
        try output.encode(report.source.rawValue, forKey: .source)
        try output.encode(position(report.decision), forKey: .decisionMS)
        try output.encode(position(report.input), forKey: .inputMS)
        try output.encode(receipt, forKey: .receipt)
        try output.encode(String(describing: report.transfer), forKey: .transfer)
        try output.encode(frame(report.first), forKey: .first)
        try output.encode(frame(report.lastLater), forKey: .later)
    }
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
    let player = Player(live: request)
    let report = try player.resume()
    try send(CheckedVideo(report: report))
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
