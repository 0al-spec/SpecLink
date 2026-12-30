import Foundation
import Testing
@testable import ScenarioProjection

struct NodeTests {
    private func decode(_ fields: String) throws -> [SpecificationNode.Specification.Scenario] {
        let source = """
        id: DEMO-SPEC-0001
        kind: spec
        status: outlined
        gate_state: none
        acceptance: [Preserve the original text]
        specification:
          objective: Preserve the original text
          \(fields.replacingOccurrences(of: "\n", with: "\n  "))
        """
        return try SpecificationNode.decode(Data(source.utf8)).specification.bdd_scenarios
    }

    @Test func preservesTextAndLocalReferences() throws {
        let rows = try decode(#"""
        bdd_scenarios:
          - id: '01'
            scenario: '  Player.resume() "as is"  '
            steps: ['true', '2026-12-30', !!str 42, '  then  ']
          - {id: B, scenario: Second, steps: [Done]}
        observability:
          obligations: [{scenario_ids: [B, '01']}, {other: true}]
        """#)
        #expect(rows.map(\.id) == ["01", "B"])
        #expect(rows.first?.scenario == #"  Player.resume() "as is"  "#)
        #expect(rows.first?.steps == ["true", "2026-12-30", "42", "  then  "])
    }

    @Test func rejectsAmbiguousOrMalformedScenarios() {
        let row = "{id: A, scenario: Title, steps: [Given]}"
        let native = "bdd_scenarios: [\(row)]"
        for input in [
            "scenarios: []", "\(native)\nscenarios: []", "\(native)\n\(native)",
            "bdd_scenarios: \(row)", "bdd_scenarios: [\(row), \(row)]",
            "bdd_scenarios: [{id: A, id: B, scenario: Title, steps: [Given]}]",
            "bdd_scenarios: [{id: A, scenario: Title, steps: [Given], requires: []}]",
            "bdd_scenarios: [{id: A, scenario: '   ', steps: [Given]}]",
            "bdd_scenarios: [{id: A, scenario: Title, steps: []}]",
            "bdd_scenarios: [{id: true, scenario: Title, steps: [Given]}]",
            "bdd_scenarios: [{id: A, scenario: 42, steps: [Given]}]",
        ] {
            #expect(throws: (any Error).self) { try decode(input) }
        }
        for value in ["'  '", "01", "true", "2026-12-30", "null", "!!int '3'"] {
            #expect(throws: (any Error).self) {
                try decode("bdd_scenarios: [{id: A, scenario: Title, steps: [\(value)]}]")
            }
        }
    }

    @Test func requiresExactNodeLocalReferences() {
        let native = "bdd_scenarios: [{id: A, scenario: Title, steps: [Given]}]"
        for value in ["null", "A", "[true]", "[' ']", "[' A']", "[A, B]"] {
            #expect(throws: (any Error).self) {
                try decode("\(native)\nobservability: {obligations: [{scenario_ids: \(value)}]}")
            }
        }
    }
}
