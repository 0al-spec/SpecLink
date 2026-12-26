import CatalogModel
import Foundation
import SpecEvidence
import SwiftParser

/// The trial has two runtime criteria and one preparation criterion. Only a
/// matching Swift Testing case or a compiler diagnostic supplies a result.
struct RouteContractReport: Encodable {
    let mode = "provider_reported"
    let trial: Catalog.Trial
    let passport: Catalog.Passport
    let anchor: Catalog.Anchor
    let binding, admission, catalogDigest, xunitDigest, packageDigest: String
    let sources: [String: String]
    let links: [Link]
    let findings: [Finding]
    let compiler: [Typecheck]
    let criteria: [String: CheckState]

    init(package: Data, xunit: Data, compiler directory: URL) throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        let example = root.appendingPathComponent("Examples/RouteContracts")
        func read(_ name: String) throws -> Data { try Data(contentsOf: example.appendingPathComponent(name)) }
        let bytes = try Data(contentsOf: root.appendingPathComponent("Sources/RouteContracts/Catalog.json"))
        let expected = try CatalogProjection.trial(workspace: root.appendingPathComponent(".specgraph-workspace"),
                                                   passport: read("passport.json"), mapping: read("mapping.json"))
        try CatalogProjection.verify(bytes, against: expected)
        let catalog = try Catalog.read(bytes)
        guard let trial = catalog.trial, trial.node == "SPECLINK-SPEC-0026",
              catalog.sites[0].criteria.sorted() == ["eligible-result", "known-request", "required-bindings"] else {
            throw Catalog.Problem("Expected the three Route contract criteria for SPECLINK-SPEC-0026")
        }
        self.trial = trial
        admission = trial.admission
        passport = catalog.passport
        anchor = catalog.sites[0].anchor
        binding = catalog.sites[0].binding
        catalogDigest = catalog.digest
        xunitDigest = Catalog.sha256(xunit)
        packageDigest = Catalog.sha256(package)

