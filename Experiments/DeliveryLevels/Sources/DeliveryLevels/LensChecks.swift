import Foundation

/// Recheck the two direct argument probes. A runtime command, an enclosing
/// status or a test from a different build is not a substitute.
struct ArgumentChecks: Codable {
    struct Capture: Codable {
        struct Trial: Codable {
            let session, operation, media, source: String
            let apiMS, calls, inputMS: Int
        }
        let source, configuration, build, status: String
        let flags: [String]
        let normal, control: Trial
    }
    let schemaVersion: Int
    let projectionDigest, passportDigest, criterion, test: String
    let captures: [Capture]

    static func verify(_ data: Data, report: Report, projectionDigest: String) throws -> [String: PlayerLenses.Verification] {
        let checks = try Delivery.read(Self.self, from: data)
        let canonical = JSONEncoder()
        canonical.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard checks.schemaVersion == 1, checks.projectionDigest == projectionDigest,
              checks.passportDigest == report.passportDigest, checks.criterion == Delivery.position,
              checks.test == "PlayerResume.verifyResumeArgument", checks.captures.count == 2,
              try canonical.encode(checks) + Data([10]) == data else {
            throw DeliveryError("expected the reviewed argument check for this projection")
        }
        var claimed = Set(report.activations.flatMap { row in
            [row.scope.activation, row.scope.rollout, row.operation, row.session].compactMap { $0?.lowercased() }
        })
        var verified = [String: PlayerLenses.Verification]()
        for (config, capture) in zip(["A", "B"], checks.captures) {
            guard let row = report.activations.first(where: { $0.scope.configuration == config }),
                  capture.configuration == config, capture.build == row.scope.build, capture.source == row.scope.source,
                  capture.flags == row.flags, capture.status == "passed" else {
                throw DeliveryError("foreign argument check")
            }
            for (trial, input) in [(capture.normal, 42_000), (capture.control, 0)] {
                guard trial.source == "api", trial.media == "clip-a", trial.calls == 1,
                      trial.apiMS == 42_000, trial.inputMS == input else {
                    throw DeliveryError("unexpected argument or substitution control")
                }
                for token in [trial.session, trial.operation] {
                    guard let id = UUID(uuidString: token), id.uuid.6 >> 4 == 4, id.uuid.8 >> 6 == 2,
                          id.uuidString.lowercased() == token.lowercased(), claimed.insert(token.lowercased()).inserted else {
                        throw DeliveryError("expected distinct test identities")
                    }
                }
            }
            verified[row.scope.build] = .init(status: .passed, inputMS: capture.normal.inputMS)
        }
        return verified
    }
}

extension PlayerLenses {
    /// Only a test fixture supplies a sample. The live reader has no SIB collector.
    struct Quality: Encodable {
        struct Sample {
            let source, build, configuration: String
            let complete: Bool
            let value: UInt
        }
        let metric = "sib"
        let state: String
        let incompatible: Bool?
        let value: UInt?
        let unit, scope, coverage, collector: String?

        init(scope selected: Scope, sample: Sample? = nil) {
            let usable = sample.map {
                $0.source == selected.source && $0.build == selected.build &&
                $0.configuration == selected.configuration && $0.complete
            } == true
            state = usable ? "measured" : "uncollected"
            incompatible = !usable && sample != nil ? true : nil
            value = usable ? sample?.value : nil
            unit = usable ? "count" : nil
            scope = usable ? "Player.resume" : nil
            coverage = usable ? "complete" : nil
            collector = usable ? "pilot_fixture" : nil
        }
    }
}
