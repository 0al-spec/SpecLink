import Crypto
import Foundation

/// The host builds a snapshot. Application targets import only its typed Swift projection.
public struct Catalog: Equatable, Sendable {
    public struct Port: Codable, Equatable, Sendable {
        public let capability, name, interface: String
    }
    public struct Anchor: Codable, Equatable, Sendable {
        public let repository, revision, language, module, path, symbol: String
    }
    public struct Site: Codable, Equatable, Sendable {
        public let name, binding, element, probe: String
        public let anchor: Anchor
        public let code: UInt32
        public let criteria: [String]
        public let requires: [String]
        var stem: String { name.prefix(1).uppercased() + name.dropFirst() }
        var dependencyType: String { stem + "Dependencies" }
        var sourceType: String { stem + "Source" }
    }
    public struct Obligation: Codable, Equatable, Sendable {
        public let name, criterion: String
        public let code: UInt32
    }
    public struct Problem: Error, CustomStringConvertible {
        public let description: String
        public init(_ description: String) { self.description = description }
    }
    public struct Contract: Codable, Equatable, Sendable {
        public let provider, reference, workspace, node, scenario, revision: String
        public init(reference: String, workspace: String, node: String, scenario: String, revision: String) {
            self.provider = "specgraph"
            self.reference = reference
            self.workspace = workspace
            self.node = node
            self.scenario = scenario
            self.revision = revision
        }
    }
    public struct Passport: Codable, Equatable, Sendable {
        public let id, feature, version, digest: String
        public init(id: String, feature: String, version: String, digest: String) {
            self.id = id
            self.feature = feature
            self.version = version
            self.digest = digest
        }
    }
    public struct NativeBinding: Codable, Equatable, Sendable {
        public let profile, capabilitiesDigest: String
    }
    /// A draft exercise cannot enter the reviewed-contract or admission paths.
    public struct Trial: Codable, Equatable, Sendable {
        /// The node's pinned lifecycle phase. Even a reviewed node leaves admission unevaluated.
        public enum ReviewState: String, Codable, Sendable {
            case specified, linked, reviewed
        }
        public struct Pointer: Codable, Equatable, Sendable {
            public let id, pointer: String
            public let scenarios: [String]
        }
        public let reference, workspace, node, scenario, revision: String
        public let reviewState: ReviewState
        public let gateState, admission: String
        public let profile, mappingDigest: String
        public let pointers: [Pointer]

        package init(_ pin: Contract, reviewState: ReviewState, profile: String,
                     mappingDigest: String, pointers: [Pointer]) {
            self.reference = pin.reference
            self.workspace = pin.workspace
            self.node = pin.node
            self.scenario = pin.scenario
            self.revision = pin.revision
            self.profile = profile
            self.mappingDigest = mappingDigest
            self.pointers = pointers
            self.reviewState = reviewState
            self.gateState = "none"
            self.admission = "not_evaluated"
        }
    }
    // Only read(_:) can create a usable catalog. Decoding an unchecked wire
    // document must never bypass validation or lose the digest of its bytes.
    private struct Snapshot: Codable, Equatable, Sendable {
        let version: Int
        let namespace, mode: String
        let sites: [Site]
        let ports: [Port]
        let obligations: [Obligation]
        let passport: Passport
        let contract: Contract?
        let client: ClientBinding?
        let native: NativeBinding?
        var trial: Trial? = nil
    }
    private let snapshot: Snapshot
    public let digest: String
    public var version: Int { snapshot.version }
    public var namespace: String { snapshot.namespace }
    public var mode: String { snapshot.mode }
    public var sites: [Site] { snapshot.sites }
    public var ports: [Port] { snapshot.ports }
    public var obligations: [Obligation] { snapshot.obligations }
    public var passport: Passport { snapshot.passport }
    public var contract: Contract? { snapshot.contract }
    public var client: ClientBinding? { snapshot.client }
    public var native: NativeBinding? { snapshot.native }
    public var trial: Trial? { snapshot.trial }

    public static func sha256(_ data: Data) -> String {
        "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func isSHA256(_ value: String) -> Bool {
        value.hasPrefix("sha256:") && value.utf8.count == 71 &&
            value.dropFirst(7).allSatisfy { $0.isASCII && $0.isHexDigit && !$0.isUppercase }
    }

    public struct Mapping: Decodable, Sendable {
        public struct Key: Codable, Sendable {
            public let name: String
            public let code: UInt32
        }
        public let namespace, element, criterion: String
        public let site: Key
        public let obligations: [Key]
        public let ports: [Port]
        public let native: NativeBinding?
    }

