import CatalogModel
import Foundation

/// One projected value at each of the three call boundaries. Trusted Swift
/// code chooses the fields, comparison and display vocabulary. The caller's
/// independently pinned request supplies the expected values.
public struct LocalUseProfile {
    public struct Field {
        let element, name: String
        let display: Set<String>
        let equal: (String, String) -> Bool

        public init(element: String, name: String, display: Set<String> = [],
                    equal: @escaping (_ expected: String, _ observed: String) -> Bool = (==)) {
            self.element = element
            self.name = name
            self.display = display
            self.equal = equal
        }

        func compare(_ entry: DecisionTrace.Entry, _ boundary: UseBoundary, to expected: String) -> UseComparison {
            var result = UseComparison(entry, boundary)
            guard let actual = result.attributes[name] else {
                result.record(.missingField, name)
                return result
            }
            if !equal(expected, actual) {
                result.record(.mismatch, name, expected: display.contains(expected) ? expected : nil,
                              observed: display.contains(actual) ? actual : nil)
            } else if display.contains(actual) {
                result.matches.append(.init(boundary: boundary, sequence: entry.identity.sequence,
                                            field: name, value: actual))
            }
            return result
        }
    }

    let name: String
    let decision, consumer, output: Field
    let links: DecisionUsePlan.Links

    public init(name: String, decision: Field, consumer: Field, output: Field,
                inputLink: String = "decision_event_id", outputLink: String = "consumer_event_id") {
        self.name = name
        self.decision = decision
        self.consumer = consumer
        self.output = output
        links = .init(input: inputLink, output: outputLink)
    }
}

extension UseVerifier {
    /// A local criterion with a trusted custom projection. Requires a
    /// versioned profile distinct from the two built-in profiles.
    public static func local(profile: LocalUseProfile, passport: Data, usePlan: Data,
                             request: Data, observations: () throws -> [Data]) throws -> UseReport {
        let config = try CheckedJSON.decode(LocalRequest.self, from: request)
        let fields = [profile.decision, profile.consumer, profile.output]
        try config.validate(profile, fields: fields)
        let resolved = try LocalUsePlan(passport: passport, plan: usePlan, digest: config.usePlanDigest,
                                        binding: config.binding, criterion: config.criterion,
                                        revision: config.revision, roles: fields.map {
                                            .init(element: $0.element, fields: [$0.name])
                                        }, links: profile.links)
        let context = UseContext(plan: resolved.plan, planDigest: config.usePlanDigest,
                                 requestDigest: Catalog.sha256(request), passport: resolved.passport,
                                 operationID: config.operationID, artifactDigest: config.artifactDigest,
                                 revision: config.revision, delivery: config.delivery, contract: nil,
                                 sources: resolved.sources)
        return try replay(context: context, profile: profile.name, passport: passport, plan: resolved.plan,
                          links: profile.links, observations: observations) { journal in
            let expected = config.expected
            let checks = [
                journal.decision.map { profile.decision.compare($0, .decision, to: expected.decision) },
                journal.input.map { profile.consumer.compare($0, .consumerInput, to: expected.consumer) },
                journal.output.map { profile.output.compare($0, .output, to: expected.output) }
            ].compactMap { $0 }
            return journal.report(context, adding: checks.flatMap(\.findings), matches: checks.flatMap(\.matches))
        }
    }
}

private struct LocalRequest: Decodable {
    struct Values: Decodable {
        let decision, consumer, output: String
    }
    let operationID, artifactDigest, revision, binding, criterion, usePlanDigest: String
    let delivery: DecisionDelivery
    let expected: Values

    func validate(_ profile: LocalUseProfile, fields: [LocalUseProfile.Field]) throws {
        let reserved = ["trace_sequence", profile.links.input, profile.links.output]
        let required = [operationID, revision, binding, criterion, delivery.environment, delivery.platform]
        guard profile.name.range(of: #"^[a-z][a-z0-9_]*_v[1-9][0-9]*$"#, options: .regularExpression) != nil,
              !["supervisor_prompt_v1", "first_available_v1"].contains(profile.name),
              Catalog.isSHA256(artifactDigest), Set(reserved).count == 3,
              (required + reserved).allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              fields.allSatisfy({ !reserved.contains($0.name) && !$0.name.isEmpty }) else {
            throw Catalog.Problem("Invalid local comparison or use request")
        }
    }
}