        var indexed: [Link] = []
        var digests: [String: String] = [:]
        for member in try PackageSources.routeContracts(package, repository: root) {
            let input = try Data(contentsOf: root.appendingPathComponent(member.path))
            digests[member.path] = Catalog.sha256(input)
            guard let text = String(data: input, encoding: .utf8) else {
                throw Catalog.Problem("Invalid UTF-8 in \(member.path)")
            }
            let tree = Parser.parse(source: text)
            guard !tree.hasError else { throw Catalog.Problem("Syntax error in \(member.path)") }
            let index = Index(catalog: catalog, file: member.path, tree: tree)
            index.walk(tree)
            guard index.problems.isEmpty else { throw Catalog.Problem(index.problems.joined(separator: "\n")) }
            // Test doubles deliberately propose invalid choices. They cannot bind the production site.
            if member.isTest {
                indexed += index.links.filter { $0.kind == "verifies" }
            } else {
                guard index.links.allSatisfy({ $0.kind == "scope" }) else {
                    throw Catalog.Problem("Unexpected Route implementation link")
                }
                indexed += index.links
            }
        }
        try validateSourceLinks(indexed, catalog: catalog)
        guard indexed.filter({ $0.kind == "scope" }).count == 1,
              anchor.module == "RouteContracts" else {
            throw Catalog.Problem("Expected one checked Route implementation")
        }
        links = indexed
        sources = digests
        let results = try testFindings(catalog: catalog, links: indexed, xunit: xunit, module: "RouteContractTests")
        // Independently pin the pilot's required selectors, including module and argument list.
        let selectors = [
            "RouteSpec.preservesOrder": "RouteContractTests.selectionFollowsRequestOrderAndPreservesRepeatedCandidates()",
            "RouteSpec.noPath": "RouteContractTests.completeRequestWithoutAnEligibleCandidateReturnsNoPath()",
            "RouteSpec.skipsBody": "RouteContractTests.unknownRoadAfterAnOpenCandidateRecordsEntryAndSkipsBody()",
            "RouteSpec.rejectsUnknown": "RouteContractTests.unknownRoadAlsoRejectsAnImpassableCandidate()",
            "RouteSpec.frozenSnapshot": "RouteContractTests.liveClosureAfterCaptureDoesNotInvalidateTheOriginalChoice()",
            "RouteSpec.rejectsIneligible": "RouteContractTests.postconditionWithholdsClosedAndImpassableChoices()",
            "RouteSpec.rejectsWrongChoice": "RouteContractTests.postconditionWithholdsLaterChoiceAndFalseAbsenceForTheSameRequest()",
        ]
        let postconditions: Set<String> = ["RouteSpec.rejectsIneligible", "RouteSpec.rejectsWrongChoice"]
        guard results.count == selectors.count,
              Set(results.map(\.obligation)) == Set(selectors.keys),
              results.allSatisfy({ result in
                  let expected = postconditions.contains(result.obligation) ? "eligible-result" : "known-request"
                  return result.test == selectors[result.obligation] && result.criterion == expected
              }) else {
            throw Catalog.Problem("Incomplete or substituted Route test binding")
        }
        findings = results
        let control = "Tests/RouteContractTests/BoundRules.swift"
        guard let baseline = digests[control] else {
            throw Catalog.Problem("Missing compiler control in RouteContractTests")
        }
        compiler = try Typecheck.probes(in: directory, expectedSource: baseline)
        var states: [String: CheckState] = ["required-bindings": .passed]
        for criterion in ["known-request", "eligible-result"] {
            let checks = results.filter { $0.criterion == criterion }
            states[criterion] = [.failed, .ambiguous, .skipped, .noResult, .passed].first { state in
                checks.contains { $0.status == state }
            }
        }
        criteria = states
    }

    struct Typecheck: Encodable {
        let criterion = "required-bindings"
        let name, sourceDigest, diagnosticDigest: String
        let exitCode: Int
        let outcome: String

        static func probes(in directory: URL, expectedSource: String) throws -> [Self] {
            func bytes(_ path: String) throws -> Data { try Data(contentsOf: directory.appendingPathComponent(path)) }
            let baseline = try bytes("Contract.swift")
            guard Catalog.sha256(baseline) == expectedSource else {
                throw Catalog.Problem("Compiler control differs from the indexed BoundRules.swift")
            }
            let lines = String(decoding: baseline, as: UTF8.self).components(separatedBy: "\n")
            return try ["Contract", "requires", "ensures"].map { name in
                let control = name == "Contract"
                let source = try bytes(name + ".swift")
                let log = try bytes(name + ".log")
                let exitCode = control ? 0 : 1
                guard try bytes(name + ".exit") == Data("\(exitCode)\n".utf8) else {
                    throw Catalog.Problem("Unexpected swiftc exit for \(name)")
                }
                if control {
                    guard !String(decoding: log, as: UTF8.self).contains("error:") else {
                        throw Catalog.Problem("Control consumer failed to typecheck")
                    }
                } else {
                    let remaining = lines.filter { !$0.contains("var \(name):") }
                    let expected = "type 'BoundRules' has no member '\(name)'"
                    let text = String(decoding: log, as: UTF8.self)
                    let errors = text.split(separator: "\n").filter { $0.contains(": error: ") }
                    let path = directory.resolvingSymlinksInPath().appendingPathComponent(name + ".swift").path
                    guard remaining.count + 1 == lines.count,
                          source == Data(remaining.joined(separator: "\n").utf8),
                          text.contains(path + ":"), !errors.isEmpty, errors.allSatisfy({ $0.contains(expected) }) else {
                        throw Catalog.Problem("Missing or unrelated swiftc rejection for \(name)")
                    }
                }
                return Self(name: name, sourceDigest: Catalog.sha256(source), diagnosticDigest: Catalog.sha256(log),
                            exitCode: exitCode, outcome: control ? "typechecked" : "unbound_rule_rejected")
            }
        }
    }
}
