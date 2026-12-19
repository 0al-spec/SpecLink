import Foundation
import CatalogModel
import FeaturePassport

/// A single host-side use of the real FeaturePassport library. Only the local route demo.
public enum PassportCheck {
    public static func validate(report: LocalReport, catalog: Catalog, passport: Data) throws
        -> (observation: Data, evaluation: RuntimeEvaluation) {
        let site = catalog.sites[0]
        let source = try PassportBinding(passport, element: site.element, criterion: site.criteria[0])
        try source.check(catalog)
        try validateSourceLinks(report.links, catalog: catalog)
        let digest = source.passport.digest
        let feature = source.passport.feature
        let id = source.passport.id
        let version = source.passport.version
        guard report.mode == "local_pinned", report.admission == "not_evaluated",
              report.identity == ReportIdentity(catalog), report.node == source.contract.node,
              report.entries.count == 1, let hit = report.entries.first,
              hit.site == site.code, hit.reference == "\(catalog.namespace).\(site.name)",
              report.links.filter({ $0.kind == "scope" && $0.reference == hit.reference &&
                  $0.code == site.code && $0.source == hit.source }).count == 1,
              site.element == hit.element, site.probe == hit.probe, site.criteria == hit.criteria,
              let eventID = hit.event, !eventID.isEmpty, let time = hit.timeMS else {
            throw Catalog.Problem("Expected one timestamped hit and the pinned local passport")
        }
        #if os(Linux)
        let platform = "linux"
        #elseif os(macOS)
        let platform = "macos"
        #else
        let platform = "local-host"
        #endif
        let date = Date(timeIntervalSince1970: Double(time) / 1_000)
        let object: [String: Any] = [
            "artifact_kind": "feature_observation", "schema_version": 1,
            "event_name": "fp.feature.code_path.executed",
            "feature_passport": [
                "feature_id": feature, "passport_id": id, "version": version,
                "digest": digest, "probe_id": hit.probe
            ],
            "implementation_element_id": hit.element,
            "delivery": ["environment": "local", "platform": platform],
            "runtime": ["operation_id": String(hit.operation), "invocation_id": eventID],
            "observation": [
                "occurred_at": ISO8601DateFormatter().string(from: date),
                "result": "neutral", "attributes": [String: String]()
            ] as [String: Any],
            "integrity": ["event_id": eventID, "idempotency_key": eventID]
        ]
        let bytes = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        let evaluation = try RuntimeObservationEvaluator().evaluate(
            passportData: passport, passportDigest: digest, observationData: bytes
        )
        return (bytes, evaluation)
    }
}
