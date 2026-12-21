import CatalogModel
import Foundation

public struct UseSource: Encodable, Equatable, Sendable {
    public enum Resolution: String, Encodable, Sendable {
        case notRequested = "not_requested", unsupportedLanguage = "unsupported_language"
    }
    public let element, language: String
    public let resolution: Resolution
    init(element: String, language: String) {
        self.element = element
        self.language = language
        resolution = language == "swift" ? .notRequested : .unsupportedLanguage
    }
}

/// Original inputs to one local check. Delivery and passport identity are
/// supplied by the host even if no matching event arrives.
public struct UseContext: Encodable, Equatable, Sendable {
    public let profile, scope, criterion, binding: String
    public let planDigest, requestDigest: String
    public let passport: Catalog.Passport
    public let operationID, artifactDigest, revision: String
    public let delivery: DecisionDelivery
    public let contract: Catalog.Contract?
    public let sources: [UseSource]
    public let expectationDigest: String?

    init(plan: DecisionUsePlan, planDigest: String, requestDigest: String, passport: Catalog.Passport,
         operationID: String, artifactDigest: String, revision: String, delivery: DecisionDelivery,
         contract: Catalog.Contract?, sources: [UseSource], expectationDigest: String? = nil) {
        profile = plan.profile
        scope = plan.scope
        criterion = plan.criterion_id
        binding = plan.binding_id
        self.planDigest = planDigest
        self.requestDigest = requestDigest
        self.passport = passport
        self.operationID = operationID
        self.artifactDigest = artifactDigest
        self.revision = revision
        self.delivery = delivery
        self.contract = contract
        self.sources = sources
        self.expectationDigest = expectationDigest
    }
}

public enum UseBoundary: String, Encodable, Equatable, Sendable {
    case plan, attempt, decision, consumerInput = "consumer_input", output
}

public struct UseFinding: Encodable, Equatable, Sendable {
    /// A finding's stable identity and its effect on a report.
    public struct Reason: Encodable, Hashable, Sendable {
        /// The identifier encoded in the report.
        public let rawValue: String
        private let contribution: UseReport.Status

        private init(_ name: String, _ contribution: UseReport.Status) {
            self.rawValue = name
            self.contribution = contribution
        }

        /// A required observation is absent.
        public static let missingEvent = Self("missing_event", .missingEvidence)
        /// A required attribute is absent.
        public static let missingField = Self("missing_field", .missingEvidence)
        /// A required side file is absent.
        public static let missingFile = Self("missing_file", .missingEvidence)
        /// An observed value contradicts the expectation.
        public static let mismatch = Self("mismatch", .inconsistent)
        /// A supplied value falls outside its allowed vocabulary.
        public static let invalidValue = Self("invalid_value", .inconsistent)
        /// An event refers to the wrong predecessor.
        public static let brokenLink = Self("broken_link", .inconsistent)
        /// Output escaped despite a recorded refusal.
        public static let leakedOutput = Self("leaked_output", .inconsistent)
        /// A changed state led to a corroborated refusal.
        public static let staleRefusal = Self("stale_refusal", .stale)
        /// The verifier cannot evaluate this profile.
        public static let unsupportedProfile = Self("unsupported_profile", .unsupported)

        /// Preserves the stronger outcome when combining findings.
        func applying(to status: UseReport.Status) -> UseReport.Status {
            status.including(contribution)
        }

        /// Encodes the original string identifier without the internal policy.
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    public let boundary: UseBoundary
    public let sequence: Int?
    public let reason: Reason
    public let field, expected, observed: String?

    init(_ boundary: UseBoundary, _ sequence: Int?, _ reason: Reason, field: String? = nil,
         expected: String? = nil, observed: String? = nil) {
        self.boundary = boundary
        self.sequence = sequence
        self.reason = reason
        self.field = field
        self.expected = expected
        self.observed = observed
    }
}

/// A positive comparison, limited to the profile's display vocabulary.
public struct UseMatch: Encodable, Equatable, Sendable {
    public let boundary: UseBoundary
    public let sequence: Int
    public let field, value: String
}

/// Only the content identity of a retained side file is exposed.
public struct UseArtifact: Encodable, Equatable, Sendable {
    public let name, digest: String
    public let byteCount: Int

    init(_ name: String, _ data: Data) {
        self.name = name
        digest = Catalog.sha256(data)
        byteCount = data.count
    }
}

/// Evidence of one provider's account of an operation. Admission is separate.
public struct UseReport: Encodable, Equatable, Sendable {
    public let schemaVersion = 1
    public let mode = "provider_reported"
    public let admission = "not_evaluated"
    public let context: UseContext
    public let status: Status
    public let events: [DecisionEvent]
    public let lastObserved: UseBoundary?
    public let findings: [UseFinding]
    public let matches: [UseMatch]
    public let artifacts: [UseArtifact]

    init(context: UseContext, events: [DecisionEvent], lastObserved: UseBoundary?,
         findings: [UseFinding], matches: [UseMatch] = [], artifacts: [UseArtifact] = []) {
        self.context = context
        self.events = events
        self.artifacts = artifacts
        self.lastObserved = lastObserved
        self.matches = matches.sorted { $0.sequence < $1.sequence }
        // A later contradiction can outrank an earlier gap. Neither erases the other.
        self.findings = findings.sorted { ($0.sequence ?? 0) < ($1.sequence ?? 0) }
        status = findings.reduce(Status.consistent) { $1.reason.applying(to: $0) }
    }

    static func unsupported(_ context: UseContext) -> Self {
        .init(context: context, events: [], lastObserved: nil,
              findings: [.init(.plan, nil, .unsupportedProfile, field: "profile")])
    }
}
