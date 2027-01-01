import CatalogModel
import Foundation
import SpecEvidence
import SwiftParser
import SwiftSyntax

enum ClientCommand: String {
    case flow = "--emit-flow"
    case checks = "--emit-consumer-checks"
    case capture = "--client-snapshot"
    case report = "--client-report"

    func run(_ arguments: [String], encoder: JSONEncoder) throws {
        let usage = "spec-index --emit-flow ROOT PACKAGE_DESCRIPTION CATALOG MAPPING OUTPUT"
        if self == .flow && arguments.dropFirst(2) == ["--help"] {
            print("""
            \(usage)
            Resolve the catalog's decision, consumer and output functions in the selected SwiftPM target.
            Read the request and decision from decision argument 1 and result, input from consumer argument 1,
            and output from the output result. The mapping selects the input member and binding port.
            Check the named catalog and mapping against ROOT/passport.json and ROOT/plan.json.

            Optional v7 binding declarations (replace the example symbols with your catalog and input):
              @Consumes(GateSpec.consumerRole, input: \\GateCommand.access)
              @Produces(GateSpec.outputRole)
            These check pinned source declarations and the projection. They record no runtime events.

            From a prepared BoundDispatch client directory:
              swift package describe --type json > package.json
              spec-index --emit-flow . package.json Catalog.json mapping.json Sources/ParcelKit/Flow.generated.swift
            Refresh the package description before regenerating. Compile with SwiftPM to check the wiring.
            """)
            return
        }
        let checksUsage = "spec-index --emit-consumer-checks ROOT PACKAGE_DESCRIPTION CATALOG CASES OUTPUT"
        if self == .checks && arguments.dropFirst(2) == ["--help"] {
            print("""
            \(checksUsage)
            Generate four Swift Testing checks for a local v7 client with @Consumes and @Produces.
            Supply CASES JSON with criterion, binding, context {member, values} and expectations
            [{decision, consumerResult, output}]. Use two distinct strings and two distinct cases per type.
            The input must have two stored let properties, one decision and one String.
            Write a .swift file for the test target and refresh the SwiftPM description before testing.
            """)
            return
        }
        let count = switch self { case .capture: 5; case .report, .flow, .checks: 7 }
        guard arguments.count == count else {
            if self == .checks { throw Catalog.Problem("Usage: \(checksUsage)") }
            throw Catalog.Problem(self == .flow ? "Usage: \(usage)"
                : "Expected ROOT PACKAGE_DESCRIPTION CATALOG [SNAPSHOT XUNIT]")
        }
        func read(_ index: Int) throws -> Data { try Data(contentsOf: URL(fileURLWithPath: arguments[index])) }
        let root = URL(fileURLWithPath: arguments[2]).standardizedFileURL.resolvingSymlinksInPath()
        let catalog = try Catalog.read(read(4))
        guard let client = catalog.client else { throw Catalog.Problem("Expected a client catalog") }
        func declared(_ path: String) throws -> Data {
            guard try RepositoryPath.relative(path, to: root) == path else {
                throw Catalog.Problem("Aliased client declaration")
            }
            return try Data(contentsOf: root.appendingPathComponent(path))
        }
        let description = try read(3)
        let mapping: Data
        let roles: [Catalog.ClientBinding.Role]
        switch self {
        case .flow:
            mapping = try read(5)
            roles = client.roles
        case .capture, .report, .checks:
            mapping = try declared("mapping.json")
            roles = client.owner == nil ? [client.consumer, client.output] : client.roles
        }
        guard Catalog.sha256(mapping) == client.mappingDigest else { throw Catalog.Problem("Flow mapping digest mismatch") }
        let projection = try CatalogProjection.local(passport: declared("passport.json"),
            plan: declared("plan.json"), mapping: mapping)
        guard Catalog.sha256(projection) == catalog.digest else { throw Catalog.Problem("Stale local binding") }
        let scenarios = try ClientScenarios.read(root: root, catalog: catalog)
        let input = try ClientSources(root: root, description: description, catalog: catalog, roles: roles,
                                      collectImplementation: self == .checks, scenarios: scenarios)
        if self == .flow {
            let adapter = try catalog.decisionAdapter(mapping: mapping, source: input.flowTypes(catalog))
            try writeFlow(adapter, to: URL(fileURLWithPath: arguments[6]))
            return
        }

        // Keep the opt-in signature boundary identical across emission, capture and replay.
        if client.owner != nil && self != .checks { _ = try input.flowTypes(catalog) }

        // A snapshot always uses the exact catalog being built, even if another file was passed.
        var sources = input.sources
        sources["Package.swift"] = Catalog.sha256(try declared("Package.swift"))
        sources["Catalog.json"] = Catalog.sha256(try declared("Catalog.json"))
        guard sources["Catalog.json"] == catalog.digest else { throw Catalog.Problem("Different build catalog") }
        if self == .checks {
            let source = try input.consumerChecks(catalog: catalog, cases: read(5))
            try writeGeneratedSwift(source, marker: checksMarker, to: URL(fileURLWithPath: arguments[6]))
            return
        }
        let snapshot = ClientSnapshot(catalogDigest: catalog.digest, packageDigest: Catalog.sha256(description),
                                      sources: sources, links: input.links, explicitRoles: input.explicitRoles,
                                      scenarioLinks: input.scenarioLinks, scenarioSources: scenarios?.sources)
        let bytes = try encoder.encode(snapshot) + Data([10])
        if self == .capture {
            FileHandle.standardOutput.write(bytes)
        } else {
            guard try read(5) == bytes else { throw Catalog.Problem("Client source or binding changed during testing") }
            let report = try ClientTestReport(catalog: catalog, links: snapshot.links,
                                              sourceDigest: Catalog.sha256(bytes), xunit: read(6))
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
        }
    }
}

