import CatalogModel
import Foundation

/// One producer export for a single pinned address and a single pair of boundaries.
struct ObservationRun: Codable {
    let binding: Binding
    let runID, build, revision, device, os, configuration: String
    let producerDigest, toolVersion, metricVersion, matching, split: String
    let beforeBoundary, afterBoundary: String
    let exclusions: [String]
    let cases: [Observation]

    struct Report: Encodable {
        let kind = "quantitative_observation"
        let admission = "not_evaluated"
        let selection: Binding.Report
        let run: ObservationRun
        let measurements: [CaseMeasurement]
    }

    func measure(at selection: Binding.Report) throws -> Report {
        guard binding == selection.address else { throw Catalog.Problem("different binding") }
        try requireText([runID, build, revision, device, os, configuration, toolVersion,
                         metricVersion, matching, split, beforeBoundary, afterBoundary] + exclusions)
        guard Catalog.isSHA256(producerDigest), beforeBoundary != afterBoundary,
              !cases.isEmpty, Set(cases.map(\.caseID)).count == cases.count else {
            throw Catalog.Problem("invalid run or repeated case")
        }
        var invocations = Set<String>()
        for item in cases {
            switch item.origin {
            case .direct:
                guard let operation = item.operation, let invocation = item.invocation,
                      invocations.insert(invocation).inserted else {
                    throw Catalog.Problem("missing or repeated direct reference")
                }
                try requireText([operation, invocation])
            case .reconstructed:
                guard item.operation == nil, item.invocation == nil else {
                    throw Catalog.Problem("reconstruction cannot claim a direct reference")
                }
            }
        }
        return try Report(selection: selection, run: self, measurements: cases.map { try $0.measure() })
    }
}

private func requireText(_ fields: [String]) throws {
    guard fields.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
        throw Catalog.Problem("blank observation field")
    }
}

struct Observation: Codable {
    enum Origin: String, Codable { case direct, reconstructed }

    struct Point: Codable {
        let pointID: String
        let endID: String?
    }

    let caseID, inputDigest, annotationDigest: String
    let origin: Origin
    let operation, invocation: String?
    let before, after: [Point]?
    let backgroundIDs: [String]?

    func measure() throws -> CaseMeasurement {
        try requireText([caseID])
        guard Catalog.isSHA256(inputDigest), Catalog.isSHA256(annotationDigest) else {
            throw Catalog.Problem("invalid case digest")
        }
        let entry = try before.map(Boundary.init)
        let exit = try after.map(Boundary.init)
        if let entry, let exit {
            for (id, point) in entry.points {
                if let retained = exit.points[id], point.endID != retained.endID {
                    throw Catalog.Problem("inconsistent match for retained point")
                }
            }
        }
        if let backgroundIDs {
            try requireText(backgroundIDs)
            guard Set(backgroundIDs).count == backgroundIDs.count,
                  entry.map({ Set(backgroundIDs).isSubset(of: $0.points.keys) }) ?? true else {
                throw Catalog.Problem("expected distinct labels on input points")
            }
        }
        return CaseMeasurement(caseID: caseID, before: entry, after: exit, backgroundIDs: backgroundIDs)
    }
}

private struct Boundary {
    let points: [String: Observation.Point]
    let covered: Set<String>
    let unmatched, duplicates: Int

    init(_ points: [Observation.Point]) throws {
        var indexed = [String: Observation.Point]()
        for point in points {
            try requireText([point.pointID])
            if let end = point.endID { try requireText([end]) }
            guard indexed.updateValue(point, forKey: point.pointID) == nil else {
                throw Catalog.Problem("repeated point ID")
            }
        }
        self.points = indexed
        covered = Set(points.compactMap(\.endID))
        unmatched = points.count { $0.endID == nil }
        duplicates = points.count - unmatched - covered.count
    }
}

struct CaseMeasurement: Encodable {
    struct Summary: Encodable {
        let points, duplicates, unmatched: Int
        let covered: [String]

        fileprivate init(_ boundary: Boundary) {
            points = boundary.points.count
            duplicates = boundary.duplicates
            unmatched = boundary.unmatched
            covered = boundary.covered.sorted()
        }
    }

    enum Rate: Encodable, Equatable {
        case fraction(Int, Int)
        case zeroDenominator
        case missingBoundary
        case missingLabels

        private enum Key: CodingKey { case numerator, denominator, unavailable }

        func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: Key.self)
            switch self {
            case let .fraction(n, d):
                try fields.encode(n, forKey: .numerator)
                try fields.encode(d, forKey: .denominator)
            case .zeroDenominator:
                try fields.encode(0, forKey: .numerator)
                try fields.encode(0, forKey: .denominator)
                try fields.encode("zero_denominator", forKey: .unavailable)
            case .missingBoundary:
                try fields.encode("missing_boundary", forKey: .unavailable)
            case .missingLabels:
                try fields.encode("missing_labels", forKey: .unavailable)
            }
        }
    }

    let caseID: String
    let before, after: Summary?
    let lost, gained, removedBackground: [String]?
    let loss, backgroundRemoval: Rate

    fileprivate init(caseID: String, before: Boundary?, after: Boundary?, backgroundIDs: [String]?) {
        self.caseID = caseID
        self.before = before.map(Summary.init)
        self.after = after.map(Summary.init)
        guard let before, let after else {
            lost = nil
            gained = nil
            removedBackground = nil
            loss = .missingBoundary
            backgroundRemoval = .missingBoundary
            return
        }
        let missing = before.covered.subtracting(after.covered)
        lost = missing.sorted()
        gained = after.covered.subtracting(before.covered).sorted()
        loss = before.covered.isEmpty ? .zeroDenominator : .fraction(missing.count, before.covered.count)
        if let backgroundIDs {
            let removed = Set(backgroundIDs).subtracting(after.points.keys)
            removedBackground = removed.sorted()
            backgroundRemoval = backgroundIDs.isEmpty ? .zeroDenominator : .fraction(removed.count, backgroundIDs.count)
        } else {
            removedBackground = nil
            backgroundRemoval = .missingLabels
        }
    }
}
