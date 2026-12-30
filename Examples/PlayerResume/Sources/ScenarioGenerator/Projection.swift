import CryptoKit
import Foundation
import Yams

struct Invalid: Error, CustomStringConvertible {
    let description: String
    init(_ reason: String) { description = reason }
}

func require(_ condition: Bool, _ reason: String) throws {
    if !condition { throw Invalid(reason) }
}

func digest(_ data: Data) -> String {
    "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

// A new set of joins (even two existing case IDs exchanged) requires a new pin.
// The declaration transitively pins the node, passport and plan source.
private let reviewedMap = "sha256:72ff3beb5ab88a0ccf4bdad12df429aef81cb5822987c7b2c68afbf1f5cd9d86"

struct ScenarioMap: Decodable {
    struct Row: Decodable {
        let id, acceptance: String
        let cases, criteria: [String]
    }
    let schemaVersion: Int
    let nodeID, nodeDigest, status, gate, passportID, passportDigest, planDigest: String
    let scenarios: [Row]
}

private struct Node: Decodable {
    struct Specification: Decodable {
        struct Scenario: Decodable {
            let id, scenario: String
            let steps: [String]
        }
        let bdd_scenarios: [Scenario]
    }
    let id, kind, status, gate_state: String
    let acceptance: [String]
    let specification: Specification
}

struct Projection: Encodable {
    struct Scenario: Encodable {
        let id, key, title, acceptance: String
        let steps, cases, criteria: [String]
        var member: String { String(key.split(separator: ".").last ?? "") }
    }
    let schemaVersion: Int
    let namespace, nodeID, nodePath, nodeDigest, status, gate: String
    let passportID, passportPath, passportDigest, criterion, criterionPointer, binding, probe: String
    let profile, host, member, planPath, planDigest, mapDigest, bindingsDigest, contractsDigest: String
    let scenarios: [Scenario]

    static func load(_ data: [Data]) throws -> Projection {
        try require(data.count == ScenarioGenerator.inputs.count, "expected six scenario inputs")
        let map = try checked(ScenarioMap.self, data[0])
        try require(map.schemaVersion == 1, "unsupported scenario map version")
        try require(map.nodeDigest == digest(data[1]), "stale node digest")
        try require(map.passportDigest == digest(data[2]), "stale passport digest")
        try require(map.planDigest == digest(data[3]), "stale plan digest")
        let node = try YAMLDecoder().decode(Node.self, from: data[1])
        try require(node.kind == "spec" && node.id == map.nodeID, "foreign specification")
        try require(node.status == map.status && node.status == "outlined", "wrong specification status")
        try require(node.gate_state == map.gate && map.gate == "none", "wrong gate state")
        let profile = try ResumeProfile.resolve(passport: data[2], selections: data[4], contracts: data[5], map: map)
        let rows = try map.resolve(node, profile: profile)
        try require(digest(data[0]) == reviewedMap, "scenario map differs from the reviewed revision")
        return Projection(
            schemaVersion: map.schemaVersion, namespace: profile.namespace, nodeID: node.id,
            nodePath: ScenarioGenerator.inputs[1], nodeDigest: map.nodeDigest,
            status: node.status, gate: node.gate_state, passportID: map.passportID,
            passportPath: "Experiments/" + profile.passport, passportDigest: map.passportDigest,
            criterion: profile.criterion, criterionPointer: "/acceptance/0", binding: profile.binding, probe: profile.probe,
            profile: profile.profile, host: profile.host, member: profile.member,
            planPath: ScenarioGenerator.inputs[3], planDigest: map.planDigest,
            mapDigest: reviewedMap, bindingsDigest: digest(data[4]), contractsDigest: digest(data[5]),
            scenarios: rows
        )
    }
}

private extension ScenarioMap {
    func resolve(_ node: Node, profile: ResumeProfile) throws -> [Projection.Scenario] {
        let declarations = node.specification.bdd_scenarios
        let ids = declarations.map(\.id)
        try require(!ids.isEmpty && Set(ids).count == ids.count, "missing or duplicate BDD scenario")
        try require(scenarios.map(\.id) == ids, "map must select each BDD scenario exactly once in node order")
        let addresses = Set(node.acceptance.indices.map { "/acceptance/\($0)" })
        var members = Set(["all"])
        return try zip(scenarios, declarations).map { row, spec in
            let suffix = String(row.id.split(separator: "-").last ?? "")
            let member = suffix.lowercased()
            try require(suffix.range(of: #"^[A-Z]+\z"#, options: .regularExpression) != nil &&
                        members.insert(member).inserted, "invalid or colliding scenario key: \(row.id)")
            try require(addresses.contains(row.acceptance), "invalid scenario acceptance pointer: \(row.id)")
            try require(!spec.scenario.isEmpty && !spec.steps.isEmpty && spec.steps.allSatisfy { !$0.isEmpty },
                        "missing scenario title or step: \(row.id)")
            try require(Set(row.cases).count == row.cases.count && row.cases.allSatisfy { !$0.isEmpty },
                        "empty or repeated case: \(row.id)")
            try require(row.criteria.first == profile.criterion && Set(row.criteria).isSubset(of: profile.criteria)
                        && Set(row.criteria).count == row.criteria.count, "wrong scenario criteria: \(row.id)")
            return .init(id: spec.id, key: "\(profile.namespace).scenarios.\(member)", title: spec.scenario,
                         acceptance: row.acceptance, steps: spec.steps, cases: row.cases, criteria: row.criteria)
        }
    }
}
