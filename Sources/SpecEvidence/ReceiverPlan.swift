import CatalogModel
import FeaturePassport
import Foundation
import SpecLink

/// Only a resolved request may interpret observations. The single-copy
/// profile permits any job order and checks one panel write per dispatch.
public struct DeliveryPlan: Sendable {
    public let run, operation: UUID
    public let jobs: [DeliveryJob]
    public let codes: Set<UInt32>
    public let source: ReceiverPlan.Target

    fileprivate init(_ request: ReceiverPlan, source: ReceiverPlan.Target) {
        run = request.run
        operation = request.operation
        jobs = request.jobs
        codes = Set(request.codes)
        self.source = source
    }
}

/// Host-only, caller-owned input. The pinned digest covers the raw plan,
/// including its passport digest, source, build, projection and job policies.
public struct ReceiverPlan: Codable, Sendable {
    /// Independent identities for an implementation element and its required runtime probe.
    public struct Selection: Codable, Equatable, Sendable {
        public let element, probe: String
    }

    /// The order is the consumption chain. Queue acceptance is an intermediate observation.
    public struct Roles: Codable, Equatable, Sendable {
        public let decision, send, read, entry, effect: Selection

        static let panel = Self(decision: .init(element: "decision", probe: "panel.decision"),
                                send: .init(element: "send", probe: "panel.send"),
                                read: .init(element: "read", probe: "panel.read"),
                                entry: .init(element: "entry", probe: "panel.entry"),
                                effect: .init(element: "effect", probe: "panel.effect"))
    }

    /// Host-pinned context retained even when no matching observation survives.
    public struct Target: Encodable, Equatable, Sendable {
        public let passportDigest, planDigest, revision, artifactDigest: String
        public let profile, scope, mapping, binding, criterion: String
        public let roles: Roles

        var effect: String { roles.effect.probe }
    }

    let passportDigest, revision, artifactDigest: String
    let profile, scope, mapping, binding, criterion: String
    let run, operation: UUID
    let jobs: [DeliveryJob]
    let codes: [UInt32]

    var roles: Roles? = nil

    /// Bind the exact request and passport bytes before opening a journal.
    /// Supply the expected plan digest independently of the recorded operation.
    public static func resolve(passport: Data, plan: Data, digest: String) throws -> DeliveryPlan {
        guard Catalog.sha256(plan) == digest else { throw Catalog.Problem("Receiver plan digest mismatch") }
        let requested = try ReceiverJSON.decode(Self.self, from: plan)
        guard requested.passportDigest == Catalog.sha256(passport) else {
            throw Catalog.Problem("Receiver passport digest mismatch")
        }
        let roles = try requested.checkedRoles()
        let target = Target(passportDigest: requested.passportDigest, planDigest: digest,
                            revision: requested.revision, artifactDigest: requested.artifactDigest,
                            profile: requested.profile, scope: requested.scope, mapping: requested.mapping,
                            binding: requested.binding, criterion: requested.criterion, roles: roles)
        let document = try CheckedJSON.decode(PassportDocument.self, from: passport)
        guard try PassportValidator().validate(passport).isEmpty else {
            throw Catalog.Problem("Invalid receiver passport")
        }
        try target.check(document.spec)
        return DeliveryPlan(requested, source: target)
    }

    static func review(passport: Data, plan: Data, digest: String,
                       observations: () throws -> [DeliveryEvent]) throws -> DeliveryReport {
        let resolved = try resolve(passport: passport, plan: plan, digest: digest)
        return try resolved.review(events: observations())
    }

    /// Ask for typed observations at most once, after all request checks pass.
    public static func review(passport: Data, plan: Data, digest: String,
                              observations: () throws -> DeliveryJournal) throws -> DeliveryReport {
        let resolved = try resolve(passport: passport, plan: plan, digest: digest)
        return try resolved.review(journal: observations())
    }

    /// Check the original journal bytes, including duplicate and unexpected keys.
    public static func review(passport: Data, plan: Data, digest: String,
                              journal: () throws -> Data) throws -> DeliveryReport {
        let resolved = try resolve(passport: passport, plan: plan, digest: digest)
        let loaded = try ReceiverJSON.decode(DeliveryJournal.self, from: journal())
        return try resolved.review(journal: loaded)
    }

    private func checkedRoles() throws -> Roles {
        guard scope == "observed_use", mapping == "local", Catalog.isSHA256(artifactDigest),
              !revision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !codes.isEmpty, codes.count == Set(codes).count, !jobs.isEmpty,
              jobs.count == Set(jobs.map(\.id)).count, jobs.count == Set(jobs.map(\.dispatch)).count else {
            throw Catalog.Problem("Expected a local delivery plan with distinct jobs, dispatches and projections")
        }
        for job in jobs {
            guard job.generation >= 0 else { throw Catalog.Problem("Invalid job generation") }
            if case .allowOldRefusal(let current) = job.policy, current < 0 {
                throw Catalog.Problem("Invalid receiver generation")
            }
        }
        switch profile {
        case "panel_write_v1":
            guard roles == nil, binding == "panel-write", criterion == "apply" else {
                throw Catalog.Problem("Expected the fixed panel write target")
            }
            return .panel
        case "receiver_write_v1":
            guard let roles, [40, 64].contains(revision.utf8.count),
                  revision.allSatisfy({ $0.isASCII && $0.isHexDigit && !$0.isUppercase }) else {
                throw Catalog.Problem("Expected receiver roles and a full source revision")
            }
            return roles
        default:
            throw Catalog.Problem("Unknown receiver profile")
        }
    }
}

