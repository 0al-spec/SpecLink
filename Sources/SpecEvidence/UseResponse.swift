/// Application behavior for each possible result of a use check.
///
/// The verifier chooses one method. The application owns the consequence.
/// Every method receives the complete report, including lower-priority findings.
public protocol UseResponse {
    /// The value produced by the selected response, including Void for side effects.
    associatedtype Result

    /// Responds to agreement within the observed scope. Admission is still separate.
    func consistent(_ report: UseReport) -> Result
    /// Responds to a contradiction, even when some observations are missing.
    func inconsistent(_ report: UseReport) -> Result
    /// Responds to an incomplete record.
    func missingEvidence(_ report: UseReport) -> Result
    /// Responds to a corroborated refusal following a state change.
    func stale(_ report: UseReport) -> Result
    /// Responds to an unsupported profile.
    func unsupported(_ report: UseReport) -> Result
}

extension UseReport {
    /// Runs exactly one application response for this report.
    public func respond<R: UseResponse>(using response: R) -> R.Result {
        status.outcome.respond(to: self, using: response)
    }

    /// The outcome selected by the verifier. Encoded as a single stable string.
    public struct Status: Encodable, Hashable, Sendable {
        fileprivate let outcome: any Outcome

        private init(_ outcome: any Outcome) { self.outcome = outcome }

        /// All observed checks agree.
        public static let consistent = Self(Agreement())
        /// At least one observation contradicts its expectation.
        public static let inconsistent = Self(Contradiction())
        /// An observation required to establish the result is absent.
        public static let missingEvidence = Self(Gap())
        /// The observed refusal matches the changed state.
        public static let stale = Self(Refusal())
        /// The verifier cannot evaluate the selected profile.
        public static let unsupported = Self(UnsupportedProfile())

        /// The stable identifier in report JSON.
        public var rawValue: String { outcome.name }

        /// Encodes the existing report field without an object wrapper.
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }

        /// Compares the identities of two outcomes.
        public static func == (lhs: Self, rhs: Self) -> Bool { lhs.rawValue == rhs.rawValue }

        /// Hashes the outcome identity.
        public func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }

        func including(_ other: Self) -> Self {
            outcome.priority >= other.outcome.priority ? self : other
        }
    }
}

private protocol Outcome: Sendable {
    var name: String { get }
    var priority: Int { get }
    func respond<R: UseResponse>(to report: UseReport, using response: R) -> R.Result
}

private struct Agreement: Outcome {
    let name = "consistent"
    let priority = 0
    func respond<R: UseResponse>(to report: UseReport, using response: R) -> R.Result {
        response.consistent(report)
    }
}

private struct Refusal: Outcome {
    let name = "stale"
    let priority = 1
    func respond<R: UseResponse>(to report: UseReport, using response: R) -> R.Result {
        response.stale(report)
    }
}

private struct UnsupportedProfile: Outcome {
    let name = "unsupported"
    let priority = 2
    func respond<R: UseResponse>(to report: UseReport, using response: R) -> R.Result {
        response.unsupported(report)
    }
}

private struct Gap: Outcome {
    let name = "missing_evidence"
    let priority = 3
    func respond<R: UseResponse>(to report: UseReport, using response: R) -> R.Result {
        response.missingEvidence(report)
    }
}

private struct Contradiction: Outcome {
    let name = "inconsistent"
    let priority = 4
    func respond<R: UseResponse>(to report: UseReport, using response: R) -> R.Result {
        response.inconsistent(report)
    }
}
