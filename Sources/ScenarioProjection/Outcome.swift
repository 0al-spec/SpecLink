import CatalogModel
import Foundation

// Applications with an operation journal may supply a separate, reviewed set of
// joins. A byte pin on that declaration catches even two already-known cases exchanged.
private struct ScenarioMap: Decodable {
    struct Row: Decodable {
        let id, acceptance: String
        let cases, criteria: [String]
    }
    let schemaVersion: Int
    let nodeID, nodeDigest, status, gate, passportID, passportDigest, planDigest: String
    let scenarios: [Row]
}

private struct Contract: Decodable {
    let profile, passport, passportID, criterion, binding, probe: String
    let owner, device, host, member, shape: String
    let requiredLevel, level, event: String
    let roles: [String: String]
}

extension Configuration.Outcome {
    func resolve(_ config: Configuration, passport: Passport, inputs: [Data]) throws -> [Join] {
        let map = try CheckedJSON.decode(ScenarioMap.self, from: inputs[3])
        try require(map.schemaVersion == config.schemaVersion && map.nodeID == config.node.id &&
                    map.status == config.node.status && map.gate == config.node.gate,
                    "foreign scenario map")
        try require(map.nodeDigest == config.node.digest && map.passportID == config.passport.id &&
                    map.passportDigest == config.passport.digest, "map source mismatch")
        try require(digest(inputs[4]) == map.planDigest, "stale plan digest")
        let policies = try CheckedJSON.decode([Contract].self, from: inputs[6])
        let selected = try CheckedJSON.decode([[String: String]].self, from: inputs[5])
        try require(Set(policies.map(\.profile)).count == policies.count &&
                    Set(policies.map(\.profile)) == Set(selected.compactMap { $0["profile"] }) &&
                    selected.count == policies.count, "duplicate or unpaired outcome profile")
        let policy = try only(policies, matching: { $0.profile == profile }, label: "outcome contract")
        let row = try only(selected, matching: { $0["profile"] == profile }, label: "outcome selection")
        try require(row["passportDigest"] == map.passportDigest, "stale selection passport digest")
        // Accept both the complete adapter and the compact, pin-only selector. Never combine them.
        if Set(row.keys) != ["profile", "passportDigest"] {
            let adapter = [
                "profile": profile, "passportDigest": map.passportDigest,
                "criterion": policy.criterion, "binding": policy.binding, "probe": policy.probe,
                "owner": policy.owner, "device": policy.device, "host": policy.host,
                "member": policy.member, "shape": policy.shape
            ]
            try require(row == adapter, "adapter mismatch or unsupported selection fields")
        }
        let feature = config.passport
        try require(policy.passportID == feature.id && feature.path.hasSuffix("/" + policy.passport) &&
                    policy.host == host && policy.member == member && policy.shape == shape &&
                    policy.owner == owner && policy.device == device && owner == config.declaration.type,
                    "wrong passport or Swift entry")
        try require(policy.criterion == feature.criterion && policy.binding == feature.binding &&
                    policy.probe == probe,
                    "wrong operation or binding")
        let evidence = passport.spec.evidence
        let witness = try only(evidence.probes, matching: { $0.id == probe }, label: "effect probe")
        let binding = try only(passport.spec.implementation.bindings, matching: { $0.id == feature.binding }, label: "binding")
        try require(witness.required && Set(witness.element_ids).isSubset(of: binding.element_ids),
                    "effect probe is not bound to the selected criterion")
        try require(evidence.required_level == policy.requiredLevel && witness.level == policy.level &&
                    witness.event == policy.event && witness.element_ids.sorted() == policy.roles.keys.sorted(),
                    "wrong effect probe")
        for (id, role) in policy.roles {
            let element = try only(passport.spec.implementation.elements, matching: { $0.id == id }, label: "effect element")
            try require(element.role == role, "effect role mismatch for \(id)")
        }

        try require(!keyPrefix.isEmpty, "empty member naming prefix")
        return try map.scenarios.map { row in
            try require(row.id.hasPrefix(keyPrefix), "foreign scenario prefix: \(row.id)")
            let name = String(row.id.dropFirst(keyPrefix.count)).lowercased()
            return Join(id: row.id, member: name, acceptance: row.acceptance, cases: row.cases, criteria: row.criteria)
        }
    }
}
