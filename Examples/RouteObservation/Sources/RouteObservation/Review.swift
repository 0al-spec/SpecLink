import CatalogModel
import Foundation
import SpecEvidence
import SpecLink

struct Review {
    let catalog: Catalog
    let passport, plan: Data
    let artifact: String
    let operation = UUID()
    let delivery = ["environment": "local", "platform": "swift-client"]

    init(directory: URL, artifact: String) throws {
        catalog = try Catalog.read(Data(contentsOf: directory.appendingPathComponent("Catalog.json")))
        passport = try Data(contentsOf: directory.appendingPathComponent("passport.json"))
        plan = try Data(contentsOf: directory.appendingPathComponent("plan.json"))
        self.artifact = artifact
        precondition(catalog.digest == RouteSpec.decisionRole.catalogDigest)
    }

    // The reviewer expects agreement independently of what the adapter observed.
    func report(_ samples: [DecisionSample], expected: Route, path: Path) throws -> UseReport {
        let display: Set<String> = ["coast", "valley"]
        let profile = LocalUseProfile(name: "route_observation_v1",
            decision: .init(element: "choose", name: "chosen_route", display: display),
            consumer: .init(element: "receive", name: "received_route", display: display),
            output: .init(element: "render", name: "returned_route", display: display))
        let request: [String: Any] = [
            "operationID": operation.uuidString, "artifactDigest": artifact,
            "revision": catalog.sites[0].anchor.revision, "delivery": delivery,
            "binding": "route-binding", "criterion": "route-selection", "usePlanDigest": Catalog.sha256(plan),
            "expected": ["decision": expected.text, "consumer": expected.text, "output": expected.text]
        ]
        return try UseVerifier.local(profile: profile, passport: passport, usePlan: plan,
                                     request: JSONSerialization.data(withJSONObject: request, options: .sortedKeys)) {
            try samples.map { try envelope($0, path: path) }
        }
    }

    private func envelope(_ sample: DecisionSample, path: Path) throws -> Data {
        let row: RouteSpecFlow.Fields
        switch path {
        case .explicit:
            row = explicitFields(for: sample)
        case let .generated(adapter):
            row = adapter.fields(for: sample)
            // Compare references before serializing. The generated row supplies the actual envelope.
            let control = explicitFields(for: sample)
            precondition(row.element == control.element && row.probe == control.probe && row.field == control.field)
            precondition(row.sequence == control.sequence && row.links == control.links)
            precondition(row.operationID == control.operationID && row.callID == control.callID && row.eventID == control.eventID)
        }
        precondition(row.operationID == operation)
        guard let route = Route(rawValue: sample.code) else { preconditionFailure("Unknown route code") }
        var attributes = row.links
        attributes["trace_sequence"] = String(row.sequence)
        attributes[row.field] = route.text
        let identity = catalog.passport
        let envelope: [String: Any] = [
            "artifact_kind": "feature_observation", "schema_version": 1,
            "event_name": "fp.feature.code_path.executed", "implementation_element_id": row.element,
            "feature_passport": ["passport_id": identity.id, "feature_id": identity.feature,
                "version": identity.version, "digest": identity.digest, "probe_id": row.probe],
            "delivery": delivery.merging(["git_sha": catalog.sites[0].anchor.revision,
                                         "artifact_digest": artifact]) { _, value in value },
            "runtime": ["operation_id": row.operationID.uuidString,
                "invocation_id": "\(row.callID.uuidString)-\(row.sequence)"],
            "integrity": ["event_id": row.eventID, "idempotency_key": row.eventID],
            "observation": ["occurred_at": Date().ISO8601Format(), "result": "success", "attributes": attributes]
        ]
        return try JSONSerialization.data(withJSONObject: envelope, options: .sortedKeys)
    }

    private func explicitFields(for sample: DecisionSample) -> RouteSpecFlow.Fields {
        func row<Stage>(_ reference: DecisionReference<Stage>, _ role: SpecRole<Stage>,
                        _ sequence: Int, links: [String: String] = [:]) -> RouteSpecFlow.Fields {
            (role.elementID, role.probeID, role.field, sequence, links,
             role.eventID(for: reference), reference.operationID, reference.callID)
        }
        switch sample.point.link {
        case let .decision(reference):
            return row(reference, RouteSpec.decisionRole, 1)
        case let .input(reference, after: previous):
            return row(reference, RouteSpec.consumerRole, 2,
                            links: ["decision_event_id": RouteSpec.decisionRole.eventID(for: previous)])
        case let .output(reference, after: previous):
            return row(reference, RouteSpec.outputRole, 3,
                            links: ["consumer_event_id": RouteSpec.consumerRole.eventID(for: previous)])
        }
    }
}
