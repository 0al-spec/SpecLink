import CatalogModel
import Foundation
import SpecEvidence
import SwiftProofBindings

private struct Manifest: Decodable {
    struct Node: Decodable { let id, digest, pointer: String }
    let node: Node
    let scenario, ontology, passport, plan, mapping, source: String
    struct Selector: Decodable {
        let relation, element, valueType, member, symbol: String
    }

    let profile, target, test, capability, entry, module, criterion, owner, role, selector, reader: String
    let declarations: [Selector]
}

private struct Address: Encodable {
    let role, term, element, symbol, swiftType, field: String
    let ontologyPath, actor, action, declaration: String
}

private func check(_ condition: Bool, _ path: String) throws {
    guard condition else { throw Catalog.Problem(path) }
}

func withInput<T>(_ path: String, _ read: () throws -> T) throws -> T {
    do { return try read() }
    catch { throw Catalog.Problem("\(path): \(error)") }
}

private func unique<T>(_ items: [T], _ path: String, _ test: (T) -> Bool) throws -> T {
    let matches = items.filter(test)
    guard matches.count == 1, let match = matches.first else {
        throw Catalog.Problem("\(path): expected one address; resolved \(matches.count)")
    }
    return match
}

private struct Proof: Encodable {
    let criterion: SwiftCriterionAddress
    let testKey, scenario, ontology, passport, binding, criterionID, site, profile: String
    let planDigest, mappingDigest, catalogDigest, sourceDigest, clientTest: String
    let roles: [Address]
    let capability, reader, siteAnchor, testAnchor, profileTarget: String

    static func resolve(client: URL, node: URL) throws -> (Proof, Catalog) {
        let pins = try withInput("Proof.json") {
            let configuration = try Data(contentsOf: client.appendingPathComponent("Proof.json"))
            return try CheckedJSON.decode(Manifest.self, from: configuration)
        }
        func load(_ path: String, _ expected: String) throws -> Data {
            let file = client.appendingPathComponent(path)
            try check(file.standardizedFileURL.resolvingSymlinksInPath().path == file.path, "\(path): aliased input")
            let data = try withInput(path) { try Data(contentsOf: file) }
            try check(Catalog.sha256(data) == expected, "\(path): stale revision (refresh the reviewed pin in Proof.json)")
            return data
        }
        let (criterion, scenario) = try withInput(node.path) {
            let graph = try SwiftProofNode.load(Data(contentsOf: node), id: pins.node.id, digest: pins.node.digest)
            return try (graph.criterion(at: pins.node.pointer), graph.scenario(id: pins.scenario))
        }
        let domain = try DomainOntology.load(load("Ontology/package.yaml", pins.ontology))
        let mapping = try load("mapping.json", pins.mapping)
        let feature = try load("passport.json", pins.passport)
        let plan = try load("plan.json", pins.plan)
        let snapshot: Data
        do {
            snapshot = try CatalogProjection.local(passport: feature, plan: plan, mapping: mapping)
        } catch {
            throw Catalog.Problem("passport.json → plan.json → mapping.json#/client: \(error)")
        }
        let catalog = try Catalog.read(snapshot)
        guard let adapter = catalog.client, let owner = adapter.owner else {
            throw Catalog.Problem("mapping.json#/client/bind/owner: select the single owner of the read port")
        }
        let site = try unique(catalog.sites, "mapping.json#/site") { _ in true }
        try check(pins.entry == "Sources/ParcelKit/Label.swift" && pins.module == "ParcelKit" &&
                  pins.target == "ParcelChecks" && pins.node.id == "SPECLINK-SPEC-0050" &&
                  pins.node.pointer == "/acceptance/2" && pins.scenario == "SPECLINK-GENERATION-0050-MASK",
                  "Proof.json#/node: wrong operation, criterion or Swift target for this profile")
        let source = try load(pins.entry, pins.source)
        try check(pins.profile == "parcel_label_v1" && pins.criterion == "priority-service" &&
                  pins.capability == "template.read" && pins.role == "prepare" && pins.reader == "TemplateReading" &&
                  pins.owner == "Binding.callAsFunction" && adapter.owner?.name == "binding",
                  "Proof.json#/profile: unsupported local projection, passport criterion or capability")
        try check(site.anchor.revision == Catalog.sha256(source),
                  "\(site.anchor.path): stale passport Swift anchor")
        try check(adapter.profile == pins.profile && adapter.testModule == pins.target,
                  "mapping.json#/client: different profile or SwiftPM test target")
        let key = try unique(catalog.obligations, "mapping.json#/obligations") { $0.criterion == pins.criterion }
        try check(site.criteria == [pins.criterion] && key.criterion == pins.criterion,
                  "Proof.json#/criterion: foreign passport criterion")
        let keys = ["chosen", "supplied", "returned"]
        let boundaries = ["choose", "render", "mark"]
        try check(pins.declarations.map(\.element) == boundaries, "Proof.json#/declarations: swapped parcel boundaries")
        try check(pins.declarations.map(\.relation) == keys && adapter.roles.count == keys.count,
                  "Proof.json#/declarations: expected one decision, argument and result in order")
        let roles = try zip(pins.declarations, adapter.roles).map { selected, role in
            let name = selected.relation
            let location = "Ontology/package.yaml#/spec/relations/\(name)"
            guard let relation = domain.spec.relations[name] else { throw Catalog.Problem("\(location): missing") }
            let expected = relation.object == "Service" ? "Service" : "Mark"
            try check(role.element == selected.element && role.field == selected.member &&
                      role.anchor.symbol == selected.symbol && role.anchor.path == pins.entry &&
                      role.anchor.module == pins.module && role.anchor.revision == site.anchor.revision &&
                      selected.valueType == expected,
                      "Proof.json#/declarations/\(name): \(location) disagrees with \(role.anchor.path):\(role.anchor.symbol)")
            return Address(role: "parcel:" + name, term: "parcel:" + relation.object, element: role.element,
                           symbol: role.anchor.symbol, swiftType: expected, field: role.field,
                           ontologyPath: location, actor: relation.subject, action: relation.action,
                           declaration: role.anchor.module + "/" + role.anchor.path)
        }
        try check(pins.selector == "service" && pins.selector == owner.inputMember,
                  "mapping.json#/client/bind/inputMember: project the service at renderer entry")
        try check(owner.element == pins.role && owner.anchor.symbol == pins.owner &&
                  pins.capability == "template.read" && owner.port.capability == pins.capability &&
                  owner.port.interface == pins.reader && owner.port.name == "templates" &&
                  owner.anchor.module == site.anchor.module && owner.anchor.path == site.anchor.path &&
                  owner.anchor.revision == site.anchor.revision,
                  "mapping.json#/client/bind/port: expected the pinned reader on the binding owner")
        // The source indexer verifies this reviewed declaration against the SwiftPM target.
        let report = Self(criterion: criterion, testKey: catalog.namespace + "." + key.name,
                          scenario: scenario.id, ontology: pins.ontology, passport: catalog.passport.id,
                          binding: site.binding, criterionID: key.criterion,
                          site: catalog.namespace + "." + site.name, profile: adapter.profile,
                          planDigest: adapter.planDigest, mappingDigest: adapter.mappingDigest,
                          catalogDigest: catalog.digest, sourceDigest: pins.source,
                          clientTest: pins.target + "." + pins.test, roles: roles,
                          capability: pins.capability, reader: owner.anchor.symbol,
                          siteAnchor: pins.entry, testAnchor: "Tests/\(pins.target)/LabelTests.swift", profileTarget: pins.target)
        return (report, catalog)
    }
}

