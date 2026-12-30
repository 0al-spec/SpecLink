import FeaturePassport
import Foundation

// JSONDecoder keeps only one value for a repeated object key. Check the wire
// member count before decoding, including escaped aliases of the same spelling.
func checked<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
    func count(_ value: Any) -> Int {
        if let object = value as? [String: Any] { return object.count + object.values.map(count).reduce(0, +) }
        if let array = value as? [Any] { return array.map(count).reduce(0, +) }
        return 0
    }
    let decoded = try JSONSerialization.jsonObject(with: data)
    var inside = false, escaped = false, members = 0
    for byte in data {
        if escaped { escaped = false }
        else if inside && byte == 92 { escaped = true }
        else if byte == 34 { inside.toggle() }
        else if !inside && byte == 58 { members += 1 }
    }
    try require(members == count(decoded), "duplicate JSON member")
    return try JSONDecoder().decode(type, from: data)
}

private struct Passport: Decodable {
    struct Metadata: Decodable { let passport_id: String }
    struct Intent: Decodable {
        struct Criterion: Decodable { let id: String }
        let acceptance_criteria: [Criterion]
    }
    struct Implementation: Decodable {
        struct Binding: Decodable { let id: String; let acceptance_criteria_ids, element_ids: [String] }
        struct Element: Decodable { let id, role: String }
        let bindings: [Binding]
        let elements: [Element]
    }
    struct Evidence: Decodable {
        struct Probe: Decodable {
            let id, level, event: String
            let required: Bool
            let element_ids: [String]
        }
        let required_level: String
        let probes: [Probe]
    }
    struct Spec: Decodable { let intent: Intent; let implementation: Implementation; let evidence: Evidence }
    let metadata: Metadata
    let spec: Spec
}

private struct Contract: Decodable {
    let profile, passport, passportID, criterion, binding, probe: String
    let owner, device, host, member, shape: String
    let requiredLevel, level, event: String
    let roles: [String: String]
}

struct ResumeProfile {
    let namespace, criterion, binding, probe, passport, profile, host, member: String
    let criteria: [String]

    static func resolve(passport: Data, selections: Data, contracts: Data, map: ScenarioMap) throws -> Self {
        let policies = try checked([Contract].self, contracts)
        let selected = try checked([[String: String]].self, selections)
        try require(Set(policies.map(\.profile)).count == policies.count &&
                    Set(policies.map(\.profile)) == Set(selected.compactMap { $0["profile"] }) &&
                    selected.count == policies.count, "duplicate or unpaired outcome profile")
        let policy = try only(policies, matching: { $0.profile == "resume" }, label: "resume contract")
        let row = try only(selected, matching: { $0["profile"] == policy.profile }, label: "resume selection")
        try require(row["passportDigest"] == map.passportDigest, "resume selection has stale passport digest")
        // The original selection repeats the adapter. The reduced form supplies only the byte pin.
        if Set(row.keys) != ["profile", "passportDigest"] {
            let reviewed = [
                "profile": policy.profile, "passportDigest": map.passportDigest,
                "criterion": policy.criterion, "binding": policy.binding, "probe": policy.probe,
                "owner": policy.owner, "device": policy.device, "host": policy.host,
                "member": policy.member, "shape": policy.shape
            ]
            try require(row == reviewed, "resume adapter mismatch or unsupported selection fields")
        }
        try require(policy.passport == "PlayerResume/passport.json" && policy.passportID == map.passportID &&
                    policy.host == "Player" && policy.member == "resume" && policy.shape == "bound" &&
                    policy.owner == "Resume" && policy.device == "VideoDevice",
                    "wrong passport or Swift entry")
        try require(try PassportValidator().validate(passport).isEmpty, "invalid FeaturePassport")
        let document = try checked(Passport.self, passport)
        try require(document.metadata.passport_id == policy.passportID, "foreign passport identity")
        let spec = document.spec
        let inventory = spec.intent.acceptance_criteria.map(\.id)
        try require(inventory.first == policy.criterion && Set(inventory).count == inventory.count,
                    "wrong playback criterion")
        let binding = try only(spec.implementation.bindings, matching: { $0.id == policy.binding }, label: "resume binding")
        let witness = try only(spec.evidence.probes, matching: { $0.id == policy.probe }, label: "presentation probe")
        try require(binding.acceptance_criteria_ids == [policy.criterion] && witness.required &&
                    Set(witness.element_ids).isSubset(of: binding.element_ids), "probe not bound to playback criterion")
        try require(spec.evidence.required_level == policy.requiredLevel && witness.level == policy.level &&
                    witness.event == policy.event && witness.element_ids.sorted() == policy.roles.keys.sorted(),
                    "wrong presentation probe")
        for (id, role) in policy.roles {
            let element = try only(spec.implementation.elements, matching: { $0.id == id }, label: "effect element")
            try require(element.role == role, "presentation role mismatch for \(id)")
        }
        let namespace = binding.id.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
        try require(namespace == "ResumePosition", "wrong scenario namespace")
        return Self(namespace: namespace, criterion: policy.criterion, binding: binding.id, probe: witness.id,
                    passport: policy.passport, profile: policy.profile, host: policy.host,
                    member: policy.member, criteria: inventory)
    }
}

private func only<T>(_ values: [T], matching: (T) -> Bool, label: String) throws -> T {
    let matches = values.filter(matching)
    guard matches.count == 1 else { throw Invalid("expected exactly one \(label)") }
    return matches[0]
}
