import CryptoKit
import FeaturePassport
import Foundation

/// The reviewed contract authorizes the adapter and the observation boundary.
/// A digest in the selection only pins the bytes chosen for that contract.
private struct Contract: Decodable {
    let profile, passport, passportID, criterion, binding, probe: String
    let code: UInt32
    let owner, device, host, member, shape: String
    let requiredLevel, level, event: String
    let attributes: [String]
    let roles: [String: String]
}

private let selectionKeys: Set<String> = [
    "profile", "passportDigest", "criterion", "binding", "probe", "owner", "device", "host", "member", "shape"
]
private let contractKeys = selectionKeys.subtracting(["passportDigest"]).union([
    "passport", "passportID", "code", "requiredLevel", "level", "event", "attributes", "roles"
])

private func rows<T: Decodable>(_ type: T.Type, data: Data, keys: Set<String>) throws -> [T] {
    guard let objects = try checkMembers(data) as? [[String: Any]], !objects.isEmpty,
          objects.allSatisfy({ Set($0.keys) == keys }) else {
        throw Problem("Unsupported or missing outcome declaration fields")
    }
    do { return try JSONDecoder().decode([T].self, from: data) }
    catch { throw Problem("Invalid outcome declaration type") }
}

struct OutcomeBinding {
    let code: UInt32
    let passportDigest, criterion, binding, probe, level: String
    let namespace, owner, device, host, member: String
    let bound: Bool

