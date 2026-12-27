import Foundation

extension DeliveryReport {
    /// Stable UTF-8 JSON of the scoped report, including all independent findings.
    /// Journal entries and raw, unapproved projection values stay out of this format.
    public func json() throws -> Data {
        try deliveryEncoder().encode(self)
    }

    private enum Field: String, CodingKey {
        case schemaVersion, mode, admission, source, run, operation, jobs, unlinked, status
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        try fields.encode(schemaVersion, forKey: .schemaVersion)
        try fields.encode(mode, forKey: .mode)
        try fields.encode(admission, forKey: .admission)
        try fields.encode(source, forKey: .source)
        try fields.encode(run, forKey: .run)
        try fields.encode(operation, forKey: .operation)
        try fields.encode(jobs, forKey: .jobs)
        try fields.encode(unlinked, forKey: .unlinked)
        try fields.encode(status, forKey: .status)
    }
}

extension DeliveryResult {
    private enum Field: String, CodingKey {
        case job, status, applications, lastLinked, witnesses, endpoint, findings, trace
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        try fields.encode(job, forKey: .job)
        try fields.encode(status, forKey: .status)
        try fields.encode(applications, forKey: .applications)
        try fields.encode(lastLinked, forKey: .lastLinked)
        try fields.encode(witnesses.map(\.rawValue).sorted(), forKey: .witnesses)
        try fields.encode(endpoint, forKey: .endpoint)
        try fields.encode(findings, forKey: .findings)
        try fields.encode(trace, forKey: .trace)
    }
}

extension DeliveryFinding {
    private enum Field: String, CodingKey { case boundary, reason, expected, observed }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        try fields.encode(boundary, forKey: .boundary)
        if case .mismatch(let expected, let observed) = reason {
            try fields.encode("mismatch", forKey: .reason)
            try fields.encode(expected, forKey: .expected)
            try fields.encode(observed, forKey: .observed)
        } else {
            try fields.encode(String(describing: reason), forKey: .reason)
        }
    }
}

extension DeliveryFact: Encodable where Value: Encodable {
    private enum Field: String, CodingKey { case state, value }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        switch self {
        case .absent: try fields.encode("absent", forKey: .state)
        case .withheld: try fields.encode("withheld", forKey: .state)
        case .observed(let value):
            try fields.encode("observed", forKey: .state)
            try fields.encode(value, forKey: .value)
        }
    }
}

extension DeliveryTrace.Entry {
    private enum Field: String, CodingKey { case read, invocation, receiver, code, effects }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        try fields.encode(read, forKey: .read)
        try fields.encode(invocation, forKey: .invocation)
        try fields.encode(receiver, forKey: .receiver)
        try fields.encode(code, forKey: .code)
        try fields.encode(effects.map(\.rawValue).sorted(), forKey: .effects)
    }
}

extension DeliveryTrace {
    private enum Field: String, CodingKey { case decision, argument, dispatch, address, accepted, reads, entries }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        try fields.encode(decision, forKey: .decision)
        try fields.encode(argument, forKey: .argument)
        try fields.encode(dispatch, forKey: .dispatch)
        try fields.encode(address, forKey: .address)
        try fields.encode(accepted, forKey: .accepted)
        try fields.encode(ordered(reads), forKey: .reads)
        try fields.encode(ordered(entries), forKey: .entries)
    }

    /// A disputed reference may have multiple projections with the same UUID.
    /// Sort by all released fields, keeping those witnesses together on replay.
    private func ordered<T: Encodable>(_ values: Set<T>) throws -> [T] {
        let encoder = deliveryEncoder()
        return try values.map { (try encoder.encode($0), $0) }
            .sorted { $0.0.lexicographicallyPrecedes($1.0) }
            .map { $0.1 }
    }
}

private func deliveryEncoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return encoder
}