    public static func snapshot(mapping: Mapping, contract: Contract?, passport: Passport,
                                binding: String, probe: String, anchor: Anchor, requires: [String],
                                client: ClientBinding? = nil) throws -> Data {
        let site = Site(name: mapping.site.name, binding: binding, element: mapping.element, probe: probe,
                        anchor: anchor, code: mapping.site.code, criteria: [mapping.criterion], requires: requires)
        let obligations = mapping.obligations.map {
            Obligation(name: $0.name, criterion: mapping.criterion, code: $0.code)
        }
        let native = mapping.native
        let value = Snapshot(version: native != nil ? 5 : (client == nil ? 3 : (client?.owner == nil ? 4 : 7)), namespace: mapping.namespace,
                            mode: native != nil ? "specgraph_native" : (client == nil ? "pinned" : "passport_local"),
                            sites: [site], ports: mapping.ports.filter { requires.contains($0.capability) },
                            obligations: obligations, passport: passport, contract: contract, client: client, native: native)
        return try encode(value)
    }

    package struct TrialMapping: Codable {
        package let profile, namespace, element: String
        package let site: Mapping.Key
        package let pointers: [Trial.Pointer]
        package let obligations: [Obligation]
        package let ports: [Port]
    }

    package static func trialSnapshot(mapping: TrialMapping, trial: Trial, passport: Passport,
                                      binding: String, probe: String, anchor: Anchor, criteria: [String]) throws -> Data {
        let site = Site(name: mapping.site.name, binding: binding, element: mapping.element, probe: probe,
                        anchor: anchor, code: mapping.site.code, criteria: criteria,
                        requires: mapping.ports.map(\.capability))
        return try encode(Snapshot(version: 6, namespace: mapping.namespace, mode: "specgraph_trial",
                                   sites: [site], ports: mapping.ports, obligations: mapping.obligations,
                                   passport: passport, contract: nil, client: nil, native: nil, trial: trial))
    }

    private static func encode(_ value: Snapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        let bytes = try encoder.encode(value) + Data([10])
        _ = try read(bytes)
        return bytes
    }

    public static func read(_ data: Data) throws -> Self {
        let snapshot = try CheckedJSON.decode(Snapshot.self, from: data)
        let value = Catalog(snapshot: snapshot, digest: sha256(data))
        try value.validate()
        return value
    }

    private func validate() throws {
        guard sites.count == 1, Self.isSHA256(passport.digest),
              [passport.id, passport.feature, passport.version].allSatisfy({ !$0.isEmpty }) else {
            throw Problem("Expected one site and valid passport identity")
        }
        if let trial {
            let scenarios = trial.pointers.flatMap(\.scenarios)
            guard version == 6, mode == "specgraph_trial", contract == nil, client == nil, native == nil,
                  trial.profile == "specgraph_trial_v1", Self.isSHA256(trial.mappingDigest),
                  trial.pointers.map(\.id) == sites[0].criteria,
                  trial.pointers.enumerated().allSatisfy({ index, item in
                      item.pointer == "/acceptance/\(index)" && !item.scenarios.isEmpty
                  }),
                  Set(scenarios).count == scenarios.count, scenarios.contains(trial.scenario),
                  !scenarios.contains(""),
                  trial.gateState == "none", trial.admission == "not_evaluated",
                  [trial.reference, trial.workspace, trial.node, trial.scenario].allSatisfy({ !$0.isEmpty }),
                  Self.isSHA256(trial.revision), Set(sites[0].criteria).count == sites[0].criteria.count,
                  Set(sites[0].requires) == Set(ports.map(\.capability)) else {
                throw Problem("Expected a revision-pinned trial with unique criteria")
            }
        } else {
            guard sites[0].criteria.count == 1 else { throw Problem("Expected one site criterion") }
        }
        switch (version, mode, contract, client, native) {
        case (6, "specgraph_trial", nil, nil, nil) where trial != nil:
            break
        case (3, "pinned", let contract?, nil, nil),
             (5, "specgraph_native", let contract?, nil, .some):
            if let native {
                guard native.profile == "bdd_scenarios_v1", Self.isSHA256(native.capabilitiesDigest),
                      Set(sites[0].requires) == Set(ports.map(\.capability)) else {
                    throw Problem("Invalid native scenario capability binding")
                }
            }
            guard contract.provider == "specgraph",
                  [contract.reference, contract.workspace, contract.node, contract.scenario].allSatisfy({ !$0.isEmpty }),
                  Self.isSHA256(contract.revision) else { throw Problem("Invalid contract identity") }
        case (4, "passport_local", nil, let client?, nil), (7, "passport_local", nil, let client?, nil):
            guard (version == 7) == (client.owner != nil) else { throw Problem("Unexpected binding-owner version") }
            try client.validate(site: sites[0], names: Set(sites.map(\.name) + obligations.map(\.name)))
        default: throw Problem("Expected either a pinned SpecGraph contract or a local passport binding")
        }
        let anchor = sites[0].anchor
        guard anchor.language == "swift", [anchor.repository, anchor.revision, anchor.module,
              anchor.path, anchor.symbol].allSatisfy({ !$0.isEmpty }) else {
            throw Problem("Expected a complete Swift source anchor.")
        }
        guard RepositoryPath.isCanonical(anchor.path) else {
            throw Problem("Expected a canonical repository-relative Swift anchor path.")
        }
        let names = sites.map(\.name) + obligations.map(\.name) + (client?.owner.map { [$0.name] } ?? [])
        let codes = sites.map(\.code) + obligations.map(\.code) + (client?.owner.map { [$0.code] } ?? [])
        func identifier(_ name: String) -> Bool {
            guard let first = name.first, first.isLetter else { return false }
            return name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
        }
        guard identifier(namespace), names.allSatisfy(identifier),
              Set(names).count == names.count, Set(codes).count == codes.count,
              !codes.contains(0) else {
            throw Problem("Invalid or duplicate catalog identifier or code.")
        }
        let portIDs = Set(ports.map(\.capability))
        var typeNames = sites.flatMap { [$0.dependencyType, $0.sourceType] }
        if let owner = client?.owner {
            let entry = owner.anchor
            guard let client, ports.isEmpty, sites[0].requires.isEmpty, !owner.element.isEmpty,
                  !client.roles.contains(where: { $0.element == owner.element || $0.anchor.symbol == owner.typeName }),
                  !["decisionRole", "consumerRole", "outputRole"].contains(owner.name),
                  entry.repository == anchor.repository, entry.revision == anchor.revision,
                  entry.module == anchor.module, entry.language == "swift", RepositoryPath.isCanonical(entry.path),
                  entry.symbol == owner.typeName + ".callAsFunction", identifier(owner.typeName),
                  ![namespace, namespace + "Flow", "DecisionFlow", "DecisionRecording", "SpecLink", "SpecSite"].contains(owner.typeName),
                  !owner.port.capability.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  identifier(owner.port.name), identifier(owner.port.interface), identifier(owner.inputMember) else {
                throw Problem("Expected a distinct local binding owner with a Swift call anchor and one read port")
            }
            typeNames += [owner.stem + "Dependencies", owner.stem + "Source"]
        }
        guard portIDs.count == ports.count, !portIDs.contains(""),
              Set(ports.map(\.name)).count == ports.count,
              ports.allSatisfy({ identifier($0.name) && identifier($0.interface) }),
              Set(typeNames).count == typeNames.count, Set(typeNames).isDisjoint(with: names),
              sites.allSatisfy({ Set($0.requires).count == $0.requires.count &&
                  Set($0.requires).isSubset(of: portIDs) }) else {
            throw Problem("Missing, duplicate or invalid capability binding.")
        }
        let criteria = Set(sites.flatMap(\.criteria))
        guard !sites.isEmpty, !obligations.isEmpty,
              sites.allSatisfy({ !$0.binding.isEmpty && !$0.element.isEmpty &&
                !$0.probe.isEmpty && !$0.criteria.isEmpty && !$0.criteria.contains("") }),
              obligations.allSatisfy({ criteria.contains($0.criterion) }) else {
            throw Problem("Missing site, probe, binding, or referenced criterion.")
        }
    }