    static func load(bindings: Data, contracts: Data, passports: [Data]) throws -> [Self] {
        let selections = try rows([String: String].self, data: bindings, keys: selectionKeys)
        let reviewed = try rows(Contract.self, data: contracts, keys: contractKeys)
        guard reviewed.count == selections.count, passports.count == reviewed.count,
              Set(reviewed.map(\.profile)).count == reviewed.count else {
            throw Problem("Expected one binding and passport per reviewed contract")
        }
        var names = reservedTypes
        var codes = Set<UInt32>(), paths = Set<String>(), ids = Set<String>()
        return try zip(reviewed, passports).map { contract, bytes in
            let row = try only(selections, where: { $0["profile"] == contract.profile }, label: "profile")
            guard validKebab(contract.profile), contract.code > 0, codes.insert(contract.code).inserted,
                  contract.passport.range(of: #"^[A-Za-z0-9_-]+/passport\.json\z"#, options: .regularExpression) != nil,
                  paths.insert(contract.passport.lowercased()).inserted,
                  ids.insert(contract.passportID).inserted else {
                throw Problem("Invalid or duplicate contract profile, site code, passport path or identity")
            }
            let namespace = try swiftNamespace(contract.binding)
            for name in [namespace, contract.owner, contract.device, contract.host] {
                guard validType(name), names.insert(name).inserted else {
                    throw Problem("Unsafe or duplicate Swift type name")
                }
            }
            guard validMember(contract.member), ["request", "bound"].contains(contract.shape),
                  row["owner"] == contract.owner, row["device"] == contract.device, row["host"] == contract.host,
                  row["member"] == contract.member, row["shape"] == contract.shape else {
                throw Problem("Adapter mismatch or unsupported entry")
            }
            guard validID(contract.criterion), validID(contract.probe),
                  row["criterion"] == contract.criterion, row["binding"] == contract.binding,
                  row["probe"] == contract.probe else { throw Problem("Contract mismatch") }
            let digest = "sha256:" + SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            guard row["passportDigest"] == digest else { throw Problem("Stale passport digest") }
            try checkMembers(bytes)
            guard try PassportValidator().validate(bytes).isEmpty else { throw Problem("Invalid FeaturePassport") }
            let passport = try JSONDecoder().decode(Passport.self, from: bytes)
            try passport.validate(contract)
            return Self(code: contract.code, passportDigest: digest, criterion: contract.criterion,
                        binding: contract.binding, probe: contract.probe, level: contract.level,
                        namespace: namespace, owner: contract.owner, device: contract.device,
                        host: contract.host, member: contract.member, bound: contract.shape == "bound")
        }
    }
}

private extension Passport {
    func validate(_ contract: Contract) throws {
        guard metadata.passport_id == contract.passportID else { throw Problem("Foreign passport") }
        let implementation = spec.implementation
        let criterion = try only(spec.intent.acceptance_criteria, where: { $0.id == contract.criterion }, label: "criterion")
        let binding = try only(implementation.bindings, where: { $0.id == contract.binding }, label: "binding")
        let probe = try only(spec.evidence.probes, where: { $0.id == contract.probe }, label: "probe")
        guard binding.acceptance_criteria_ids == [criterion.id], probe.required,
              Set(binding.element_ids).count == binding.element_ids.count,
              Set(probe.element_ids).isSubset(of: binding.element_ids) else {
            throw Problem("Expected a required probe bound to the selected criterion")
        }
        // A probe can be weaker than the target. Never substitute one level for the other.
        guard spec.evidence.required_level == contract.requiredLevel, probe.level == contract.level,
              probe.event == contract.event, !contract.roles.isEmpty,
              probe.element_ids.sorted() == contract.roles.keys.sorted(),
              Set(contract.attributes).count == contract.attributes.count,
              Set(contract.attributes).isSubset(of: probe.attributes ?? []) else {
            throw Problem("Wrong evidence level, event, attributes or effect elements")
        }
        var declarations = Set<String>()
        for id in probe.element_ids {
            let element = try only(implementation.elements, where: { $0.id == id }, label: "element \(id)")
            guard element.role == contract.roles[id], element.anchors.count == 1,
                  let anchor = element.anchors.first, anchor.language == "swift",
                  implementation.repositories.contains(where: { $0.name == anchor.repository }),
                  !anchor.module.isEmpty, !anchor.revision.isEmpty, !anchor.repository.isEmpty,
                  anchor.path.hasSuffix(".swift"), !anchor.symbol.isEmpty,
                  declarations.insert([anchor.repository, anchor.path, anchor.symbol].joined(separator: "\0")).inserted else {
                throw Problem("Wrong effect role or Swift anchor for \(id)")
            }
        }
    }
}

private let reservedTypes: Set<String> = [
    "Any", "Self", "Type", "Protocol", "SpecLink", "SpecSite", "TestObligation",
    "PerformDependencies", "PerformSource", "OutcomeResult", "OutcomeCheck", "OutcomeDevice",
    "OutcomeEntry", "AttemptError", "Input", "Output", "String", "UInt32", "Bool",
    "MainActor", "Sendable", "Error", "Void", "Never", "Swift", "OutcomeAvailability", "OutcomeError"
]

private func validMember(_ name: String) -> Bool {
    let reserved: Set<String> = [
        "prepare", "check", "perform", "class", "struct", "enum", "extension", "protocol", "init", "deinit",
        "actor", "associatedtype", "case", "fileprivate", "func", "import", "inout", "internal", "let",
        "open", "operator", "private", "public", "rethrows", "static", "subscript", "typealias", "var",
        "break", "catch", "continue", "default", "defer", "do", "else", "fallthrough", "for", "guard",
        "if", "in", "repeat", "return", "throw", "switch", "where", "while", "as", "false", "is",
        "nil", "self", "some", "super", "throws", "true", "try", "async", "await", "any", "package",
        "macro", "precedencegroup", "infix", "postfix", "prefix", "isolated", "nonisolated", "sending"
    ]
    return !reserved.contains(name) && name.range(of: #"^[a-z][A-Za-z0-9]*\z"#, options: .regularExpression) != nil
}

private func validKebab(_ id: String) -> Bool {
    id.range(of: #"^[a-z][a-z0-9]*(?:-[a-z][a-z0-9]*)*\z"#, options: .regularExpression) != nil
}

// Each lower-kebab segment starts with an ASCII letter. Uppercase exactly
// that letter; hyphens disappear.
private func swiftNamespace(_ id: String) throws -> String {
    guard validKebab(id) else {
        throw Problem("Expected an ASCII lower-kebab binding ID")
    }
    return id.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
}

private func validID(_ id: String) -> Bool {
    id.range(of: #"^[a-z][a-z0-9.-]*\z"#, options: .regularExpression) != nil
}

private func validType(_ name: String) -> Bool {
    name.range(of: #"^[A-Z][A-Za-z0-9]*\z"#, options: .regularExpression) != nil
}

private struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}

private func only<T>(_ values: [T], where matches: (T) -> Bool, label: String) throws -> T {
    let found = values.filter(matches)
    guard found.count == 1 else { throw Problem("Expected exactly one \(label)") }
    return found[0]
}

// Decode wire spellings exactly. Aliases such as elementIds never replace element_ids.
private struct Passport: Decodable {
    struct Metadata: Decodable { let passport_id: String }
    struct Criterion: Decodable { let id: String }
    struct Intent: Decodable { let acceptance_criteria: [Criterion] }
    struct Repository: Decodable { let name: String }
    struct Anchor: Decodable { let repository, revision, language, module, path, symbol: String }
    struct Element: Decodable { let id, role: String; let anchors: [Anchor] }
    struct Binding: Decodable { let id: String; let acceptance_criteria_ids, element_ids: [String] }
    struct Implementation: Decodable {
        let bindings: [Binding]
        let elements: [Element]
        let repositories: [Repository]
    }
    struct Probe: Decodable {
        let id, level, event: String
        let required: Bool
        let element_ids: [String]
        let attributes: [String]?
    }
    struct Evidence: Decodable { let required_level: String; let probes: [Probe] }
    struct Spec: Decodable { let intent: Intent; let implementation: Implementation; let evidence: Evidence }
    let metadata: Metadata
    let spec: Spec
}

// Foundation collapses duplicate keys. Every object member contributes exactly
// one colon outside JSON strings, even if an escaped spelling aliases another key.
@discardableResult
private func checkMembers(_ data: Data) throws -> Any {
    func count(_ value: Any) -> Int {
        if let object = value as? [String: Any] { return object.count + object.values.map(count).reduce(0, +) }
        if let array = value as? [Any] { return array.map(count).reduce(0, +) }
        return 0
    }
    let decoded = try JSONSerialization.jsonObject(with: data)
    var quoted = false, escaped = false, members = 0
    for byte in data {
        if escaped { escaped = false }
        else if quoted && byte == 92 { escaped = true }
        else if byte == 34 { quoted.toggle() }
        else if !quoted && byte == 58 { members += 1 }
    }
    guard members == count(decoded) else { throw Problem("Duplicate JSON member") }
    return decoded
}
