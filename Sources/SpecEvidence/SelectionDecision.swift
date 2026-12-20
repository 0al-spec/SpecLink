import CatalogModel
import FeaturePassport
import Foundation

/// A local correlation of an existing provider event. The catalog is computed by the reader.
public struct SelectionDecision: Encodable, Equatable, Sendable {
    public let identity: ReportIdentity
    public let criterion, element, probe: String
    public let operationID, artifactDigest, invocationID, eventID, observationDigest: String
    public let ruleID, ruleMatch, decision, result, verdict: String
    public let mode = "provider_reported"
    public let admission = "not_evaluated"

    public static func read(workspace: URL, passport: Data, mapping: Data, request: Data,
                            observations: [Data]) throws -> Self {
        try DecisionOperation(workspace: workspace, passport: passport, mapping: mapping,
                              request: request, observations: observations).decision()
    }
}

struct ObservedEvent {
    let packet: RuntimeObservation
    let digest: String
    let verdict: RuntimeEvaluation.Verdict

    func checkSource(contract: Catalog.Contract, anchor: Catalog.Anchor) throws {
        let fields = packet.observation.attributes
        for (key, expected) in [
            ("contract_ref_id", contract.reference), ("spec_id", contract.node), ("scenario_id", contract.scenario),
            ("spec_digest", contract.revision), ("spec_review_state", "reviewed"),
            ("source_repository", anchor.repository), ("source_revision", anchor.revision),
            ("source_path", anchor.path), ("source_symbol", anchor.symbol)
        ] where fields[key] != expected {
            throw Catalog.Problem("Missing or mismatched \(key) for \(packet.featurePassport.probeID)")
        }
    }
}

/// Both readers validate the same original envelopes before interpreting their roles.
struct DecisionOperation {
    let catalog: Catalog
    let events: [ObservedEvent]
    private let expected: Expectation

    init(workspace: URL, passport: Data, mapping: Data, request: Data, observations: [Data]) throws {
        let expected = try CheckedJSON.decode(Expectation.self, from: request)
        try expected.validate()
        let catalog = try Catalog.read(CatalogProjection.generate(
            workspace: workspace, passport: passport, mapping: mapping
        ))
        self.catalog = catalog
        self.expected = expected
        let evaluator = RuntimeObservationEvaluator()
        events = try observations.map { bytes in
            let packet = try CheckedJSON.decode(RuntimeObservation.self, from: bytes)
            let evaluation = try evaluator.evaluate(passportData: passport, passportDigest: catalog.passport.digest,
                                                    observationData: bytes)
            guard evaluation.matched, evaluation.verdict == .matchedUntrusted else {
                throw Catalog.Problem(evaluation.issues.first?.message ?? "Unmatched passport observation")
            }
            try expected.check(packet, revision: catalog.sites[0].anchor.revision)
            return ObservedEvent(packet: packet, digest: Catalog.sha256(bytes), verdict: evaluation.verdict)
        }
    }

    func decision() throws -> SelectionDecision {
        let site = catalog.sites[0]
        var selected: SelectionDecision?
        for event in events {
            let packet = event.packet
            guard packet.featurePassport.probeID == site.probe else { continue }
            guard packet.implementationElementID == site.element else {
                throw Catalog.Problem("Expected implementation_element_id \(site.element) for \(site.probe)")
            }
            guard selected == nil else { throw Catalog.Problem("Multiple observations for \(site.probe)") }
            try event.checkSource(contract: catalog.contract, anchor: site.anchor)
            selected = try expected.report(packet, catalog: catalog, digest: event.digest, verdict: event.verdict)
        }
        guard let selected else { throw Catalog.Problem("Missing observation for \(site.probe)") }
        return selected
    }
}

private struct Expectation: Decodable {
    let operationID, artifactDigest, ruleID: String

    func validate() throws {
        guard present(operationID), present(ruleID), Catalog.isSHA256(artifactDigest) else {
            throw Catalog.Problem("Expected operationID, ruleID and a SHA-256 artifactDigest")
        }
    }

    func check(_ event: RuntimeObservation, revision: String) throws {
        guard event.runtime?.operationID == operationID else { throw Catalog.Problem("operation_id mismatch") }
        guard event.delivery.artifactDigest == artifactDigest else { throw Catalog.Problem("artifact_digest mismatch") }
        guard event.delivery.gitSHA == revision else { throw Catalog.Problem("git_sha mismatch") }
    }

    func report(_ event: RuntimeObservation, catalog: Catalog, digest: String,
                verdict: RuntimeEvaluation.Verdict) throws -> SelectionDecision {
        let site = catalog.sites[0]
        let outcome = event.observation
        let fields = outcome.attributes
        guard let invocation = event.runtime?.invocationID, present(invocation), present(event.integrity.eventID) else {
            throw Catalog.Problem("Missing invocation_id or event_id")
        }
        guard outcome.result == .success else { throw Catalog.Problem("Expected successful rule evaluation") }
        guard fields["rule_id"] == ruleID else {
            throw Catalog.Problem("Missing or mismatched rule_id for \(site.probe)")
        }
        guard let match = fields["rule_match"], match == "matched" || match == "no_match" else {
            throw Catalog.Problem("Expected rule_match of matched or no_match")
        }
        guard let decision = fields["selection_decision"], present(decision) else {
            throw Catalog.Problem("Missing selection_decision for \(site.probe)")
        }
        return SelectionDecision(
            identity: ReportIdentity(catalog), criterion: site.criteria[0], element: site.element, probe: site.probe,
            operationID: operationID, artifactDigest: artifactDigest, invocationID: invocation,
            eventID: event.integrity.eventID, observationDigest: digest, ruleID: ruleID, ruleMatch: match,
            decision: decision, result: outcome.result.rawValue, verdict: verdict.rawValue
        )
    }

    private func present(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
