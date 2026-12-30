import Foundation
import SpecLink

public enum PlaybackHistory: Sendable {
    case unknown
    case current(media: String, positionMS: Int)
    case previousSession(media: String, positionMS: Int)
}

/// Local fault controls. A caller chooses a model once and never supplies displayed frames.
public enum PlaybackMode: Sendable {
    case normal, regression, recover, missing, disabled, wrongVideo, falseReply, ignoreSession
    case boundary, beyond, minusBoundary, minusBeyond
    case foreignFirst, foreignLater, duplicateFirst, reversed, disabledWithReading
}

public typealias PlaybackError = OutcomeError
public enum PlaybackReceipt: Equatable, Sendable { case notSent, sent(Bool) }
public enum PlaybackTransfer: Sendable { case notSent, aligned, changed }
public enum PlaybackSource: String, Sendable { case api, player, disabled }
public enum PlayPosition: Equatable, Sendable { case notSent, at(Int) }
public enum PlaybackReadingState: Equatable, Sendable {
    case unobserved
    case observed(media: String, positionMS: Int)
}

public struct PlaybackReading: Sendable {
    public enum Slot: Sendable { case first, later }
    public let scope, media: String
    public let slot: Slot
    public let positionMS: Int

    var state: PlaybackReadingState { .observed(media: media, positionMS: positionMS) }
}

public struct PlaybackReport: Sendable {
    public let run, activation, build, attempt, session, operation: String
    let launch, entryPoint: String
    public let entryOperation: UInt64
    public let entries, commands: Int
    public let criterion, digest, media: String
    public let expectedMS: Int
    public let expectedSource, source: PlaybackSource
    public let decision, input: PlayPosition
    public let receipt: PlaybackReceipt
    public let readings: [PlaybackReading]
    public let verdict: OutcomeVerdict<VideoReason>

    public var transfer: PlaybackTransfer {
        guard commands > 0 else { return .notSent }
        return decision == input ? .aligned : .changed
    }

    public var first: PlaybackReadingState {
        readings.first { $0.slot == .first }.map(\.state) ?? .unobserved
    }

    public var last: PlaybackReadingState { readings.last.map(\.state) ?? .unobserved }

    var lastLater: PlaybackReadingState {
        readings.last { $0.slot == .later }.map(\.state) ?? .unobserved
    }

    @MainActor
    init(result: OutcomeResult<VideoReason, PlaybackReceipt>, device: VideoDevice) throws {
        guard case let .observed(target, evidence) = device.state,
              let origin = PlaybackSource(rawValue: target.expectedSource) else { throw VideoError.state }
        let request = evidence.request
        guard result.returned == evidence.receipt else { throw VideoError.invalidFlow }
        launch = device.launch
        entryPoint = device.entryPoint
        run = request.run
        activation = request.activation
        build = request.build
        attempt = request.attempt
        session = evidence.session
        operation = evidence.operation
        entryOperation = result.operation
        entries = result.entries
        commands = evidence.calls
        criterion = result.criterion
        digest = result.digest
        verdict = result.verdict
        media = target.media
        expectedMS = target.expectedMS
        expectedSource = origin
        source = evidence.source
        decision = evidence.decision
        input = evidence.input
        receipt = evidence.receipt
        readings = evidence.effects.map {
            PlaybackReading(scope: $0.scope, media: $0.value.media,
                            slot: $0.slot == .first ? .first : .later, positionMS: $0.value.positionMS)
        }
    }
}

/// The public initializer selects the local model. Only the package driver can open the launch barrier.
public struct Player: Sendable {
    public typealias Output = PlaybackReport

    private enum Provider: Sendable {
        case local(Int, String, PlaybackHistory, PlaybackMode)
        case collector(VideoRequest)
    }
    private let provider: Provider

    public init(apiMS: Int, media: String = "clip-a", history: PlaybackHistory = .unknown,
                mode: PlaybackMode = .normal) {
        provider = .local(apiMS, media, history, mode)
    }

    init(live request: VideoRequest) { provider = .collector(request) }

    @MainActor
    func prepare(caller: String = #function) throws -> (VideoRequest, VideoDevice) {
        let entryPoint = String(describing: Self.self) + "." + String(caller.prefix { $0 != "(" })
        switch provider {
        case .collector(let request):
            return (request, VideoDevice(.live, entryPoint: entryPoint))
        case let .local(api, media, history, mode):
            let prior: VideoRequest.Prior?
            switch history {
            case .unknown, .previousSession: prior = nil
            case let .current(clip, time): prior = .init(media: clip, positionMS: time)
            }
            let request = VideoRequest(run: UUID().uuidString, activation: UUID().uuidString,
                                       attempt: UUID().uuidString, build: "local", mode: "local", media: media,
                                       enabled: mode != .disabled && mode != .disabledWithReading,
                                       apiMS: api, prior: prior)
            return (request, VideoDevice(.local(mode), entryPoint: entryPoint))
        }
    }
}
