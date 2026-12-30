import Foundation
import SpecLink

/// Projection of the live PlayerResume journal. The collector separately checks
/// installation, process isolation, display markers and the archived bytes.
struct VideoJournal: Decodable {
    struct Link: Decodable {
        let operation, call, event, point: String
        let after: String?
        let code: UInt32
    }

    struct Frame: Decodable {
        let operation: String?
        let slot, media: String
        let positionMS: Int?
        let presentedTime: Double?
    }

    let session, operation, source: String
    let launch: String?
    let samples: [Link]
    let calls: Int
    let handoff, firstError, laterError: String?
    let entryMS: Int?
    let prior, frame, later: Frame?
    let attempt: String
    let enabled: Bool

    init(_ bytes: Data, for request: VideoRequest, launch: String) throws {
        let decoder = JSONDecoder()
        // Compare the original request projection, including mode and prior;
        // the projection never supplies the previously fixed target.
        let echoed = try decoder.decode(VideoRequest.self, from: bytes)
        guard echoed == request else { throw VideoError.scopeMismatch }
        self = try decoder.decode(Self.self, from: bytes)
        guard self.launch == launch else { throw VideoError.scopeMismatch }
        var ids = Set<UUID>()
        for id in [request.run, request.activation, attempt, session, operation, launch] {
            try Self.claim(id, in: &ids)
        }
        if let prior {
            guard prior.slot == "prior" else { throw VideoError.scopeMismatch }
            if prior.positionMS != nil {
                guard let id = prior.operation, let time = prior.presentedTime, time.isFinite, time > 0 else {
                    throw VideoError.scopeMismatch
                }
                try Self.claim(id, in: &ids)
            } else if prior.operation != nil || prior.presentedTime != nil {
                throw VideoError.scopeMismatch
            }
        }
        if enabled {
            try validateFlow(ids: &ids)
        } else {
            guard calls == 0, source == "disabled", samples.isEmpty, handoff == nil, entryMS == nil,
                  prior == nil, frame == nil, later == nil, firstError == nil, laterError == nil else {
                throw VideoError.invalidFlow
            }
        }
    }

    private static func claim(_ value: String, in ids: inout Set<UUID>) throws {
        guard let id = UUID(uuidString: value), ids.insert(id).inserted else { throw VideoError.scopeMismatch }
    }

    private func validateFlow(ids: inout Set<UUID>) throws {
        guard calls == 1, source == "api" || source == "player", handoff == "linked",
              samples.map(\.point) == ["decision", "input", "output"] else { throw VideoError.invalidFlow }
        let call = samples[0].call
        try Self.claim(call, in: &ids)
        var parent: String?
        for link in samples {
            guard link.operation == operation, link.call == call, link.after == parent else {
                throw VideoError.scopeMismatch
            }
            try Self.claim(link.event, in: &ids)
            parent = link.event
        }
        // Check the receipt for contradictions; none of its values select the target or effect.
        let errors = [firstError, laterError].compactMap { $0 }
        guard samples[0].code <= 60_000, samples[1].code <= 60_000,
              entryMS == Int(samples[1].code), Int(samples[2].code) + errors.count == 1,
              firstError == nil || (frame == nil && later == nil),
              laterError == nil || later == nil else { throw VideoError.invalidFlow }
    }

    func observations() throws -> [EffectObservation<String, VideoEffect>] {
        var observations: [EffectObservation<String, VideoEffect>] = []
        var previous = prior?.presentedTime ?? 0
        for (record, slot) in [(frame, "first"), (later, "later")] {
            guard let record else { continue }
            guard record.operation == operation, record.slot == slot,
                  let time = record.presentedTime, time.isFinite, time > previous,
                  let ms = record.positionMS, (0...60_000).contains(ms) else { throw VideoError.scopeMismatch }
            // Only the validated operation links this raw frame to the journal's attempt.
            observations.append(.init(scope: attempt, slot: record.slot == "first" ? .first : .later,
                                      value: VideoEffect(media: record.media, positionMS: ms)))
            previous = time
        }
        return observations
    }
}


/// Command and presentation remain independent. Local faults produce the same typed
/// projection as the live observer, without accepting a journal from the public client.
struct VideoCapture {
    typealias Reading = EffectObservation<String, VideoEffect>

    let request: VideoRequest
    let session, operation: String
    let calls: Int
    let source: PlaybackSource
    let decision, input: PlayPosition
    let receipt: PlaybackReceipt
    let effects: [Reading]

    static func live(_ request: VideoRequest, journal: VideoJournal) throws -> Self {
        guard let source = PlaybackSource(rawValue: journal.source) else { throw VideoError.invalidFlow }
        let effects = try journal.observations()
        // The journal validated cardinality, input at actual entry and the linked receipt.
        return Self(request: request, session: journal.session, operation: journal.operation, calls: journal.calls,
                    source: source, decision: journal.enabled ? .at(Int(journal.samples[0].code)) : .notSent,
                    input: journal.enabled ? .at(Int(journal.samples[1].code)) : .notSent,
                    receipt: journal.enabled ? .sent(journal.samples[2].code == 1) : .notSent, effects: effects)
    }

    static func local(_ request: VideoRequest, mode: PlaybackMode) -> Self {
        let operation = UUID().uuidString
        let session = UUID().uuidString
        func reading(_ slot: Reading.Slot, _ ms: Int, foreign: Bool = false) -> Reading {
            let actual = mode == .wrongVideo ? (request.media == "clip-a" ? "clip-b" : "clip-a") : request.media
            return Reading(scope: foreign ? "foreign" : request.attempt, slot: slot,
                           value: VideoEffect(media: actual, positionMS: ms))
        }
        guard request.enabled else {
            return Self(request: request, session: session, operation: operation, calls: 0,
                        source: .disabled, decision: .notSent, input: .notSent, receipt: .notSent,
                        effects: mode == .disabledWithReading ? [reading(.first, 0)] : [])
        }

        // Select and bind independently of the pre-launch expectation. The player
        // can recover only a known timestamp of this clip in this session.
        let saved = request.prior.flatMap { $0.media == request.media ? $0.positionMS : nil }
        let usePlayer = mode != .ignoreSession && saved != nil
        let decision = usePlayer ? (saved ?? request.apiMS) : request.apiMS
        let input = mode == .recover ? 0 : decision
        let start = mode == .recover ? (saved ?? input) : input
        let first = reading(.first, mode == .regression ? 0 : start + mode.shift, foreign: mode == .foreignFirst)
        let later = reading(.later, input, foreign: mode == .foreignLater)
        let effects: [Reading]
        switch mode {
        case .regression, .foreignLater: effects = [first, later]
        case .missing: effects = [later]
        case .duplicateFirst: effects = [first, first]
        case .reversed: effects = [later, first]
        default: effects = [first]
        }
        return Self(request: request, session: session, operation: operation, calls: 1,
                    source: usePlayer ? .player : .api, decision: .at(decision), input: .at(input),
                    receipt: .sent(mode != .falseReply), effects: effects)
    }
}

private extension PlaybackMode {
    var shift: Int {
        switch self {
        case .boundary: 500
        case .beyond: 501
        case .minusBoundary: -500
        case .minusBeyond: -501
        default: 0
        }
    }
}
