import CryptoKit
import FeaturePassport
import Foundation

private enum Profile: String, CaseIterable, Decodable { case gate, resume }

private struct Selection: Decodable {
    let profile: Profile
    let passportDigest, criterion, binding, probe, owner, device: String
    let exportAdmit: Bool?

    // The exported façade has one reviewed operator. A different adapter
    // needs review even when its type has a compatible call signature.
    func validateAdapter() throws {
        switch profile {
        case .gate:
            guard exportAdmit == true, owner == "AdmitCommand", device == "TicketDevice" else {
                throw Problem("Admit requires the opted-in gate command and ticket device")
            }
        case .resume:
            guard exportAdmit == nil, owner == "Resume", device == "VideoDevice" else {
                throw Problem("Resume requires its video adapter and cannot export Admit")
            }
        }
    }
}

/// Only the reviewed sidecar names Swift types. Passport content is data, never source code.
struct OutcomeBinding {
    let code: UInt32
    let passportDigest, criterion, binding, probe, level: String

    let namespace, owner, device: String
    let exportAdmit: Bool

    static func load(bindings: Data, gate: Data, resume: Data) throws -> [Self] {
        let fields: Set<String> = ["profile", "passportDigest", "criterion", "binding", "probe", "owner", "device"]
        guard let objects = try checkMembers(bindings) as? [[String: Any]], objects.count == Profile.allCases.count else {
            throw Problem("Expected two outcome bindings")
        }
        let rows = try JSONDecoder().decode([Selection].self, from: bindings)
        for (row, object) in zip(rows, objects) {
            let expected = row.profile == .gate ? fields.union(["exportAdmit"]) : fields
            guard Set(object.keys) == expected else { throw Problem("Unsupported or missing binding fields") }
        }
        var names = Set(["Admit", "AdmitAction", "AdmitReport", "TicketRequest"])
        return try Profile.allCases.enumerated().map { index, profile in
            let row = try only(rows, where: { $0.profile == profile }, label: "profile \(profile.rawValue)")
            let namespace = try swiftNamespace(row.binding)
            for name in [namespace, row.owner, row.device] {
                guard validType(name), names.insert(name).inserted else {
                    throw Problem("Unsafe or duplicate Swift type name")
                }
            }
            try row.validateAdapter()
            guard validID(row.criterion), validID(row.probe) else {
                throw Problem("Invalid local criterion or probe ID")
            }
            let bytes = profile == .gate ? gate : resume
            try checkMembers(bytes)
            guard try PassportValidator().validate(bytes).isEmpty else { throw Problem("Invalid FeaturePassport") }
            let digest = "sha256:" + SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            guard row.passportDigest == digest else { throw Problem("Stale passport digest") }
            let passport = try JSONDecoder().decode(Passport.self, from: bytes)
            let spec = passport.spec
            let implementation = spec.implementation
            let criterion = try only(spec.intent.acceptance_criteria, where: { $0.id == row.criterion }, label: "criterion")
            let binding = try only(implementation.bindings, where: { $0.id == row.binding }, label: "binding")
            let probe = try only(spec.evidence.probes, where: { $0.id == row.probe }, label: "probe")
            guard binding.acceptance_criteria_ids == [criterion.id], probe.required,
                  Set(binding.element_ids).count == binding.element_ids.count,
                  Set(probe.element_ids).isSubset(of: binding.element_ids) else {
                throw Problem("Expected a required probe bound to the selected criterion")
            }
            // A projection may use less evidence than the declared outcome requires.
            // These are the only boundaries understood by the two hand-written observers.
            let roles: [String: String]
            switch profile {
            case .gate:
                guard passport.metadata.passport_id == "fp.demo.ticket-gate", probe.level == "L6",
                      spec.evidence.required_level == "L6", probe.event == "fp.feature.code_path.executed",
                      probe.attributes?.contains("gate_state") == true else { throw Problem("Expected the gate state probe") }
                roles = ["state": "composition"]
            case .resume:
                guard passport.metadata.passport_id == "fp.speclink.player.resume", probe.level == "L7",
                      spec.evidence.required_level == "L8", probe.event == "player.first-frame.presented" else {
                    throw Problem("Expected the first presentation probe")
                }
                roles = ["present": "observer", "record": "recorder"]
            }
            guard probe.element_ids.sorted() == roles.keys.sorted() else { throw Problem("Wrong effect elements") }
            for id in probe.element_ids {
                let element = try only(implementation.elements, where: { $0.id == id }, label: "element \(id)")
                guard element.role == roles[id], element.anchors.count == 1, element.anchors[0].language == "swift" else {
                    throw Problem("Wrong effect role or Swift anchor for \(id)")
                }
            }
            return Self(code: UInt32(index + 1), passportDigest: digest, criterion: criterion.id, binding: binding.id,
                        probe: probe.id, level: probe.level, namespace: namespace, owner: row.owner, device: row.device,
                        exportAdmit: row.exportAdmit == true)
        }
    }
}

// Each lower-kebab segment starts with an ASCII letter. Uppercase exactly
// that letter; hyphens disappear. Thus gate-binding becomes GateBinding.
private func swiftNamespace(_ id: String) throws -> String {
    guard id.range(of: #"^[a-z][a-z0-9]*(?:-[a-z][a-z0-9]*)*\z"#, options: .regularExpression) != nil else {
        throw Problem("Expected an ASCII lower-kebab binding ID")
    }
    return id.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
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

// Decode wire spellings exactly. Aliases such as elementIds never replace element_ids.
private struct Passport: Decodable {
    struct Metadata: Decodable { let passport_id: String }
    struct Criterion: Decodable { let id: String }
    struct Intent: Decodable { let acceptance_criteria: [Criterion] }
    struct Anchor: Decodable { let language: String }
    struct Element: Decodable { let id, role: String; let anchors: [Anchor] }
    struct Binding: Decodable { let id: String; let acceptance_criteria_ids, element_ids: [String] }
    struct Implementation: Decodable { let bindings: [Binding]; let elements: [Element] }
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