extension Proof {
    func verifyLinks(_ file: URL) throws {
        struct Snapshot: Decodable {
            struct Link: Decodable {
                let kind, reference, symbol, path: String
                let line, column: Int
            }
            let catalogDigest: String
            let links: [Link]
        }
        let capture = try withInput("snapshot.json") {
            try CheckedJSON.decode(Snapshot.self, from: Data(contentsOf: file))
        }
        try check(capture.catalogDigest == catalogDigest, "source snapshot: stale catalog")
        let verification = try unique(capture.links, testAnchor) { $0.kind == "verifies" && $0.reference == testKey }
        try check(verification.path == testAnchor && clientTest == profileTarget + "." + verification.symbol,
                  "\(verification.path):\(verification.line):\(verification.column): foreign test \(clientTest)")
        let choice = try unique(capture.links, siteAnchor) { $0.reference == site && $0.kind == "implements" }
        let owner = try unique(capture.links, siteAnchor) { $0.kind == "binding" }
        try check(choice.path == siteAnchor && choice.symbol == roles[0].symbol &&
                  owner.path == siteAnchor && owner.symbol == reader, "\(siteAnchor): wrong command owner or selection")
    }

    func render() -> String {
        let stages = [("choice", "Choice"), ("argument", "Argument"), ("mark", "Result")]
        let slots = zip(stages, roles).map { stage, role in
            let (name, boundary) = stage
            return "    static let \(name) = Address<DecisionPoint.\(boundary), \(role.swiftType)>(concept: \(String(reflecting: role.term)), " +
                "symbol: \(String(reflecting: role.symbol)), field: \(String(reflecting: role.field)))"
        }
        return """
        // Generated by spec-proof from the reviewed parcel binding.
        enum ParcelProof {
            struct Criterion: Sendable {
                let nodeID, revision, pointer, passport, binding, criterionID, test: String
            }
            struct Address<Stage, Value>: Sendable {
                let concept, symbol, field: String
            }
            static let criterion = Criterion(nodeID: \(String(reflecting: criterion.nodeID)),
                revision: \(String(reflecting: criterion.revision)), pointer: \(String(reflecting: criterion.pointer)),
                passport: \(String(reflecting: passport)), binding: \(String(reflecting: binding)),
                criterionID: \(String(reflecting: criterionID)), test: \(String(reflecting: clientTest)))
            static let scenario = \(String(reflecting: scenario))
            static let test = \(testKey)
        \(slots.joined(separator: "\n"))
        }

        """
    }
}

@main
private enum ParcelProofGenerator {
    static func main() {
        do {
            let args = Array(CommandLine.arguments.dropFirst())
            guard args.count == 3, ["inspect", "generate", "verify"].contains(args[0]) else {
                throw Catalog.Problem("usage: spec-proof inspect|generate|verify CLIENT NODE")
            }
            let client = URL(fileURLWithPath: args[1], isDirectory: true).standardizedFileURL
            let (proof, catalog) = try Proof.resolve(client: client, node: URL(fileURLWithPath: args[2]))
            if args[0] == "verify" {
                try proof.verifyLinks(client.appendingPathComponent("snapshot.json"))
            } else if args[0] == "inspect" {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
                try FileHandle.standardOutput.write(contentsOf: encoder.encode(proof) + Data([10]))
            } else {
                let swift = catalog.generatedSource + "\n" + proof.render()
                try FileHandle.standardOutput.write(contentsOf: Data(swift.utf8))
            }
        } catch {
            FileHandle.standardError.write(Data("error: \(error)\n".utf8))
            exit(1)
        }
    }
}
