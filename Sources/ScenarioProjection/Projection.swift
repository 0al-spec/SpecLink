import CatalogModel
import Foundation

/// The source and explanation render the same checked rows. No operation is executed here.
public struct Projection: Encodable, Sendable {
    public struct Scenario: Encodable, Sendable {
        public let id, key, title, acceptance: String
        public let steps, cases, criteria: [String]
        var member: String { String(key.split(separator: ".").last ?? "") }
    }

    public let schemaVersion: Int
    public let namespace, nodeID, nodePath, nodeDigest, status, gate: String
    public let passportID, passportPath, passportDigest, criterion, binding, element: String
    public let declarationPath, declarationDigest, owner, site, profile: String
    public let module, criterionPointer, probe, host, member: String?
    public let planPath, planDigest, mapDigest, bindingsDigest, contractsDigest: String?
    public let scenarios: [Scenario]

    static func build(config: Configuration, data: [Data]) throws -> Projection {
        try require(data.count == config.files.count, "incorrect number of scenario inputs")
        let spec = config.node, passport = config.passport, command = config.declaration
        try require(spec.digest == digest(data[0]), "stale node digest")
        try require(passport.digest == digest(data[1]), "stale passport digest")
        let node = try SpecificationNode.decode(data[0])
        try require(node.kind == "spec" && node.id == spec.id && !node.id.isEmpty, "foreign specification")
        try require(node.status == spec.status && !spec.status.isEmpty, "wrong specification status")
        try require(node.gate_state == spec.gate && !spec.gate.isEmpty, "wrong gate state")
        let document = try Passport.load(data[1], config: config)

        let joins: [Join]
        if let outcome = config.outcome {
            joins = try outcome.resolve(config, passport: document, inputs: data)
        } else {
            try command.verify(data[2], namespace: config.namespace)
            joins = (config.scenarios ?? []).map {
                Join(id: $0.id, member: $0.member, acceptance: $0.acceptance, cases: [], criteria: [passport.criterion])
            }
        }
        let declarations = node.specification.bdd_scenarios
        let ids = declarations.map(\.id)
        try require(!ids.isEmpty && Set(ids).count == ids.count, "missing or duplicate BDD scenario")
        try require(joins.map { Array($0.id.utf8) } == ids.map { Array($0.utf8) }, "map must select each BDD scenario exactly once in node order")
        let addresses = Set(node.acceptance.indices.map { "/acceptance/\($0)" })
        var names = Set<String>()
        let rows = try zip(joins, declarations).map { row, scenario -> Scenario in
            try require(swiftMember(row.member) && names.insert(row.member).inserted,
                        "invalid or colliding scenario key: \(row.id)")
            try require(addresses.contains(row.acceptance), "invalid scenario acceptance pointer: \(row.id)")
            try require(!scenario.id.isEmpty && !scenario.scenario.isEmpty && !scenario.steps.isEmpty &&
                        scenario.steps.allSatisfy { !$0.isEmpty }, "missing scenario title or step: \(row.id)")
            try require(Set(row.cases).count == row.cases.count && row.cases.allSatisfy { !$0.isEmpty },
                        "empty or repeated case: \(row.id)")
            try require(row.criteria.first == passport.criterion && Set(row.criteria).isSubset(of: document.criteria)
                        && Set(row.criteria).count == row.criteria.count, "wrong scenario criteria: \(row.id)")
            return Scenario(id: scenario.id, key: "\(config.namespace).scenarios.\(row.member)", title: scenario.scenario,
                            acceptance: row.acceptance, steps: scenario.steps, cases: row.cases, criteria: row.criteria)
        }
        let adapter = config.outcome
        if let adapter {
            try require(addresses.contains(adapter.criterionPointer), "invalid product criterion pointer")
            try require(digest(data[3]) == adapter.mapDigest, "scenario map differs from the reviewed revision")
        }
        return Projection(
            schemaVersion: config.schemaVersion, namespace: config.namespace, nodeID: node.id,
            nodePath: spec.path, nodeDigest: spec.digest, status: node.status, gate: node.gate_state,
            passportID: passport.id, passportPath: passport.path, passportDigest: passport.digest,
            criterion: passport.criterion, binding: passport.binding, element: passport.element,
            declarationPath: command.path,
            declarationDigest: command.digest, owner: command.type, site: command.site,
            profile: adapter?.profile ?? config.namespace, module: config.module,
            criterionPointer: adapter?.criterionPointer, probe: adapter?.probe, host: adapter?.host, member: adapter?.member,
            planPath: adapter?.plan, planDigest: adapter.map { _ in digest(data[4]) }, mapDigest: adapter?.mapDigest,
            bindingsDigest: adapter.map { _ in digest(data[5]) }, contractsDigest: adapter.map { _ in digest(data[6]) },
            scenarios: rows
        )
    }

    public func explanation() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self) + Data([10])
    }

    /// Reproduce the v1 catalog consumed by history reports, without source-only fields.
    public func outcomeCatalog() throws -> Data {
        guard mapDigest != nil else { throw Invalid("scenario configuration has no outcome profile") }
        guard var fields = try JSONSerialization.jsonObject(with: explanation()) as? [String: Any] else {
            throw Invalid("invalid scenario catalog")
        }
        for field in ["element", "declarationPath", "declarationDigest", "site", "owner", "module"] { fields.removeValue(forKey: field) }
        return try JSONSerialization.data(withJSONObject: fields, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            + Data([10])
    }
}

struct Join {
    let id, member, acceptance: String
    let cases, criteria: [String]
}
