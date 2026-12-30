import CryptoKit
import FeaturePassport
import Foundation

enum Profile: String, CaseIterable { case gate, resume }

/// Only the reviewed sidecar names Swift types. Passport content is data, never source code.
struct OutcomeBinding {
    let profile: Profile
    let passportDigest, criterion, binding, probe, level: String

    let site = "perform"
    var code: UInt32 { profile == .gate ? 1 : 2 }
    let namespace, owner, request, device, reason: String

    static func load(bindings: URL, gate: URL, resume: URL) throws -> [Self] {
        let data = try Data(contentsOf: bindings)
        try checkMembers(data)
        let rows = try JSONDecoder().decode([[String: String]].self, from: data)
        let names = ["namespace", "owner", "request", "device", "reason"]
        let fields = Set(["profile", "passportDigest", "criterion", "binding", "probe"] + names)
        guard rows.count == Profile.allCases.count, rows.allSatisfy({ Set($0.keys) == fields }) else {
            throw Problem("Expected exactly two outcome bindings with only the supported fields")
        }
        let types = rows.flatMap { row in names.compactMap { row[$0] } }
        guard types.allSatisfy(validType), Set(types).count == types.count else {
            throw Problem("Unsafe or duplicate Swift type name")
        }
        return try Profile.allCases.map { profile in
            let row = try only(rows, where: { $0["profile"] == profile.rawValue }, label: "profile \(profile.rawValue)")
            guard let namespace = row["namespace"], let owner = row["owner"], let request = row["request"],
                  let device = row["device"], let reason = row["reason"] else { throw Problem("Missing Swift type") }
            guard ["criterion", "binding", "probe"].compactMap({ row[$0] }).allSatisfy(validID) else {
                throw Problem("Invalid local criterion, binding or probe ID")
            }
            let bytes = try Data(contentsOf: profile == .gate ? gate : resume)
            try checkMembers(bytes)
            guard try PassportValidator().validate(bytes).isEmpty else { throw Problem("Invalid FeaturePassport") }
            let digest = "sha256:" + SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            guard row["passportDigest"] == digest else { throw Problem("Stale passport digest") }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let passport = try decoder.decode(Passport.self, from: bytes)
            let spec = passport.spec
            let implementation = spec.implementation
            let criterion = try only(spec.intent.acceptanceCriteria, where: { $0.id == row["criterion"] }, label: "criterion")
            let binding = try only(implementation.bindings, where: { $0.id == row["binding"] }, label: "binding")
            let probe = try only(spec.evidence.probes, where: { $0.id == row["probe"] }, label: "probe")
            guard binding.acceptanceCriteriaIds == [criterion.id], probe.required,
                  Set(binding.elementIds).count == binding.elementIds.count,
                  Set(probe.elementIds).isSubset(of: binding.elementIds) else {
                throw Problem("Expected a required probe bound to the selected criterion")
            }
            // A projection may use less evidence than the declared outcome requires.
            // These are the only boundaries understood by the two hand-written observers.
            let roles: [String: String]
            switch profile {
            case .gate:
                guard passport.metadata.passportId == "fp.demo.ticket-gate", probe.level == "L6",
                      spec.evidence.requiredLevel == "L6", probe.event == "fp.feature.code_path.executed",
                      probe.attributes?.contains("gate_state") == true else { throw Problem("Expected the gate state probe") }
                roles = ["state": "composition"]
            case .resume:
                guard passport.metadata.passportId == "fp.speclink.player.resume", probe.level == "L7",
                      spec.evidence.requiredLevel == "L8", probe.event == "player.first-frame.presented" else {
                    throw Problem("Expected the first presentation probe")
                }
                roles = ["present": "observer", "record": "recorder"]
            }
            guard probe.elementIds.sorted() == roles.keys.sorted() else { throw Problem("Wrong effect elements") }
            for id in probe.elementIds {
                let element = try only(implementation.elements, where: { $0.id == id }, label: "element \(id)")
                guard element.role == roles[id], element.anchors.count == 1, element.anchors[0].language == "swift" else {
                    throw Problem("Wrong effect role or Swift anchor for \(id)")
                }
            }
            return Self(profile: profile, passportDigest: digest, criterion: criterion.id, binding: binding.id,
                        probe: probe.id, level: probe.level, namespace: namespace, owner: owner, request: request,
                        device: device, reason: reason)
        }
    }
}

private func validID(_ id: String) -> Bool {
    id.range(of: #"^[a-z][a-z0-9.-]*\z"#, options: .regularExpression) != nil
}

private func validType(_ name: String) -> Bool {
    !["Any", "Self", "Type", "Protocol"].contains(name) &&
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

private struct Passport: Decodable {
    struct Metadata: Decodable { let passportId: String }
    struct Criterion: Decodable { let id: String }
    struct Intent: Decodable { let acceptanceCriteria: [Criterion] }
    struct Anchor: Decodable { let language: String }
    struct Element: Decodable { let id, role: String; let anchors: [Anchor] }
    struct Binding: Decodable { let id: String; let acceptanceCriteriaIds, elementIds: [String] }
    struct Implementation: Decodable { let bindings: [Binding]; let elements: [Element] }
    struct Probe: Decodable {
        let id, level, event: String
        let required: Bool
        let elementIds: [String]
        let attributes: [String]?
    }
    struct Evidence: Decodable { let requiredLevel: String; let probes: [Probe] }
    struct Spec: Decodable { let intent: Intent; let implementation: Implementation; let evidence: Evidence }
    let metadata: Metadata
    let spec: Spec
}

// Foundation collapses duplicate keys. Every object member contributes exactly
// one colon outside JSON strings, even if an escaped spelling aliases another key.
private func checkMembers(_ data: Data) throws {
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
}
