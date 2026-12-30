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
    let samples: [Link]
    let calls: Int
    let handoff, firstError, laterError: String?
    let entryMS: Int?
    let prior, frame, later: Frame?
    let attempt: String
    let enabled: Bool

    init(_ bytes: Data, for request: VideoRequest) throws {
        let decoder = JSONDecoder()
        // Compare the original request projection, including mode and prior;
        // the projection never supplies the previously fixed target.
        let echoed = try decoder.decode(VideoRequest.self, from: bytes)
        guard echoed == request else { throw VideoError.scopeMismatch }
        self = try decoder.decode(Self.self, from: bytes)
        var ids = Set<UUID>()
        for id in [request.run, request.activation, attempt, session, operation] {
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
        guard entryMS == Int(samples[1].code), Int(samples[2].code) + errors.count == 1,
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
                  let ms = record.positionMS else { throw VideoError.scopeMismatch }
            // Only the validated operation links this raw frame to the journal's attempt.
            observations.append(.init(scope: attempt, slot: record.slot == "first" ? .first : .later,
                                      value: VideoEffect(media: record.media, positionMS: ms)))
            previous = time
        }
        return observations
    }
}
