import CatalogModel
import Foundation
import Yams

/// Projection of the checked parcel profile. Full package validation belongs to ontologyc.
struct DomainOntology: Decodable {
    struct Metadata: Decodable { let id, namespace, version: String }
    struct TypeDeclaration: Decodable {
        struct Field: Decodable { let type, target: String; let required: Bool }
        let extends: String
        let fields: [String: Field]?
    }
    struct Relation: Codable, Equatable {
        let subject, action, object: String
    }
    struct Inventory: Decodable {
        let classes: [String: TypeDeclaration]
        let relations: [String: Relation]
        let imports: [Metadata]
    }

    let apiVersion, kind: String
    let metadata: Metadata
    let spec: Inventory

    static func load(_ bytes: Data) throws -> DomainOntology {
        let file = "Ontology/package.yaml"
        guard let yaml = String(data: bytes, encoding: .utf8) else { throw Catalog.Problem("\(file): expected UTF-8") }
        let package = try withInput(file) { try YAMLDecoder().decode(Self.self, from: yaml) }
        let meta = package.metadata
        let catalog = package.spec
        guard package.apiVersion == "ontology.specgraph.io/v1alpha1", package.kind == "DomainOntologyPackage",
              meta.id == "org.example.parcel", meta.version == "0.1.0", meta.namespace == "parcel",
              catalog.imports.count == 1, let foundation = catalog.imports.first,
              foundation.id == "ontology.foundation", foundation.namespace == "ont", foundation.version == "0.2.0" else {
            throw Catalog.Problem("\(file)#/metadata: wrong parcel package or foundation import")
        }
        // A capability is a property of the action. The object read is a template, not the port.
        let requirements: [String: Relation] = [
            "chosen": .init(subject: "ServiceSelector", action: "ChooseService", object: "Service"),
            "supplied": .init(subject: "LabelRenderer", action: "ReceiveService", object: "Service"),
            "returned": .init(subject: "LabelComposer", action: "ReturnMark", object: "LabelMark"),
            "reads": .init(subject: "JobBinder", action: "ReadTemplate", object: "LabelTemplate")
        ]
        guard Set(requirements.keys) == Set(catalog.relations.keys) else {
            throw Catalog.Problem("\(file)#/spec/relations: missing or unsupported relation")
        }
        for name in requirements.keys.sorted() {
            guard let row = catalog.relations[name], row == requirements[name] else {
                throw Catalog.Problem("\(file)#/spec/relations/\(name): wrong role, action or object")
            }
            guard catalog.classes[row.subject]?.extends == "ont:DomainEntity",
                  catalog.classes[row.object]?.extends == "ont:DomainEntity",
                  catalog.classes[row.action]?.extends == "ont:Action" else {
                throw Catalog.Problem("\(file)#/spec/classes: unknown or conflicting range for \(name)")
            }
        }
        let vocabulary = Set(requirements.values.flatMap { [$0.subject, $0.action, $0.object] })
        guard Set(catalog.classes.keys) == vocabulary else {
            throw Catalog.Problem("\(file)#/spec/classes: expected only the selected parcel terms")
        }
        guard let attribute = catalog.classes["ReadTemplate"]?.fields?["service"],
              attribute.type == "ref", attribute.target == "Service", attribute.required else {
            throw Catalog.Problem("\(file)#/spec/classes/ReadTemplate/fields/service: missing required Service reference")
        }
        return package
    }
}