/// A local before/after check. The launcher supplies the fresh SwiftPM
/// description and xUnit file for this attempt.
struct ClientSnapshot: Encodable {
    let schemaVersion = 1
    let catalogDigest, packageDigest: String
    let sources: [String: String]
    let links: [Link]
    let explicitRoles: [ExplicitRole]?
    let scenarioLinks: [ScenarioLink]?
    let scenarioSources: [String: String]?
}

struct ClientSources {
    let links: [Link]
    let scenarioLinks: [ScenarioLink]?
    let explicitRoles: [ExplicitRole]?
    let sources: [String: String]
    private(set) var ownerSignature: (argument: String, result: String, canThrow: Bool)?
    private(set) var functions: [String: [FunctionDeclSyntax]] = [:]
    private(set) var conditionalFunctions: [String: String] = [:]

    private(set) var implementationFiles: [SourceFileSyntax] = []

    init(root: URL, description: Data, catalog: Catalog, roles: [Catalog.ClientBinding.Role],
         collectImplementation: Bool = false, scenarios: ClientScenarios? = nil) throws {
        let members = try PackageSources.client(description, catalog: catalog, repository: root)
        var sources: [String: String] = [:]
        var links: [Link] = []
        var scenarioLinks: [ScenarioLink] = []
        var declarations: [String: [String]] = [:]
        var markers: [ExplicitRole] = []
        var owners: [FunctionDeclSyntax] = []
        let surface = catalog.client?.owner.map { OwnerDeclaration($0) }
        for member in members {
            let bytes = try Data(contentsOf: root.appendingPathComponent(member.path))
            sources[member.path] = Catalog.sha256(bytes)
            guard let text = String(data: bytes, encoding: .utf8) else { throw Catalog.Problem("Invalid UTF-8 source") }
            let tree = Parser.parse(source: text)
            guard !tree.hasError else { throw Catalog.Problem("Syntax error in \(member.path)") }
            let index = Index(catalog: catalog, file: member.path, tree: tree,
                              scenarios: member.isTest ? scenarios : nil)
            index.walk(tree)
            guard index.problems.isEmpty else {
                throw Catalog.Problem(index.problems.joined(separator: "\n"))
            }
            guard index.links.allSatisfy({ ($0.kind == "verifies") == member.isTest }) else {
                throw Catalog.Problem("Invalid declaration or target for a link in \(member.path)")
            }
            markers += index.explicitRoles
            links += index.links
            scenarioLinks += index.scenarioLinks
            if !member.isTest {
                if collectImplementation { implementationFiles.append(tree) }
                owners += index.ownerCalls
                surface?.walk(tree)
                for name in conditionalNames(in: tree.statements) {
                    conditionalFunctions[name] = member.path
                }
                for (name, declaration) in index.topLevelFunctions {
                    declarations[name, default: []].append(member.path)
                    if roles.contains(where: { $0.anchor.symbol == name }) {
                        functions[name, default: []].append(declaration)
                    }
                }
            }
        }
        try validateSourceLinks(links, catalog: catalog)
        if let owner = catalog.client?.owner {
            guard surface?.hasUniqueOwner == true, owners.count == 1, let method = owners.first else {
                throw Catalog.Problem("Expected one declaration of \(owner.anchor.symbol)")
            }
            let sig = method.signature
            guard method.genericParameterClause == nil, method.genericWhereClause == nil, method.attributes.isEmpty,
                  method.modifiers.allSatisfy({ ["internal", "public", "package"].contains($0.name.text) }),
                  sig.effectSpecifiers?.asyncSpecifier == nil, sig.parameterClause.parameters.count == 1,
                  let argument = sig.parameterClause.parameters.first, argument.firstName.text == "_",
                  argument.attributes.isEmpty, argument.modifiers.isEmpty, argument.defaultValue == nil,
                  argument.ellipsis == nil, let result = sig.returnClause?.type else {
                throw Catalog.Problem("Expected one synchronous unary binding method \(owner.anchor.symbol)")
            }
            ownerSignature = (argument.type.trimmedDescription, result.trimmedDescription, sig.effectSpecifiers?.throwsClause != nil)
        }
        guard links.filter({ $0.kind == "scope" || $0.kind == "implements" }).count == 1 else {
            throw Catalog.Problem("Expected one linked decision site")
        }
        for role in roles {
            guard declarations[role.anchor.symbol] == [role.anchor.path] else {
                throw Catalog.Problem("Missing or ambiguous declaration for \(role.element) at \(role.anchor.path):\(role.anchor.symbol)")
            }
        }
        self.explicitRoles = markers.isEmpty ? nil : markers
        self.links = links
        self.scenarioLinks = scenarioLinks.isEmpty ? nil : scenarioLinks
        if let scenarios {
            guard sources[scenarios.projection.declarationPath] == scenarios.projection.declarationDigest else {
                throw Catalog.Problem("Scenario source changed during indexing")
            }
            // xUnit identifies tests by module and function, without the declaration's file.
            for scenario in scenarioLinks {
                guard links.allSatisfy({ link in
                    link.kind != "verifies" || link.symbol != scenario.symbol ||
                    (link.path, link.line, link.column) == (scenario.path, scenario.line, scenario.column)
                }) else {
                    throw Catalog.Problem("Ambiguous scenario and obligation test name: \(scenario.symbol)")
                }
            }
        }
        self.sources = sources
    }
}