    private func dependencies(for site: Site) -> String {
        // read(_:) has already validated that every requirement resolves to a unique port.
        let fields = site.requires.map { key in ports.first { $0.capability == key }! }
        return Self.dependencies(fields, source: site.sourceType, type: site.dependencyType)
    }

    static func dependencies(_ fields: [Port], source: String, type: String, access: String = "public ") -> String {
        let parameters = fields.map { "`\($0.name)`: any `\($0.interface)`" }.joined(separator: ", ")
        var lines = ["    \(access)protocol \(source) {"]
        for port in fields {
            lines.append("        var `\(port.name)`: any `\(port.interface)` { get }")
        }
        lines.append("    }")
        lines.append("    \(access)struct \(type): Sendable {")
        for port in fields {
            lines.append("        \(access)let `\(port.name)`: any `\(port.interface)`")
        }
        lines.append("        \(access)init(\(parameters)) {")
        for port in fields {
            lines.append("            self.`\(port.name)` = `\(port.name)`")
        }
        lines.append("        }")
        lines.append("        \(access)init(from source: some \(source)) {")
        for port in fields {
            lines.append("            self.`\(port.name)` = source.`\(port.name)`")
        }
        lines.append("        }")
        lines.append("    }")
        return lines.joined(separator: "\n")
    }

    public var generatedSource: String {
        let header = "// Generated from Catalog.json. Do not edit.\nimport SpecLink\npublic enum `\(namespace)` {"
        let declarations = sites.map { "    public static let \u{60}\($0.name)\u{60} = SpecSite(code: \($0.code), catalogDigest: \"\(digest)\")" }
        let tests = obligations.map { "    public static let \u{60}\($0.name)\u{60} = TestObligation(code: \($0.code), catalogDigest: \"\(digest)\")" }
        let roles = client?.declarations(digest: digest) ?? []
        var lines = [header] + declarations + tests + roles + sites.map(dependencies)
        if let owner = client?.owner {
            lines.append("    public static let \u{60}\(owner.name)\u{60} = SpecSite(code: \(owner.code), catalogDigest: \"\(digest)\")")
            lines.append(Self.dependencies([owner.port], source: owner.stem + "Source", type: owner.stem + "Dependencies", access: ""))
        }
        return (lines + ["}", ""]).joined(separator: "\n")
    }
}
