import CatalogModel
import Foundation

/// Caller-selected roles for the stronger scope. A missing consumer or link
/// never falls back to output agreement, regardless of the events supplied.
struct DecisionUsePlan: Decodable {
    struct Role: Decodable {
        let element_id, probe_id: String
    }

    /// Field names come from the verifier profile, never from an event.
    struct Links {
        let input, output: String
    }

    /// The caller resolves anchors and contracts for its own source language.
    /// The trace only needs the probe and declared data flow of each element.
    struct Probe {
        let id: String
        let requiredRuntimeFields, allowedAttributes: Set<String>
        let consumes: [String]
    }

    let schema_version: Int
    let profile, scope, passport_digest, binding_id, criterion_id: String
    let inputs: [Role]
    let decision, consumer, output: Role

    static func read(_ bytes: Data, digest: String?, passportDigest: String,
                     binding: String, criterion: String) throws -> Self {
        guard digest == Catalog.sha256(bytes) else { throw Catalog.Problem("usePlanDigest mismatch") }
        let plan = try CheckedJSON.decode(Self.self, from: bytes)
        guard plan.schema_version == 1, plan.scope == "observed_use",
              plan.passport_digest == passportDigest, plan.binding_id == binding,
              plan.criterion_id == criterion else {
            throw Catalog.Problem("Expected observed_use v1 for the pinned passport, binding and criterion")
        }
        return plan
    }

    func checkBindings(_ bindings: [String: Probe], links: Links) throws {
        var probes = Set<String>()
        for role in inputs + [decision, consumer, output] {
            guard let source = bindings[role.element_id], source.id == role.probe_id,
                  probes.insert(source.id).inserted else {
                throw Catalog.Problem("Expected a distinct probe \(role.probe_id) for \(role.element_id)")
            }
            for field in ["operation_id", "invocation_id"] where !source.requiredRuntimeFields.contains(field) {
                throw Catalog.Problem("Missing required runtime field \(field) for \(source.id)")
            }
            guard source.allowedAttributes.contains("trace_sequence") else {
                throw Catalog.Problem("Missing declaration of trace_sequence for \(source.id)")
            }
        }
        func requireLink(_ role: Role, from parent: Role, attribute: String) throws {
            guard let source = bindings[role.element_id],
                  source.allowedAttributes.contains(attribute),
                  source.consumes == [parent.element_id] else {
                throw Catalog.Problem("Expected \(role.element_id) to consume \(parent.element_id) via \(attribute)")
            }
        }
        try requireLink(consumer, from: decision, attribute: links.input)
        try requireLink(output, from: consumer, attribute: links.output)
    }
}
