/// Public fields are counts, measured rates and fixed vocabulary only.
struct ObservationSummary: Encodable {
    struct Counts: Encodable {
        let points, covered, duplicates, unmatched: Int

        init(_ observed: [CaseMeasurement.Summary]) {
            points = observed.reduce(0) { $0 + $1.points }
            covered = observed.reduce(0) { $0 + $1.covered.count }
            duplicates = observed.reduce(0) { $0 + $1.duplicates }
            unmatched = observed.reduce(0) { $0 + $1.unmatched }
        }
    }

    struct Group: Encodable {
        let origin: Observation.Origin
        let rows: [CaseMeasurement]

        private enum Key: CodingKey {
            case origin, caseCount, missingBefore, missingAfter, before, after, lost, gained, loss, backgroundRemoval
        }

        func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: Key.self)
            try fields.encode(origin, forKey: .origin)
            try fields.encode(rows.count, forKey: .caseCount)
            let inputs = rows.compactMap(\.before)
            let outputs = rows.compactMap(\.after)
            try fields.encode(rows.count - inputs.count, forKey: .missingBefore)
            try fields.encode(rows.count - outputs.count, forKey: .missingAfter)
            let before = Counts(inputs)
            if inputs.count == rows.count { try fields.encode(before, forKey: .before) }
            if outputs.count == rows.count { try fields.encode(Counts(outputs), forKey: .after) }
            let losses = rows.compactMap(\.lost)
            let gains = rows.compactMap(\.gained)
            guard inputs.count == rows.count, outputs.count == rows.count,
                  losses.count == rows.count, gains.count == rows.count else {
                try fields.encode(CaseMeasurement.Rate.missingBoundary, forKey: .loss)
                try fields.encode(CaseMeasurement.Rate.missingBoundary, forKey: .backgroundRemoval)
                return
            }
            let lost = losses.reduce(0) { $0 + $1.count }
            let loss: CaseMeasurement.Rate = before.covered == 0 ? .zeroDenominator : .fraction(lost, before.covered)
            let total = OutputComparison.Total(outputs, rows.map(\.backgroundRemoval))
            try fields.encode(lost, forKey: .lost)
            try fields.encode(gains.reduce(0) { $0 + $1.count }, forKey: .gained)
            try fields.encode(loss, forKey: .loss)
            try fields.encode(total.backgroundRemoval, forKey: .backgroundRemoval)
        }
    }

    let kind = "observation_summary"
    let admission = "not_evaluated"
    let groups: [Group]

    init(_ report: ObservationRun.Report) {
        let pairs = zip(report.run.cases, report.measurements)
        groups = [Observation.Origin.direct, .reconstructed].map { origin in
            Group(origin: origin, rows: pairs.filter { $0.0.origin == origin }.map(\.1))
        }.filter { !$0.rows.isEmpty }
    }
}

enum ComparisonSummary: Encodable {
    case incompatible
    case comparable(Observation.Origin, OutputComparison.Aggregate, OutputComparison.Aggregate)

    init(_ report: Experiment.Report) {
        switch report.result {
        case .incompatible: self = .incompatible
        case let .comparable(values):
            self = .comparable(values.origin, values.immediate.aggregate, values.final.aggregate)
        }
    }

    private enum Key: CodingKey { case kind, admission, comparable, origin, immediate, final }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Key.self)
        try fields.encode("comparison_summary", forKey: .kind)
        try fields.encode("not_evaluated", forKey: .admission)
        switch self {
        case .incompatible:
            try fields.encode(false, forKey: .comparable)
        case let .comparable(origin, immediate, final):
            try fields.encode(true, forKey: .comparable)
            try fields.encode(origin, forKey: .origin)
            try fields.encode(immediate, forKey: .immediate)
            try fields.encode(final, forKey: .final)
        }
    }
}
