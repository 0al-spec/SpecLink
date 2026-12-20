import CatalogModel
import Foundation

public struct MissingSelectionEvidence: Error, CustomStringConvertible {
    public let description: String

    init(_ item: String) { description = "missing_evidence: \(item)" }
}

/// The plan comes from the caller. A shorter or reordered journal cannot redefine the attempts.
struct SelectionPlan: Decodable {
    struct Attempt: Decodable {
        let component, element: String
    }
    let attempts: [Attempt]
    let finalElement: String

    func resolve(in catalog: Catalog, passport: Data) throws -> [String: PassportBinding] {
        let site = catalog.sites[0]
        let elements = Set(attempts.map(\.element))
        guard !attempts.isEmpty, attempts.allSatisfy({ present($0.component) && present($0.element) }),
              present(finalElement), finalElement != site.element,
              !elements.contains(site.element), !elements.contains(finalElement) else {
            throw Catalog.Problem("Expected planned attempts and distinct attempt, decision and final elements")
        }
        var bindings: [String: PassportBinding] = [:]
        for element in elements.union([finalElement, site.element]).sorted() {
            let source = try PassportBinding(passport, element: element, criterion: site.criteria[0])
            let anchor = source.anchor
            guard source.binding == site.binding, source.contract == catalog.contract,
                  source.role != "test",
                  anchor.repository == site.anchor.repository, anchor.revision == site.anchor.revision,
                  RepositoryPath.isCanonical(anchor.path), present(anchor.module), present(anchor.symbol),
                  element == site.element || source.probe != site.probe else {
                throw Catalog.Problem("Unexpected selection binding, source or probe for \(element)")
            }
            bindings[element] = source
        }
        try checkComposition(bindings[finalElement]?.uses ?? [], decision: site.element)
        return bindings
    }

    private func checkComposition(_ uses: [PassportBinding.Use], decision: String) throws {
        let evaluated = uses.filter { $0.relation == "evaluates" }.map(\.element_id)
        guard evaluated == [decision] else {
            throw Catalog.Problem("Expected \(finalElement) to evaluate \(decision) exactly once")
        }
        var invoked = Set<Int>()
        for edge in uses where edge.relation == "invokes" {
            guard let order = edge.invocation_order, attempts.indices.contains(order),
                  invoked.insert(order).inserted, attempts[order].element == edge.element_id else {
                throw Catalog.Problem("Invalid invokes edge for \(edge.element_id) in \(finalElement)")
            }
        }
        guard invoked.count == attempts.count else {
            throw Catalog.Problem("The invokes edges of \(finalElement) do not cover the planned attempts")
        }
    }
}

/// Route producers number events from 1 and attempts from 0. File order is irrelevant.
struct SelectionTrace {
    private let bySequence: [Int: ObservedEvent]

    init(_ events: [ObservedEvent], count: Int) throws {
        var indexed: [Int: ObservedEvent] = [:]
        var eventIDs = Set<String>()
        var invocations = Set<String>()
        var keys = Set<String>()
        for event in events {
            let packet = event.packet
            let number = try event.required("trace_sequence")
            guard let sequence = Int(number), String(sequence) == number, (1...count).contains(sequence),
                  indexed[sequence] == nil else {
                throw Catalog.Problem("Unexpected or duplicate trace_sequence \(number)")
            }
            guard packet.delivery == events.first?.packet.delivery,
                  packet.runtime?.sessionID == events.first?.packet.runtime?.sessionID,
                  packet.runtime?.userHash == events.first?.packet.runtime?.userHash else {
                throw Catalog.Problem("Mixed delivery or runtime context at trace_sequence \(number)")
            }
            guard let invocation = packet.runtime?.invocationID, present(invocation),
                  present(packet.integrity.eventID), present(packet.integrity.idempotencyKey),
                  invocations.insert(invocation).inserted,
                  eventIDs.insert(packet.integrity.eventID).inserted,
                  keys.insert(packet.integrity.idempotencyKey).inserted else {
                throw Catalog.Problem("Missing or reused event identity at trace_sequence \(number)")
            }
            guard packet.observation.result == .success else {
                throw Catalog.Problem("Unsuccessful observation at trace_sequence \(number)")
            }
            indexed[sequence] = event
        }
        bySequence = indexed
    }

    func event(_ sequence: Int, element: String, probe: String) throws -> ObservedEvent {
        guard let event = bySequence[sequence] else {
            throw MissingSelectionEvidence("trace_sequence \(sequence) for \(element) (\(probe))")
        }
        guard event.packet.implementationElementID == element, event.packet.featurePassport.probeID == probe else {
            throw Catalog.Problem("Expected \(element) (\(probe)) at trace_sequence \(sequence)")
        }
        return event
    }
}

extension ObservedEvent {
    func required(_ key: String) throws -> String {
        guard let value = packet.observation.attributes[key] else {
            throw MissingSelectionEvidence("\(key) for \(packet.featurePassport.probeID)")
        }
        return value
    }

    func require(_ key: String, equals expected: String) throws {
        let actual = try required(key)
        guard actual == expected else {
            throw Catalog.Problem("\(key) mismatch for \(packet.featurePassport.probeID): expected \(expected), got \(actual)")
        }
    }
}

private func present(_ value: String) -> Bool {
    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}
