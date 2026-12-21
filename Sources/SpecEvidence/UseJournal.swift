import CatalogModel
import Foundation

/// Validate envelope and role identity before exposing a value to a profile.
/// Record observed references separately from the chain available for comparison.
struct UseJournal {
    typealias Entry = DecisionTrace.Entry
    let events: [DecisionEvent]
    let lastObserved: UseBoundary?
    let attempts: [Entry?]
    let decision, input, output: Entry?
    let findings: [UseFinding]

    init(trace: DecisionTrace, attempts: [DecisionUsePlan.Role], plan: DecisionUsePlan,
         links: DecisionUsePlan.Links, validate: (Entry) throws -> Void = { _ in }) throws {
        var events: [DecisionEvent] = []
        var last: UseBoundary?
        var findings: [UseFinding] = []
        func read(_ role: DecisionUsePlan.Role, _ sequence: Int, _ boundary: UseBoundary) throws -> Entry? {
            guard let item = try trace.available(sequence, element: role.element_id, probe: role.probe_id) else {
                findings.append(.init(boundary, sequence, .missingEvent))
                return nil
            }
            try validate(item)
            last = boundary
            events.append(item.identity)
            return item
        }
        func linked(_ item: Entry?, to parent: Entry?, by field: String, at boundary: UseBoundary) -> Bool {
            guard let item else { return false }
            let sequence = item.identity.sequence
            guard let link = item.observed.packet.observation.attributes[field] else {
                findings.append(.init(boundary, sequence, .missingField, field: field))
                return false
            }
            guard let parent else { return false }
            guard link == parent.identity.eventID else {
                findings.append(.init(boundary, sequence, .brokenLink, field: field))
                return false
            }
            return true
        }
        self.attempts = try attempts.enumerated().map { try read($1, $0 + 1, .attempt) }
        let first = attempts.count + 1
        let chosen = try read(plan.decision, first, .decision)
        let received = try read(plan.consumer, first + 1, .consumerInput)
        let returned = try read(plan.output, first + 2, .output)
        let inputLinked = linked(received, to: chosen, by: links.input, at: .consumerInput)
        let outputLinked = linked(returned, to: received, by: links.output, at: .output)
        self.events = events
        lastObserved = last
        decision = chosen
        input = inputLinked ? received : nil
        output = inputLinked && outputLinked ? returned : nil
        self.findings = findings
    }

    func report(_ context: UseContext, adding extra: [UseFinding], matches: [UseMatch] = [],
                artifacts: [UseArtifact] = []) -> UseReport {
        .init(context: context, events: events, lastObserved: lastObserved,
              findings: findings + extra, matches: matches, artifacts: artifacts)
    }
}

/// Compare a profile's own fields. Only values in a host-supplied vocabulary
/// may be printed. Payloads, arbitrary attribute names and foreign IDs stay out.
struct UseComparison {
    let attributes: [String: String]
    let boundary: UseBoundary
    let sequence: Int
    var findings: [UseFinding] = []
    var matches: [UseMatch] = []

    init(_ entry: DecisionTrace.Entry, _ boundary: UseBoundary) {
        self.init(entry.observed.packet.observation.attributes, boundary, sequence: entry.identity.sequence)
    }

    init(_ fields: [String: String], _ boundary: UseBoundary, sequence: Int) {
        attributes = fields
        self.boundary = boundary
        self.sequence = sequence
    }

    mutating func record(_ reason: UseFinding.Reason, _ field: String, expected: String? = nil,
                         observed: String? = nil) {
        findings.append(.init(boundary, sequence, reason, field: field, expected: expected, observed: observed))
    }

    mutating func read(_ field: String, allowed: [String]) -> String? {
        guard let value = attributes[field] else {
            record(.missingField, field)
            return nil
        }
        guard allowed.contains(value) else {
            record(.invalidValue, field)
            return nil
        }
        return value
    }

    mutating func check(_ field: String, _ expected: String, showing safe: [String] = []) {
        guard let actual = attributes[field] else {
            record(.missingField, field)
            return
        }
        if actual != expected {
            record(.mismatch, field, expected: safe.contains(expected) ? expected : nil,
                   observed: safe.contains(actual) ? actual : nil)
        } else if safe.contains(actual) {
            matches.append(.init(boundary: boundary, sequence: sequence, field: field, value: actual))
        }
    }
}
