import Foundation
import SpecLinkTrace
import SpecificationTrace

enum PlayerTime {
    case unknownTime
    case known(Int)
}

struct ResumePolicy {
    let playerTime: PlayerTime
    let apiMS: Int

    func select() -> (source: String, positionMS: Int) {
        switch playerTime {
        case .unknownTime: ("api", apiMS)
        case .known(let time): ("player", time)
        }
    }
}

enum Mode: String, Codable {
    case normal, recover, missing, wrongVideo, ignoreSession
    case boundary, beyond, minusBoundary, minusBeyond

    var shift: Int {
        switch self {
        case .boundary: 500
        case .beyond: 600
        case .minusBoundary: -500
        case .minusBeyond: -600
        default: 0
        }
    }
}

@MainActor
final class Player {
    let media: String
    let apiMS: Int
    let enabled: Bool
    let mode: Mode
    private var times: [String: PlayerTime] = [:]
    private(set) var calls = 0
    private(set) var entryMS: Int?

    init(media: String, apiMS: Int, enabled: Bool, mode: Mode) {
        self.media = media
        self.apiMS = apiMS
        self.enabled = enabled
        self.mode = mode
    }

    // A single displayed frame followed by pause. Session state lives only in this player.
    func pause(_ prior: Prior) throws -> Observation {
        guard let position = prior.positionMS else {
            times[prior.media] = .unknownTime
            return Observation(media: prior.media)
        }
        let operation = UUID()
        let paused = try Presentation.shared.present(media: prior.media, startMS: position, frameCount: 1)
        times[prior.media] = .known(paused.positionMS)
        return Observation(operation: operation, frame: paused)
    }

    func resume(run: UUID, present: (UUID, String, Int) throws -> Void) rethrows -> Receipt {
        let operation = UUID()
        guard enabled else {
            return Receipt(operation: operation, source: "disabled", samples: [], handoff: nil)
        }

        // Local trace pins scope one invocation. The harness independently pins the actual binary.
        let pins = TracePins(run: run, build: UUID(), passport: UUID(), plan: UUID(), operation: operation)
        let trace = TraceOperation(pins: pins, session: TraceSession(), uses: [1: 1])
        let journal = ResumeJournal()
        let time = mode == .ignoreSession ? .unknownTime : times[media] ?? .unknownTime
        let policy = ResumePolicy(playerTime: time, apiMS: apiMS)
        let selection = trace.producer(at: 1).choose(policy.select, project: { UInt32($0.positionMS) })
        let binding = Binding<(source: String, positionMS: Int), Int, Bool>(
            decision: { UInt32($0.positionMS) }, input: { UInt32($0) }, output: { $0 ? 1 : 0 }
        )
        var source = "unknown"
        _ = try selection.deliver(
            to: trace.use(at: 1, journal: journal.sink), through: binding,
            bind: { choice in
                source = choice.source
                return mode == .recover ? 0 : choice.positionMS
            },
            consume: { try play(at: $0, operation: operation, present: present) },
            onAbstention: { false }
        )
        let status = trace.close().review(at: 1, under: pins, stage: PlainResolution.self) { _, rule in rule == nil }
        return Receipt(operation: operation, source: source, samples: journal.samples, handoff: status.rawValue)
    }

    private func play(at input: Int, operation: UUID, present: (UUID, String, Int) throws -> Void) rethrows -> Bool {
        calls += 1
        entryMS = input
        #if REGRESS_START
        let start = 0
        #else
        var start = input
        if mode == .recover, case let .known(last) = times[media] {
            start = last
        }
        #endif
        let clip = mode == .wrongVideo ? (media == "clip-a" ? "clip-b" : "clip-a") : media
        try present(operation, clip, start + mode.shift)
        return true
    }
}
