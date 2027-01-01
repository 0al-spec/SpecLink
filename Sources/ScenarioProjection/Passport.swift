import CatalogModel
import FeaturePassport
import Foundation

// FeaturePassport exposes the wire validator, but its decoded representation is private.
struct Passport: Decodable {
    struct Metadata: Decodable { let passport_id: String }
    struct Intent: Decodable {
        struct Criterion: Decodable { let id: String }
        let acceptance_criteria: [Criterion]
    }
    struct Implementation: Decodable {
        struct Binding: Decodable { let id: String; let acceptance_criteria_ids, element_ids: [String] }
        struct Element: Decodable {
            struct Anchor: Decodable { let language, module, path, symbol: String }
            let id, role: String
            let anchors: [Anchor]
        }
        let bindings: [Binding]
        let elements: [Element]
    }
    struct Evidence: Decodable {
        struct Probe: Decodable {
            let id, level, event: String
            let required: Bool
            let attributes: [String]?
            let element_ids: [String]
        }
        let required_level: String
        let probes: [Probe]
    }
    struct Spec: Decodable { let intent: Intent; let implementation: Implementation; let evidence: Evidence }
    let metadata: Metadata
    let spec: Spec
    var criteria: [String] { spec.intent.acceptance_criteria.map(\.id) }

    static func load(_ bytes: Data, config: Configuration) throws -> Self {
        try require(try PassportValidator().validate(bytes).isEmpty, "invalid FeaturePassport")
        let passport = try CheckedJSON.decode(Self.self, from: bytes)
        let expected = config.passport
        try require(passport.metadata.passport_id == expected.id, "foreign passport identity")
        try require(Set(passport.criteria).count == passport.criteria.count && passport.criteria.contains(expected.criterion),
                    "unknown or repeated passport criterion")
        let implementation = passport.spec.implementation
        let binding = try only(implementation.bindings, matching: { $0.id == expected.binding }, label: "passport binding")
        try require(binding.acceptance_criteria_ids.contains(expected.criterion) &&
                    binding.element_ids.contains(expected.element), "unbound element or criterion")
        let owner = try only(implementation.elements, matching: { $0.id == expected.element }, label: "passport element")
        let anchor = try only(owner.anchors, matching: { $0.language == "swift" }, label: "Swift anchor")
        if let adapter = config.outcome {
            try require(binding.acceptance_criteria_ids == [expected.criterion] &&
                        anchor.symbol.hasPrefix(adapter.host + "." + adapter.member + "("),
                        "ambiguous criterion or wrong outcome entry anchor")
        } else {
            try require(anchor.symbol == config.declaration.type + ".callAsFunction" &&
                        anchor.path == config.declaration.path && config.module.map { $0 == anchor.module } != false,
                        "wrong declaration anchor for \(expected.element)")
        }
        return passport
    }
}

func only<Value>(_ values: [Value], matching: (Value) -> Bool, label: String) throws -> Value {
    let matches = values.filter(matching)
    guard matches.count == 1 else { throw Invalid("expected exactly one \(label)") }
    return matches[0]
}
