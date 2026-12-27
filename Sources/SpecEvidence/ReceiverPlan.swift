import CatalogModel
import FeaturePassport
import Foundation

/// Only a resolved request may interpret observations. The single-copy
/// profile permits any job order and checks one panel write per dispatch.
struct DeliveryPlan: Sendable {
    let run, operation: UUID
    let jobs: [DeliveryJob]
    let codes: Set<UInt32>
    let source: ReceiverPlan.Target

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
struct ReceiverPlan: Codable {
    struct Target: Equatable, Sendable {
        let passportDigest, planDigest, binding, criterion: String
        let decision = "panel.decision"
        let send = "panel.send"
        let read = "panel.read"
        let entry = "panel.entry"
        let effect = "panel.effect"
    }

    let passportDigest, revision, artifactDigest: String
    let profile, scope, mapping, binding, criterion: String
    let run, operation: UUID
    let jobs: [DeliveryJob]
    let codes: [UInt32]

    static func resolve(passport: Data, plan: Data, digest: String) throws -> DeliveryPlan {
        guard Catalog.sha256(plan) == digest else { throw Catalog.Problem("Receiver plan digest mismatch") }
        let requested = try CheckedJSON.decode(Self.self, from: plan)
        // Reject unrecognised constraints (including external mapping requests)
        // instead of silently losing them through Codable's keyed containers.
        let encoded = try JSONEncoder().encode(requested)
        guard try JSONSerialization.jsonObject(with: plan) as? NSDictionary ==
              JSONSerialization.jsonObject(with: encoded) as? NSDictionary,
              requested.passportDigest == Catalog.sha256(passport) else {
            throw Catalog.Problem("Unexpected receiver plan fields or passport digest")
        }
        try requested.check()
        let target = Target(passportDigest: requested.passportDigest, planDigest: digest,
                            binding: requested.binding, criterion: requested.criterion)
        let document = try CheckedJSON.decode(PassportDocument.self, from: passport)
        guard try PassportValidator().validate(passport).isEmpty else {
            throw Catalog.Problem("Invalid receiver passport")
        }
        try target.check(document.spec, revision: requested.revision)
        return DeliveryPlan(requested, source: target)
    }

    static func review(passport: Data, plan: Data, digest: String,
                       observations: () throws -> [DeliveryEvent]) throws -> DeliveryReport {
        let resolved = try resolve(passport: passport, plan: plan, digest: digest)
        return try resolved.review(events: observations())
    }

    private func check() throws {
        guard profile == "panel_write_v1", scope == "observed_use", mapping == "local",
              binding == "panel-write", criterion == "apply",
              Catalog.isSHA256(artifactDigest), !revision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !codes.isEmpty, codes.count == Set(codes).count, !jobs.isEmpty,
              jobs.count == Set(jobs.map(\.id)).count, jobs.count == Set(jobs.map(\.dispatch)).count else {
            throw Catalog.Problem("Expected a local panel write plan with distinct jobs and dispatches")
        }
        for job in jobs {
            guard job.generation >= 0 else { throw Catalog.Problem("Invalid job generation") }
            if case .allowOldRefusal(let current) = job.policy, current < 0 {
                throw Catalog.Problem("Invalid receiver generation")
            }
        }
    }
}

private extension ReceiverPlan.Target {
    /// One explicit profile, with the queue receipt as an intermediate witness.
    func check(_ spec: PassportDocument.Spec, revision: String) throws {
        let implementation = spec.implementation
        let matches = implementation.bindings.filter { $0.acceptance_criteria_ids.contains(criterion) }
        let chain: [(element: String, probe: String, attributes: Set<String>)] = [
            ("decision", decision, ["job", "choice", "code"]),
            ("send", send, ["argument", "dispatch", "address", "generation", "accepted", "code"]),
            ("read", read, ["dispatch", "address", "generation", "read", "code", "discard", "filter"]),
            ("entry", entry, ["read", "receiver", "code"]),
            ("effect", effect, ["write", "refusal"])
        ]
        guard matches.count == 1, let selected = matches.first, selected.id == binding,
              selected.acceptance_criteria_ids == [criterion], (selected.contract_ref_ids ?? []).isEmpty,
              Set(selected.element_ids) == Set(chain.map(\.element)), selected.element_ids.count == chain.count else {
            throw Catalog.Problem("Expected one local panel-write binding for apply")
        }
        var parents: [String] = []
        for role in chain {
            let probes = spec.evidence.probes.filter { $0.element_ids?.contains(role.element) == true }
            let element = implementation.elements.first { $0.id == role.element }
            guard let element, element.role == role.element,
                  element.anchors.count == 1, let anchor = element.anchors.first,
                  anchor.language == "swift", anchor.revision == revision, RepositoryPath.isCanonical(anchor.path),
                  (element.uses ?? []).filter({ $0.relation == "consumes" }).map(\.element_id) == parents,
                  probes.count == 1, let probe = probes.first, probe.id == role.probe,
                  probe.element_ids == [role.element], probe.required == true,
                  probe.event == "fp.feature.code_path.executed",
                  Set(probe.required_runtime_fields ?? []) == ["operation_id", "invocation_id"],
                  Set(probe.attributes ?? []) == role.attributes else {
                throw Catalog.Problem("Invalid receiver source, predecessor or probe at \(role.element)")
            }
            parents = [role.element]
        }
    }
}
