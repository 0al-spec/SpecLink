import CatalogModel
import FeaturePassport
import Foundation

/// A trusted caller selects code. Journal bytes only supply observations.
public enum UseVerifier {
    static func replay(context: UseContext, profile: String, passport: Data,
                       plan: DecisionUsePlan, attempts: [DecisionUsePlan.Role] = [],
                       links: DecisionUsePlan.Links, validate: (DecisionTrace.Entry) throws -> Void = { _ in },
                       observations: () throws -> [Data],
                       compare: (UseJournal) throws -> UseReport) throws -> UseReport {
        guard context.profile == profile else { return .unsupported(context) }
        let operation = ObservationContext(operationID: context.operationID, artifactDigest: context.artifactDigest,
                                           revision: context.revision, delivery: context.delivery)
        let trace = try DecisionTrace(operation.read(observations(), passport: passport), count: attempts.count + 3)
        let journal = try UseJournal(trace: trace, attempts: attempts, plan: plan, links: links, validate: validate)
        return try compare(journal)
    }
}

/// Three-role local profiles have no candidate collection or external
/// contract. A binding that names a contract must use its provider adapter.
struct LocalUsePlan {
    struct Role {
        let element: String
        let fields: Set<String>
    }
    let plan: DecisionUsePlan
    let passport: Catalog.Passport
    let sources: [UseSource]
    let anchors: [String: Catalog.Anchor]

    init(passport bytes: Data, plan data: Data, digest: String, binding: String, criterion: String,
         revision: String, roles: [Role], links: DecisionUsePlan.Links, owner: String? = nil) throws {
        let document = try CheckedJSON.decode(PassportDocument.self, from: bytes)
        guard try PassportValidator().validate(bytes).isEmpty else { throw Catalog.Problem("Invalid local passport") }
        let original = document.metadata
        let passport = Catalog.Passport(id: original.passport_id, feature: original.feature_id,
                                        version: original.version, digest: Catalog.sha256(bytes))
        let plan = try DecisionUsePlan.read(data, digest: digest, passportDigest: passport.digest,
                                            binding: binding, criterion: criterion)
        let implementation = document.spec.implementation
        let matches = implementation.bindings.filter { $0.id == binding }
        let selected = [plan.decision, plan.consumer, plan.output]
        guard !plan.profile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              plan.inputs.isEmpty, roles.count == 3, Set(roles.map(\.element)).count == 3,
              selected.map(\.element_id) == roles.map(\.element),
              matches.count == 1, let bound = matches.first,
              bound.acceptance_criteria_ids.contains(criterion), (bound.contract_ref_ids ?? []).isEmpty,
              Set(bound.element_ids).isSuperset(of: roles.map(\.element)) else {
            throw Catalog.Problem("Expected a local binding with the requested criterion and roles")
        }
        var declarations: [String: DecisionUsePlan.Probe] = [:]
        var sources: [UseSource] = []
        var anchors: [String: Catalog.Anchor] = [:]
        for (role, expected) in zip(selected, roles) {
            let elements = implementation.elements.filter { $0.id == role.element_id }
            let probes = document.spec.evidence.probes.filter { $0.id == role.probe_id }
            guard elements.count == 1, let element = elements.first, element.role != "test",
                  element.anchors.count == 1, let anchor = element.anchors.first,
                  anchor.revision == revision, RepositoryPath.isCanonical(anchor.path),
                  probes.count == 1, let probe = probes.first, probe.required == true,
                  probe.event == "fp.feature.code_path.executed", probe.element_ids == [element.id],
                  expected.fields.isSubset(of: probe.attributes ?? []) else {
                throw Catalog.Problem("Invalid local role, source or required probe")
            }
            sources.append(.init(element: element.id, language: anchor.language))
            anchors[element.id] = anchor
            declarations[element.id] = .init(id: probe.id,
                requiredRuntimeFields: Set(probe.required_runtime_fields ?? []),
                allowedAttributes: Set(probe.attributes ?? []),
                consumes: (element.uses ?? []).filter { $0.relation == "consumes" }.map(\.element_id))
        }
        if let owner {
            let candidates = implementation.elements.filter { $0.id == owner }
            guard Set(bound.element_ids).count == bound.element_ids.count,
                  bound.element_ids.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
                  !owner.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  bound.element_ids.filter({ $0 == owner }).count == 1, anchors[owner] == nil, candidates.count == 1,
                  let entry = candidates.first, entry.role == "binding", entry.anchors.count == 1,
                  let anchor = entry.anchors.first, anchor.revision == revision else {
                throw Catalog.Problem("Expected a distinct binding owner with one revision-pinned anchor")
            }
            anchors[owner] = anchor
        }
        try plan.checkBindings(declarations, links: links)
        self.plan = plan
        self.passport = passport
        self.sources = sources
        self.anchors = anchors
    }
}
