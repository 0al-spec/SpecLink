import Foundation
import Yams

package struct SpecificationNode {
    package struct Specification {
        package struct Scenario {
            package let id, scenario: String
            package let steps: [String]
        }
        package let bdd_scenarios: [Scenario]
    }

    package let id, kind, status, gate_state: String
    package let acceptance: [String]
    package let specification: Specification

    package static func decode(_ data: Data) throws -> Self {
        // Compose keeps scalar tags and checks duplicate keys before projection.
        let root = try fields(Yams.compose(yaml: text(data)), "node")
        let spec = try fields(root["specification"], "specification")
        try require(spec["scenarios"] == nil, "unsupported or ambiguous specification.scenarios")
        let entries = try list(spec["bdd_scenarios"], "bdd_scenarios")
        var ids = Set<[UInt8]>() // Node-local IDs must match exactly, including Unicode spelling.
        let scenarios = try entries.enumerated().map { index, entry -> Specification.Scenario in
            let path = "bdd_scenarios[\(index)]"
            let row = try fields(entry, path)
            try require(Set(row.keys).isSubset(of: ["id", "scenario", "steps"]), "unsupported field in \(path)")
            let id = try string(row["id"], "\(path).id")
            try require(ids.insert(Array(id.utf8)).inserted, "duplicate BDD scenario: \(id)")
            let title = try string(row["scenario"], "\(path).scenario")
            let steps = try strings(row["steps"], "\(path).steps")
            try require(!steps.isEmpty, "missing steps in \(path)")
            return Specification.Scenario(id: id, scenario: title, steps: steps)
        }
        if let observability = spec["observability"],
           let obligations = try fields(observability, "observability")["obligations"] {
            for (index, item) in try list(obligations, "obligations").enumerated() {
                let path = "obligations[\(index)]"
                if let refs = try fields(item, path)["scenario_ids"] {
                    for ref in try strings(refs, "\(path).scenario_ids") {
                        try require(ids.contains(Array(ref.utf8)), "unresolved scenario ID in \(path): \(ref)")
                    }
                }
            }
        }
        return try Self(id: string(root["id"], "id"), kind: string(root["kind"], "kind"),
                        status: string(root["status"], "status"), gate_state: string(root["gate_state"], "gate_state"),
                        acceptance: strings(root["acceptance"], "acceptance"),
                        specification: Specification(bdd_scenarios: scenarios))
    }

    private static func fields(_ node: Node?, _ path: String) throws -> [String: Node] {
        guard case let .mapping(mapping)? = node, node?.tag == Tag(.map) else {
            throw Invalid("expected mapping at \(path)")
        }
        var result = [String: Node]()
        for (key, value) in mapping {
            let name = try string(key, "\(path) key")
            result[name] = value
        }
        return result
    }

    private static func list(_ node: Node?, _ path: String) throws -> [Node] {
        guard case let .sequence(items)? = node, node?.tag == Tag(.seq) else {
            throw Invalid("expected list at \(path)")
        }
        return Array(items)
    }

    private static func strings(_ node: Node?, _ path: String) throws -> [String] {
        try list(node, path).enumerated().map { try string($1, "\(path)[\($0)]") }
    }

    private static func string(_ node: Node?, _ path: String) throws -> String {
        guard case let .scalar(value)? = node, node?.tag == Tag(.str),
              value.string.unicodeScalars.contains(where: { !$0.properties.isWhitespace }) else {
            throw Invalid("expected nonblank string at \(path)")
        }
        return value.string
    }
}