/// A constraint on a policy or a journal case must survive the typed decode.
private enum ReceiverJSON {
    static func decode<T: Codable>(_ type: T.Type, from bytes: Data) throws -> T {
        let result = try CheckedJSON.decode(type, from: bytes)
        let encoded = try JSONEncoder().encode(result)
        guard try matches(JSONSerialization.jsonObject(with: bytes),
                          JSONSerialization.jsonObject(with: encoded)) else {
            throw Catalog.Problem("Unexpected receiver fields")
        }
        return result
    }

    /// UUID encodes as uppercase regardless of the caller's spelling. All
    /// container members must still be present and carry the expected type.
    private static func matches(_ input: Any, _ decoded: Any) -> Bool {
        switch (input, decoded) {
        case let (raw as [String: Any], known as [String: Any]):
            return raw.count == known.count && raw.allSatisfy { key, value in
                guard let field = known[key] else { return false }
                return matches(value, field)
            }
        case let (raw as [Any], known as [Any]):
            return raw.count == known.count && zip(raw, known).allSatisfy { matches($0, $1) }
        case let (raw as String, known as String):
            return raw == known || (UUID(uuidString: raw)?.uuidString == known)
        case let (raw as NSNumber, known as NSNumber):
            return raw == known && raw.stringValue == known.stringValue &&
                String(cString: raw.objCType) == String(cString: known.objCType)
        default: return false
        }
    }
}

private extension ReceiverPlan.Target {
    func check(_ spec: PassportDocument.Spec) throws {
        let implementation = spec.implementation
        let matches = implementation.bindings.filter { $0.acceptance_criteria_ids.contains(criterion) }
        let chain: [(role: String, target: ReceiverPlan.Selection, attributes: Set<String>)] = [
            ("decision", roles.decision, ["job", "choice", "code"]),
            ("send", roles.send, ["argument", "dispatch", "address", "generation", "accepted", "code"]),
            ("read", roles.read, ["dispatch", "address", "generation", "read", "code", "discard", "filter"]),
            ("entry", roles.entry, ["read", "receiver", "code"]),
            ("effect", roles.effect, ["write", "refusal"])
        ]
        let elements = Set(chain.map { $0.target.element })
        let probes = Set(chain.map { $0.target.probe })
        guard matches.count == 1, let selected = matches.first, selected.id == binding,
              selected.acceptance_criteria_ids == [criterion], (selected.contract_ref_ids ?? []).isEmpty,
              elements.count == chain.count, probes.count == chain.count, elements.isDisjoint(with: probes),
              Set(selected.element_ids) == elements, selected.element_ids.count == chain.count else {
            throw Catalog.Problem("Expected a unique local receiver binding")
        }
        let strict = profile == "receiver_write_v1"
        var parents: [String] = []
        for role in chain {
            let probes = spec.evidence.probes.filter { $0.element_ids?.contains(role.target.element) == true }
            let element = implementation.elements.first { $0.id == role.target.element }
            guard let element, element.role == role.role,
                  element.anchors.count == 1, let anchor = element.anchors.first,
                  checkAnchor(anchor),
                  !strict || (element.uses ?? []).count == parents.count,
                  (element.uses ?? []).filter({ $0.relation == "consumes" }).map(\.element_id) == parents,
                  probes.count == 1, let probe = probes.first, probe.id == role.target.probe,
                  probe.element_ids == [role.target.element], probe.required == true,
                  // The local receiver request supplies no context for conditional probes.
                  !strict || (probe.required_when ?? "always") == "always",
                  probe.event == "fp.feature.code_path.executed",
                  Set(probe.required_runtime_fields ?? []) == ["operation_id", "invocation_id"],
                  !strict || probe.attributes?.count == role.attributes.count,
                  !strict || probe.required_runtime_fields?.count == 2,
                  Set(probe.attributes ?? []) == role.attributes else {
                throw Catalog.Problem("Invalid receiver source, predecessor or probe at \(role.target.element)")
            }
            parents = [role.target.element]
        }
    }

    private func checkAnchor(_ anchor: Catalog.Anchor) -> Bool {
        guard anchor.language == "swift", anchor.revision == revision, RepositoryPath.isCanonical(anchor.path) else {
            return false
        }
        if profile == "panel_write_v1" { return true }
        let identifiers = [anchor.repository, anchor.module, anchor.symbol]
        return anchor.path.hasSuffix(".swift") && identifiers.allSatisfy { value in
            !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        }
    }
}
