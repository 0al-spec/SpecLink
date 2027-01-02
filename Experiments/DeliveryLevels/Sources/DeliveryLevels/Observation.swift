/// The activation identifies this installation interval. The rollout identifies
/// its audience selection. Reinstalling the same bytes still needs a new activation.
package struct Scope: Codable, Equatable, Sendable {
    package let environment, channel, activation, feature, version: String
    package let source, build, configuration, audience, flag, rollout: String
    package let enabled: Bool
}

package struct Attempt: Codable, Equatable, Sendable {
    package let scope: Scope
    package let media: String
    package let apiMS: Int
    package let mode: String
}

package struct Run: Codable, Sendable {
    package let scope: Scope
    package let session, operation: String
    package let observations: [Observation]

    package init(scope: Scope, session: String, operation: String, observations: [Observation]) {
        self.scope = scope
        self.session = session
        self.operation = operation
        self.observations = observations
    }
}

/// Approved local witnesses, in capture order. Times are Unix milliseconds.
package struct Observation: Codable, Sendable {
    /// Declaration order is the causal order of captured witnesses. Engine states are alternatives.
    package enum Kind: String, Codable, Sendable, CaseIterable {
        case launch, flag, exposure, execution, command, enginePlaying, engineFailed, first, later
    }

    package let scope: Scope
    package let operation: String
    package let at: Int64
    package let kind: Kind
    package let media: String?
    package let positionMS: Int?
    package let marker: String?
    package let presentedTime: Double?

    package init(scope: Scope, operation: String, at: Int64, kind: Kind,
                media: String? = nil, positionMS: Int? = nil, marker: String? = nil, presentedTime: Double? = nil) {
        self.scope = scope
        self.operation = operation
        self.at = at
        self.kind = kind
        self.media = media
        self.positionMS = positionMS
        self.marker = marker
        self.presentedTime = presentedTime
    }
}
