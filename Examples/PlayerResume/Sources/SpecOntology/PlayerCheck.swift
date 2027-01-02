import Foundation
import ScenarioProjection

struct Relation: Equatable, Encodable {
    struct Field: Equatable, Codable {
        let id, type: String
        let target: String?
        let required: Bool
    }
    let id, subject, action, object: String
    let fields: [Field]
}

/// Reviewed requirements of this pilot. A missing method or marker cannot shrink this set.
enum Role: String, CaseIterable {
    case resume, first

    var expected: Relation {
        switch self {
        case .resume:
            Relation(id: "playback:VideoResumption", subject: "playback:Player", action: "playback:ResumeVideo",
                     object: "playback:Video", fields: [
                        .init(id: "session", type: "ref", target: "playback:Session", required: true)
                     ])
        case .first:
            Relation(id: "playback:FramePresentation", subject: "playback:Renderer", action: "playback:PresentFrame",
                     object: "playback:Frame", fields: [
                        .init(id: "positionMS", type: "integer", target: nil, required: true),
                        .init(id: "video", type: "ref", target: "playback:Video", required: true)
                     ])
        }
    }
}

struct Model: Decodable {
    struct Edge: Decodable { let id, fqid, domain, action, range: String }
    struct Concept: Decodable {
        let id, fqid, kind, extends: String
        let fields: [Relation.Field]?
    }
    let id, version, namespace, sourceDigest: String
    let relations: [Edge]
    let classes: [Concept]
    let diagnostics: [String]

    func resolve(_ name: String) throws -> Relation {
        let matches = relations.filter { $0.id == name || $0.fqid == "\(namespace):\(name)" }
        guard matches.count == 1, let edge = matches.first, edge.id == name, edge.fqid == "\(namespace):\(name)" else {
            throw Invalid("ontology.relations: expected one \(namespace):\(name), found \(matches.count) by id")
        }
        let fields = classes.first { $0.fqid == edge.action }?.fields ?? []
        return Relation(id: edge.fqid, subject: edge.domain, action: edge.action, object: edge.range,
                        fields: fields.sorted { $0.id < $1.id })
    }

    func verify(_ relation: Relation) throws {
        try verifyTerm(relation.subject, kind: "DomainEntity")
        try verifyTerm(relation.action, kind: "Action")
        try verifyTerm(relation.object, kind: "DomainEntity")
        for field in relation.fields {
            if let target = field.target { try verifyTerm(target, kind: "DomainEntity") }
        }
    }

    private func verifyTerm(_ id: String, kind: String) throws {
        let matches = classes.filter { $0.fqid == id || "\(namespace):\($0.id)" == id }
        guard matches.count == 1, let type = matches.first, type.kind == kind, type.extends == "ont:\(kind)",
              type.fqid == id, id == "\(namespace):\(type.id)" else {
            throw Invalid("ontology.classes[\(id)] expected one \(kind), found \(matches.map(\.kind)). Check the package and regenerate IR.")
        }
    }
}

struct Binding: Encodable {
    enum State: String, Encodable { case matched, invalid, gap, unresolved }
    let address: String
    var function: String
    let expected: Relation
    var state: State = .unresolved
    var line: Int?
    var marker: String?
    var observed: Relation?
    var diagnostic: String?
}

struct Report: Encodable {
    let required, matched, invalid, gaps, unresolved: Int
    let status: String
    let bindings: [Binding]
    let diagnostic: String?

    init(bindings: [Binding], diagnostic: String? = nil) {
        self.bindings = bindings
        self.diagnostic = diagnostic
        required = Role.allCases.count
        matched = bindings.count { $0.state == .matched }
        invalid = bindings.count { $0.state == .invalid }
        gaps = bindings.count { $0.state == .gap }
        unresolved = required - matched - invalid - gaps
        status = matched == required && diagnostic == nil ? "matched" : "needs_rework"
    }

    func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return try encoder.encode(self) + Data([10])
    }
}

enum PlayerCheck {
    static let example = "Examples/PlayerResume"
    static let source = "\(example)/Sources/PlaybackModel/PlaybackBridge.swift"

    static func unresolved(_ diagnostic: String) -> Report {
        Report(bindings: Role.allCases.map { binding($0) }, diagnostic: diagnostic)
    }

    static func check(root: URL, ir: URL) -> Report {
        var input = "\(example)/SpecScenarios.json"
        do {
            let config = try Projection.read(configuration: root.appendingPathComponent(input))
            guard config.nodeID == "SPECLINK-SPEC-0052", config.criterionPointer == "/acceptance/0",
                  config.passportPath == "Experiments/PlayerResume/passport.json", config.passportID == passport,
                  config.binding == bindingID, config.criterion == criterion, config.element == "resume",
                  config.site == site, config.host == "Player", config.member == "resume", config.probe == "present" else {
                throw Invalid("restore 0052 \(passport) \(bindingID) \(criterion) \(site) Player.resume with present probe")
            }
            input = "\(example)/Ontology/package.yaml"
            let package = try readFile(root.appendingPathComponent(input))
            input = ir.path
            let model = try checkedDecode(Model.self, from: readFile(ir))
            guard model.id == "org.example.playback", model.version == "0.1.0", model.namespace == "playback",
                  model.sourceDigest == digest(package), model.diagnostics.isEmpty else {
                throw Invalid("recompile \(example)/Ontology/package.yaml, expected org.example.playback 0.1.0 \(digest(package)), got \(model.id) \(model.version) \(model.sourceDigest)")
            }
            input = source
            let bridge = try Bridge(readFile(root.appendingPathComponent(source)))
            input = CurrentUsage.source
            let current = try CurrentUsage(readFile(root.appendingPathComponent(input)))
            return Report(bindings: Role.allCases.map { role in
                var row = binding(role)
                do {
                    row.state = .gap
                    let call = try bridge.projection(role, line: &row.line)
                    row.marker = call.name
                    row.state = .invalid
                    let relation = try model.resolve(call.name)
                    row.observed = relation
                    guard relation.id == row.expected.id else {
                        throw Invalid("foreign relation \(relation.id), use \(row.expected.id) here")
                    }
                    try model.verify(relation)
                    guard relation == row.expected else {
                        throw Invalid("restore \(relation.id) roles and required fields in package.yaml and regenerate the SDK")
                    }
                    try call.verify(relation)
                    try current.require(role, in: &row)
                    row.state = .matched
                } catch Bridge.Problem.unsupported(let detail) {
                    row.state = .unresolved
                    row.diagnostic = detail
                } catch Bridge.Problem.duplicate(let detail) {
                    row.state = .invalid
                    row.diagnostic = detail
                } catch {
                    row.diagnostic = String(describing: error)
                }
                return row
            })
        } catch {
            return unresolved("\(input): \(error)")
        }
    }

    private static let passport = "fp.speclink.player.resume"
    private static let bindingID = "resume-position"
    private static let criterion = "player.resume.preserves-position"
    private static let site = "ResumePosition.perform"

    private static func binding(_ role: Role) -> Binding {
        let element = role == .resume ? "resume" : "present"
        return Binding(address: "\(passport)/\(bindingID)/\(criterion)/\(site)/\(element)",
                       function: "\(source)#PlaybackBridge.\(role.rawValue)", expected: role.expected)
    }
}
