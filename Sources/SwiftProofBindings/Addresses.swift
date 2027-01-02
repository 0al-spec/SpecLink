import Foundation
import ScenarioProjection

/// A pointer names a value only within the exact revision that supplied it.
public struct SwiftCriterionAddress: Sendable, Equatable, Codable {
    public let nodeID, revision, pointer, text: String

    public init(nodeID: String, revision: String, pointer: String, text: String) {
        self.nodeID = nodeID
        self.revision = revision
        self.pointer = pointer
        self.text = text
    }
}

public struct SwiftStepAddress: Sendable, Equatable, Codable {
    public let index: Int
    public let pointer, text: String

    public init(index: Int, pointer: String, text: String) {
        self.index = index
        self.pointer = pointer
        self.text = text
    }
}

public struct SwiftScenarioAddress: Sendable, Equatable, Codable {
    public let id, nodeID, revision, pointer, title: String
    public let steps: [SwiftStepAddress]

    public init(id: String, nodeID: String, revision: String, pointer: String, title: String, steps: [SwiftStepAddress]) {
        self.id = id
        self.nodeID = nodeID
        self.revision = revision
        self.pointer = pointer
        self.title = title
        self.steps = steps
    }
}

public struct SwiftProofNode: Sendable {
    public let id, digest: String
    public let criteria: [SwiftCriterionAddress]
    public let scenarios: [SwiftScenarioAddress]

    public static func digest(of bytes: Data) -> String { ScenarioProjection.digest(bytes) }

    public static func load(_ bytes: Data, id: String, digest: String) throws -> Self {
        guard digest == Self.digest(of: bytes) else { throw Invalid("stale SpecGraph revision for \(id)") }
        let node = try SpecificationNode.decode(bytes)
        guard node.kind == "spec", node.id.utf8.elementsEqual(id.utf8) else {
            throw Invalid("expected SpecGraph specification \(id)")
        }
        guard !node.acceptance.isEmpty, Set(node.acceptance.map({ Array($0.utf8) })).count == node.acceptance.count else {
            throw Invalid("expected nonempty, unique criteria at \(id)#/acceptance")
        }
        let criteria = node.acceptance.enumerated().map { index, text in
            SwiftCriterionAddress(nodeID: id, revision: digest, pointer: "/acceptance/\(index)", text: text)
        }
        let scenarios = node.specification.bdd_scenarios.enumerated().map { index, row in
            let path = "/specification/bdd_scenarios/\(index)"
            return SwiftScenarioAddress(id: row.id, nodeID: id, revision: digest, pointer: path, title: row.scenario,
                steps: row.steps.enumerated().map { index, text in
                    SwiftStepAddress(index: index, pointer: "\(path)/steps/\(index)", text: text)
                })
        }
        return Self(id: id, digest: digest, criteria: criteria, scenarios: scenarios)
    }

    public func criterion(at pointer: String) throws -> SwiftCriterionAddress {
        guard let value = criteria.first(where: { $0.pointer == pointer }) else {
            throw Invalid("unknown criterion \(id)#\(pointer)")
        }
        return value
    }

    public func scenario(id: String) throws -> SwiftScenarioAddress {
        guard let value = scenarios.first(where: { $0.id.utf8.elementsEqual(id.utf8) }) else {
            throw Invalid("unknown scenario \(id) in \(self.id)")
        }
        return value
    }
}
