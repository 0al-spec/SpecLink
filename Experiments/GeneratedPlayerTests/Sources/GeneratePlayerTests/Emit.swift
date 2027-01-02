import Foundation
import ScenarioProjection
import SwiftProofBindings

private struct Review: Decodable {
    let examples: [Example]
    let node, revision, criterion, configurationSHA256: String
}

private struct Example: Decodable {
    let id, scenario: String
    let step: Int
    let number, saved, remembered: Int?
    let slots: [Slot]?
    let expect: Oracle

    enum Slot: Decodable {
        case lost, other, video(Int)

        init(from decoder: Decoder) throws {
            let input = try decoder.singleValueContainer()
            if input.decodeNil() { self = .lost }
            else if let position = try? input.decode(Int.self) { self = .video(position) }
            else if try input.decode(String.self) == "other" { self = .other }
            else { throw Invalid("unrecognized fixture slot") }
        }

        var source: String {
            switch self {
            case .lost: ".lost"
            case .other: ".other(42000)"
            case .video(let time): ".video(\(time))"
            }
        }
    }

    struct Oracle: Decodable {
        let expected: String

        init(from decoder: Decoder) throws {
            var values = try decoder.unkeyedContainer()
            let position = try values.decode(Int.self)
            let argument = try values.decodeNil() ? ".comparatorOnly" : ".play(\(try values.decode(Int.self)))"
            let verdict = try values.decode(String.self)
            guard values.isAtEnd, ["met", "unknown", "violated"].contains(verdict) else {
                throw Invalid("missing literal verdict")
            }
            expected = "Player.Result(\(position), \(argument), .\(verdict))"
        }
    }

    func invocation() throws -> String {
        if let number {
            return "Player.Result(42000, .comparatorOnly, Player.compare(\(number), to: 42000))"
        }
        guard let saved, let slots, !slots.isEmpty else { throw Invalid("missing fixture input for \(id)") }
        let time = remembered.map { ".known(\($0))" } ?? ".unknownTime"
        let input = slots.map(\.source).joined(separator: ", ")
        return "Player.resume(saved: \(saved), remembered: \(time), slots: [\(input)])"
    }
}

private func test(_ row: Example, _ binding: Binding) throws -> String {
    let criterion = binding.criterion, scenario = binding.scenario
    let steps = scenario.steps.map { step in
        "        SwiftStepAddress(index: \(step.index), pointer: \(step.pointer.debugDescription), text: \(step.text.debugDescription))"
    }.joined(separator: ",\n")
    return """
    @Test func check_\(row.id)() throws {
        let criterion = SwiftCriterionAddress(nodeID: \(criterion.nodeID.debugDescription), revision: \(criterion.revision.debugDescription), pointer: \(criterion.pointer.debugDescription), text: \(criterion.text.debugDescription))
        let scenario = SwiftScenarioAddress(id: \(scenario.id.debugDescription), nodeID: \(scenario.nodeID.debugDescription), revision: \(scenario.revision.debugDescription), pointer: \(scenario.pointer.debugDescription), title: \(scenario.title.debugDescription), steps: [
    \(steps)
        ])
        let expected = \(row.expect.expected)
        let actual = \(try row.invocation())
        try record(\(row.id.debugDescription), criterion, scenario, \(row.step), actual, expected)
    }
    """
}

func generate(_ input: Data, catalog: Catalog, configuration: URL, selected: [String]) throws -> String {
    let review = try JSONDecoder().decode(Review.self, from: input)
    let configurationHash = SwiftProofNode.digest(of: try Data(contentsOf: configuration))
    guard configurationHash == "sha256:" + review.configurationSHA256,
          review.criterion == catalog.criterion, !selected.isEmpty, Set(selected).count == selected.count,
          Set(review.examples.map(\.id)).count == review.examples.count,
          Set(selected).isSubset(of: review.examples.map(\.id)) else {
        throw Invalid("unreviewed inputs or repeated selection")
    }
    var source = "import PlayerFixture\nimport SwiftProofBindings\nimport Testing\n"
    for row in review.examples where selected.contains(row.id) {
        guard row.id.wholeMatch(of: /[a-z][A-Za-z0-9]*/) != nil,
              let binding = catalog.rows.first(where: { $0.scenario.id == "SPECLINK-RESUME-0052-" + row.scenario }),
              binding.criterion.nodeID == review.node, binding.criterion.revision == review.revision,
              binding.scenario.steps.indices.contains(row.step), row.step >= 2 else {
            throw Invalid("unbound declaration or example \(row.id)")
        }
        source += "\n" + (try test(row, binding)) + "\n"
    }
    return source
}
