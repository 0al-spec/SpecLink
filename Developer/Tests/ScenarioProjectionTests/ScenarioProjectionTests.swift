import Foundation
import Testing
@testable import ScenarioProjection

struct ScenarioProjectionTests {
    private let body = "struct Choose { func callAsFunction() {} }"

    private func verify(_ source: String) throws {
        let bytes = Data(source.utf8)
        let declaration = Declaration(path: "Choose.swift", digest: digest(bytes), type: "Choose", site: "Route.select")
        try declaration.verify(bytes, namespace: "Route")
    }

    @Test func acceptsPlainQualifiedAndContractSites() throws {
        for marker in ["@SpecObject(Route.select)", "@SpecLink.SpecObject(Route.select)",
                       "@SpecObject(Route.select, contract: Rule.self)"] {
            try verify("\(marker) \(body)")
        }
    }

    @Test func requiresUnambiguousInstanceDeclarationEvenAfterRepinning() {
        let marker = "@SpecObject(Route.select)"
        for source in [
            "// \(marker)\n\(body)", "let s = \"\(marker)\"\n\(body)",
            "@Other.SpecObject(Route.select) \(body)", "@SpecObject(Route.other) \(body)",
            "@SpecObject(Other.select) \(body)", "@SpecObject(Route.select, contract: rule) \(body)",
            "\(marker) struct Other {} \(body)", "\(marker) \(marker) \(body)",
            "\(marker) \(body)\n\(marker) struct Other {}",
            "#if false\n\(marker) \(body)\n#endif",
            "\(marker) struct Choose { static func callAsFunction() {} }",
            "\(marker) struct Choose { func callAsFunction() {}; func callAsFunction(_: Int) {} }"
        ] {
            #expect(throws: Invalid.self) { try verify(source) }
        }
    }

    @Test func generatedNamesRejectCollisionsAndSourceInjection() {
        #expect(swiftMember("transferAt42"))
        #expect(swiftType("Route"))
        for member in ["all", "init", "self", "class", "struct", "let", "var", "if", "repeat", "a\n", "a; fatalError()"] {
            #expect(!swiftMember(member), "\(member)")
        }
        for name in ["Self", "Any", "Trait", "SpecScenario", "Other.Code", "Code\nimport Fake"] {
            #expect(!swiftType(name), "\(name)")
        }
    }
}
