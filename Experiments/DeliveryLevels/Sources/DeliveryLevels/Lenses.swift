import Foundation

/// Closed, read-only pilot view. Never encode a Scope, a Run or an Observation
/// here. Even errors from the underlying reader can contain restricted values.
package struct PlayerLenses: Encodable {
    let schema = "speclink.player.lenses.v1"
    let policy = "local-reviewer-v1"
    let workspace = "speclink"
    let node = "SPECLINK-SPEC-0052"
    let nodeDigest = "sha256:2368547b39286ebc76192e7eb1b3f82c74358ac145f50e72316cf6b8918033bb"
    let pointer = "/acceptance/0"
    let revision = "3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8"
    let passport = "fp.speclink.player.resume"
    let version = "0.1.1"
    let symbol = "Player.resume(run:present:)"
    let symbolDigest = "sha256:c757663863ddd0869237dbf990cf5694c54ba4a53a96340bce8844e86236876e"
    let binding = "resume-position"
    let boundary = "first"
    let toleranceMS = 500
    let environment = "isolated"
    let channel = "pilot"
    let authority = "provider_reported"
    let admission = "not_evaluated"
    let productionCoverage = "not_evaluated"
    let criterion = Delivery.position
    let unverified = [PlayerLenses.unobserved]
    let passportDigest = Delivery.reviewedPassport
    let source, projectionDigest, policyDigest, testDigest: String
    let activations: [Activation]

    struct Activation: Encodable {
        let id, configuration, build, installed: String
        let startMS: Int64
        let endMS: Int64?
        let enabled: Bool
        let verification: Verification
        let attempt, operation: String?
        let expectedMS: Int
        let decisionMS, inputMS, firstMS, laterMS: Int?
        let sameVideo: Bool?
        let availability: Report.Criterion.Availability
        let outcome: Report.Finding.State
        let firstGap: String?
        let levels: [Report.Finding.State]
        let quality: Quality
    }

    struct Verification: Encodable {
        enum Status: String, Encodable { case passed, uncollected }
        let test = "PlayerResume.verifyResumeArgument"
        let status: Status
        let inputMS: Int?
    }

    package static func read(projection: Data, passport: Data, policy: Data, arguments: Data) throws -> Self {
        let report = try Delivery.evaluate(projection: projection, passport: passport, policy: policy)
        let plan = [("releaseOnly", "A", true), ("A1", "A", true), ("B-off", "B", false),
                    ("B1", "B", true), ("A2", "A", true)]
        guard report.activations.count == plan.count, let initial = report.activations.first,
              report.policyDigest == "sha256:75c152daf8827a3539f865f406ad489a859349de6942a20aeaa042a7232f5e5c" else {
            throw DeliveryError("expected the five pilot activations and reviewed policy")
        }
        let digest = Delivery.digest(projection)
        let tests = try ArgumentChecks.verify(arguments, report: report, projectionDigest: digest)
        // M14 orders positive starts and checks each end against the next
        // start. Verify the entire relative range before exporting to JS.
        guard let last = report.activations.last, last.start - initial.start <= 9_007_199_254_740_991 else {
            throw DeliveryError("rollout offsets exceed the exact integer range")
        }
        let rows = try zip(report.activations, plan).enumerated().map { index, pair in
            let (row, (name, configuration, enabled)) = pair
            guard row.scope.configuration == configuration, row.scope.enabled == enabled,
                  (row.session == nil) == (index == 0), row.attempt.media == "clip-a", row.attempt.apiMS == 42_000,
                  row.criteria.map(\.id) == [Delivery.position, unobserved], let finding = row.criteria.first else {
                throw DeliveryError("restore the reviewed pilot shape")
            }
            func sample(_ kind: Observation.Kind) -> Observation? {
                row.observations.first { $0.kind == kind }
            }
            let started = row.observations.contains { event in
                switch event.kind {
                case .execution, .command, .enginePlaying, .engineFailed, .first, .later: true
                case .launch, .flag, .exposure: false
                }
            }
            let first = sample(.first)
            return Activation(
                id: name, configuration: configuration, build: row.scope.build, installed: row.installed,
                startMS: row.start - initial.start, endMS: row.end.map { $0 - initial.start }, enabled: enabled,
                verification: tests[row.scope.build] ?? .init(status: .uncollected, inputMS: nil),
                attempt: row.session == nil ? nil : "attempt-\(index + 1)",
                operation: started ? "op-\(index + 1)" : nil,
                expectedMS: row.attempt.apiMS, decisionMS: sample(.execution)?.positionMS,
                inputMS: sample(.command)?.positionMS, firstMS: first?.positionMS,
                laterMS: sample(.later)?.positionMS, sameVideo: first.map { $0.media == row.attempt.media },
                availability: finding.availability, outcome: finding.outcome, firstGap: finding.firstGap,
                levels: finding.levels.map(\.state), quality: Quality(scope: row.scope)
            )
        }
        return Self(source: initial.scope.source, projectionDigest: digest, policyDigest: report.policyDigest,
                    testDigest: Delivery.digest(arguments), activations: rows)
    }

    private static let unobserved = "player.resume.handles-expired-token"
}
