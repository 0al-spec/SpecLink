import CatalogModel
import Foundation

/// Test execution stays independent of a runtime observation or admission.
public struct ClientTestReport: Encodable, Sendable {
    public let schemaVersion = 1
    public let mode = "local_swift_testing"
    public let admission = "not_evaluated"
    public let identity: ReportIdentity
    public let criterion, profile, testModule, sourceDigest, xunitDigest: String
    public let findings: [Finding]

    public init(catalog: Catalog, links: [Link], sourceDigest: String, xunit: Data) throws {
        guard let client = catalog.client, Catalog.isSHA256(sourceDigest) else {
            throw Catalog.Problem("Expected a local catalog and source pin")
        }
        try validateSourceLinks(links, catalog: catalog)
        guard links.filter({ $0.kind == "scope" || $0.kind == "implements" }).count == 1 else {
            throw Catalog.Problem("Expected exactly one implementation declaration")
        }
        self.sourceDigest = sourceDigest
        xunitDigest = Catalog.sha256(xunit)
        identity = ReportIdentity(catalog)
        criterion = catalog.sites[0].criteria[0]
        profile = client.profile
        testModule = client.testModule
        findings = try testFindings(catalog: catalog, links: links, xunit: xunit, module: testModule)
    }
}
