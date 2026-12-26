import CatalogModel

/// Compare exits across runs. End and point identities are local to one case.
struct OutputComparison: Encodable {
    struct Change: Encodable {
        let points, duplicates, unmatched: Int
    }

    struct Delta: Encodable {
        let change: Change
        let caseID: String
        let lost, gained: [String]
        let baseline, variant: CaseMeasurement.Summary
        let baselineRemovedBackground, variantRemovedBackground: [String]?
        let baselineRemoval, variantRemoval: CaseMeasurement.Rate

        init(_ first: Observation, _ second: Observation) throws {
            guard let a = first.after, let b = second.after else {
                throw Catalog.Problem("missing output")
            }
            let left = try Boundary(a)
            let right = try Boundary(b)
            change = Change(points: right.points.count - left.points.count,
                            duplicates: right.duplicates - left.duplicates,
                            unmatched: right.unmatched - left.unmatched)
            caseID = first.caseID
            baseline = CaseMeasurement.Summary(left)
            variant = CaseMeasurement.Summary(right)
            lost = left.covered.subtracting(right.covered).sorted()
            gained = right.covered.subtracting(left.covered).sorted()
            let original = try first.measure()
            let changed = try second.measure()
            baselineRemovedBackground = original.removedBackground
            variantRemovedBackground = changed.removedBackground
            baselineRemoval = original.backgroundRemoval
            variantRemoval = changed.backgroundRemoval
        }
    }

    struct Total: Encodable {
        let points, covered, duplicates, unmatched: Int
        let removedBackground: Int?
        let backgroundRemoval: CaseMeasurement.Rate

        init(_ summaries: [CaseMeasurement.Summary], _ rates: [CaseMeasurement.Rate]) {
            points = summaries.reduce(0) { $0 + $1.points }
            covered = summaries.reduce(0) { $0 + $1.covered.count }
            duplicates = summaries.reduce(0) { $0 + $1.duplicates }
            unmatched = summaries.reduce(0) { $0 + $1.unmatched }
            var numerator = 0
            var denominator = 0
            for rate in rates {
                switch rate {
                case let .fraction(n, d):
                    numerator += n
                    denominator += d
                case .zeroDenominator: continue
                case .missingLabels, .missingBoundary:
                    removedBackground = nil
                    backgroundRemoval = rate
                    return
                }
            }
            removedBackground = numerator
            backgroundRemoval = denominator == 0 ? .zeroDenominator : .fraction(numerator, denominator)
        }
    }

    struct Aggregate: Encodable {
        let lost, gained: Int
        let baseline, variant: Total
        let change: Change
    }

    let cases: [Delta]
    let aggregate: Aggregate

    init(_ baseline: ObservationRun, _ variant: ObservationRun) throws {
        let changed = Dictionary(uniqueKeysWithValues: variant.cases.map { ($0.caseID, $0) })
        cases = try baseline.cases.sorted { $0.caseID < $1.caseID }.map { item in
            guard let other = changed[item.caseID] else { throw Catalog.Problem("missing case") }
            return try Delta(item, other)
        }
        let change = Change(points: cases.reduce(0) { $0 + $1.change.points },
                            duplicates: cases.reduce(0) { $0 + $1.change.duplicates },
                            unmatched: cases.reduce(0) { $0 + $1.change.unmatched })
        aggregate = Aggregate(lost: cases.reduce(0) { $0 + $1.lost.count },
                              gained: cases.reduce(0) { $0 + $1.gained.count },
                              baseline: Total(cases.map(\.baseline), cases.map(\.baselineRemoval)),
                              variant: Total(cases.map(\.variant), cases.map(\.variantRemoval)),
                              change: change)
    }
}
