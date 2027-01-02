import Foundation
import Testing
import SwiftProofBindings

struct ProofAddressTests {
    private func load(_ acceptance: String = "[First, Second]", fixture: String = "") throws -> SwiftProofNode {
        let raw = """
        id: GROUP-SPEC-0001
        kind: spec
        status: outlined
        gate_state: none
        acceptance: \(acceptance)
        specification:
          bdd_scenarios:
            - {id: A, scenario: Begin, steps: [One, Two]}
            \(fixture)
        """
        let bytes = Data(raw.utf8)
        return try SwiftProofNode.load(bytes, id: "GROUP-SPEC-0001", digest: SwiftProofNode.digest(of: bytes))
    }

    @Test func exactRevisionAndOrderedPointers() throws {
        let original = try load()
        #expect(try original.criterion(at: "/acceptance/0").text == "First")
        #expect(try original.scenario(id: "A").steps[1].pointer == "/specification/bdd_scenarios/0/steps/1")
        #expect(try original.scenario(id: "A").steps.map(\.index) == [0, 1])
        #expect(try original.criterion(at: "/acceptance/0") != load("[Second, First]").criterion(at: "/acceptance/0"))
        #expect(throws: (any Error).self) { try original.criterion(at: "/acceptance/00") }
        #expect(throws: (any Error).self) { try original.scenario(id: "a") }
        #expect(throws: (any Error).self) { try SwiftProofNode.load(Data(), id: original.id, digest: original.digest) }
    }

    @Test func ambiguousNodesFailEvenAfterReviewingNewBytes() {
        #expect(throws: (any Error).self) { try load("[First, First]") }
        #expect(throws: (any Error).self) { try load(fixture: "- {id: A, scenario: Other, steps: [Three]}") }
    }
}
