import Foundation

package struct DeliveryError: Error, CustomStringConvertible, Sendable {
    package let description: String
    package init(_ description: String) { self.description = description }
}

struct Policy: Codable {
    enum Exposure: String, Codable { case required, excluded }
    let id: String
    let exposure: Exposure
    let L5, L7, L8: String
    let toleranceMS: Int
}

struct Projection: Codable {
    struct Build: Codable {
        let source, build, configuration: String
        let flags: [String]
    }

    struct Activation: Codable {
        struct Release: Codable {
            let scope: Scope
            let at: Int64
            let transformation, installed: String
        }
        let scope: Scope
        let start: Int64
        let end: Int64?
        let release: Release
        let attempt: Attempt
        let run: Run?
    }
    let schemaVersion: Int
    let passportDigest, policyDigest: String
    let builds: [Build]
    let activations: [Activation]
}

/// An observation can satisfy its local check without extending the ordered chain.
package struct Report: Encodable {
    let environment: String
    let policyDigest, passportDigest: String
    let authority = "provider_reported"
    let admission = "not_evaluated"
    let productionCoverage = "not_evaluated"
    let tests = "not_evaluated"
    let activations: [Activation]

    struct Activation: Encodable {
        let scope: Scope
        let start: Int64
        let end: Int64?
        let transformation, installed: String
        let flags: [String]
        let attempt: Attempt
        let session, operation: String?
        let observations: [Observation]
        let criteria: [Criterion]
    }

    struct Criterion: Encodable {
        enum Availability: String, Encodable { case unknown, available, unavailable }

        let id: String
        let levels: [Finding]
        let matched: [String]
        let firstGap: String?
        let availability: Availability
        let outcome: Finding.State
    }

    struct Finding: Encodable {
        enum State: String, Encodable {
            case matched, unknown, violated, unavailable, inapplicable
            case pilotAnalogue = "pilot_analogue"
            case notEvaluated = "not_evaluated"
        }
        let level: String
        let state: State
    }
}
