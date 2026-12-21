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
    public enum Reason: String, Encodable, Sendable {
        case missingEvent = "missing_event", missingField = "missing_field", missingFile = "missing_file"
        case mismatch, invalidValue = "invalid_value", brokenLink = "broken_link", leakedOutput = "leaked_output"
        case staleRefusal = "stale_refusal", unsupportedProfile = "unsupported_profile"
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

    fileprivate var verdict: UseReport.Status {
        switch reason {
        case .mismatch, .invalidValue, .brokenLink, .leakedOutput: .inconsistent
        case .missingEvent, .missingField, .missingFile: .missingEvidence
        case .staleRefusal: .stale
        case .unsupportedProfile: .unsupported
        }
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
    public enum Status: String, Encodable, Sendable {
        case consistent, inconsistent, stale, unsupported, missingEvidence = "missing_evidence"
    }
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
        status = [Status.inconsistent, .missingEvidence, .unsupported, .stale].first { verdict in
            findings.contains { $0.verdict == verdict }
        } ?? .consistent
    }

    static func unsupported(_ context: UseContext) -> Self {
        .init(context: context, events: [], lastObserved: nil,
              findings: [.init(.plan, nil, .unsupportedProfile, field: "profile")])
    }
}
