import Foundation

/// Read only the approved projection. No code here installs a build or invokes a player.
package enum Delivery {
    static let reviewedPassport = "sha256:429a0c4c6541c45b2068104976ea39acd244035bedd4d909660bf7e0573ea289"
    static let position = "player.resume.preserves-position"

    package static func evaluate(projection: Data, passport: Data, policy: Data) throws -> Report {
        let ids = try inventory(passport)
        let rules = try read(Policy.self, from: policy)
        let history = try read(Projection.self, from: projection)
        guard rules.id == "speclink.m14.player.v1", rules.L5 == "exposure",
              rules.L7 == "enginePlaying", rules.L8 == "first", rules.toleranceMS == 500,
              history.schemaVersion == 1, history.policyDigest == digest(policy),
              history.passportDigest == reviewedPassport else {
            throw DeliveryError("restore the pinned M14 policy and projection inputs")
        }
        let rows = try history.validatedActivations().map { activation, build in
            let observations = activation.run?.observations ?? []
            return Report.Activation(
                scope: activation.scope, start: activation.start, end: activation.end,
                transformation: activation.release.transformation, installed: activation.release.installed,
                flags: build.flags, attempt: activation.attempt,
                session: activation.run?.session, operation: activation.run?.operation, observations: observations,
                criteria: ids.map { criterion($0, attempt: activation.attempt, observations: observations, policy: rules) }
            )
        }
        return Report(environment: "isolated", policyDigest: history.policyDigest,
                      passportDigest: history.passportDigest, activations: rows)
    }

    /// Each run starts with an empty player session. The API target was fixed
    /// before the invocation. Neither the command nor the later frame selects it.
    static func criterion(_ id: String, attempt: Attempt, observations: [Observation], policy: Policy) -> Report.Criterion {
        typealias State = Report.Finding.State
        var states: [State] = [.matched] + Array(repeating: .unknown, count: 8)
        var availability: Report.Criterion.Availability = .unknown
        var outcome: State = .notEvaluated
        if id == position {
            let kinds = Set(observations.map(\.kind))
            states[1] = .matched
            states[2] = .matched
            states[3] = .pilotAnalogue
            if kinds.contains(.launch) { states[4] = .pilotAnalogue }
            if kinds.contains(.flag) && !attempt.scope.enabled {
                availability = .unavailable
                states[5] = policy.exposure == .excluded ? .inapplicable : .unavailable
                for index in 6...8 { states[index] = .notEvaluated }
            } else {
                if kinds.contains(.exposure) { availability = .available }
                if policy.exposure == .excluded { states[5] = .inapplicable }
                else if kinds.contains(.exposure) { states[5] = .matched }
                if kinds.contains(.execution) && kinds.contains(.command) { states[6] = .matched }
                if kinds.contains(.enginePlaying) { states[7] = .matched }
                if kinds.contains(.engineFailed) { states[7] = .violated }
                if let frame = observations.first(where: { $0.kind == .first }), let position = frame.positionMS {
                    let met = frame.media == attempt.media && abs(position - attempt.apiMS) <= policy.toleranceMS
                    states[8] = met ? .matched : .violated
                }
                outcome = states[8]
            }
        }

        let levels = states.enumerated().map { Report.Finding(level: "L\($0.offset)", state: $0.element) }
        var matched = [String]()
        var firstGap: String?
        for finding in levels where finding.state != .inapplicable {
            guard finding.state == .matched || finding.state == .pilotAnalogue else {
                firstGap = finding.level
                break
            }
            matched.append(finding.level)
        }
        return Report.Criterion(id: id, levels: levels, matched: matched, firstGap: firstGap,
                                availability: availability, outcome: outcome)
    }
}
