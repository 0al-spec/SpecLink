import CatalogModel
import Foundation

/// A fixed-map pilot. Each output is paired with the same original input.
struct Experiment: Decodable {
    struct Control: Decodable {
        let caseID, mode, planeDigest, samplesDigest, initializationDigest: String
    }

    struct Arm: Decodable {
        let residualScale: Double
        let controls: [Control]
        let immediate, final: ObservationRun
    }

    let baseline, `repeat`, variant: Arm

    struct Report: Encodable {
        enum Result {
            case incompatible([String])
            case comparable(Deltas)
        }

        let kind = "controlled_comparison"
        let admission = "not_evaluated"
        let selection: Binding.Report
        let experimentDigest: String
        let runIDs: [String: String]
        let residualScales: [String: Double]
        let result: Result

        var comparable: Bool { deltas != nil }
        var incompatibleFields: [String] {
            if case let .incompatible(fields) = result { return fields }
            return []
        }
        var deltas: Deltas? {
            if case let .comparable(value) = result { return value }
            return nil
        }

        enum CodingKeys: CodingKey {
            case kind, admission, selection, runIDs, residualScales, comparable, incompatibleFields, deltas, origin, experimentDigest
        }

        func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(kind, forKey: .kind)
            try values.encode(admission, forKey: .admission)
            try values.encode(selection, forKey: .selection)
            try values.encode(experimentDigest, forKey: .experimentDigest)
            try values.encodeIfPresent(deltas?.origin, forKey: .origin)
            try values.encode(runIDs, forKey: .runIDs)
            try values.encode(residualScales, forKey: .residualScales)
            try values.encode(comparable, forKey: .comparable)
            try values.encode(incompatibleFields, forKey: .incompatibleFields)
            try values.encodeIfPresent(deltas, forKey: .deltas)
        }
    }

    struct Deltas: Encodable {
        let origin: Observation.Origin
        let immediate, final: OutputComparison

        enum CodingKeys: CodingKey { case immediate, final }
    }

    static func compare(_ bytes: Data, at selection: Binding.Report) throws -> Report {
        try replay(bytes, at: selection).report
    }

    static func replay(_ bytes: Data, at selection: Binding.Report) throws -> (experiment: Self, report: Report) {
        let experiment = try CheckedJSON.decode(Self.self, from: bytes)
        return (experiment, try experiment.compare(at: selection, digest: Catalog.sha256(bytes)))
    }

    private func compare(at selection: Binding.Report, digest: String) throws -> Report {
        let arms = [("baseline", baseline), ("repeat", self.repeat), ("variant", variant)]
        var issues = [String]()
        var ids = Set<String>()
        var hits = Set<[String]>()
        for (name, arm) in arms {
            if !ids.insert(arm.immediate.runID).inserted { issues.append("\(name).runID") }
            issues += arm.controlIssues(name, baseline: baseline)
            issues += arm.pairingIssues(name, hits: &hits)
            issues += try stageIssues(arm.immediate, name, "PlaneGate", baseline.immediate, selection)
            issues += try stageIssues(arm.final, name, "ColorPlateaus", baseline.final, selection)
        }
        let result: Report.Result
        if issues.isEmpty {
            guard let origin = baseline.immediate.cases.first?.origin else { throw Catalog.Problem("missing case") }
            result = .comparable(try Deltas(
                origin: origin,
                immediate: OutputComparison(baseline.immediate, variant.immediate),
                final: OutputComparison(baseline.final, variant.final)
            ))
        } else {
            result = .incompatible(issues.sorted())
        }
        return Report(
            selection: selection, experimentDigest: digest,
            runIDs: Dictionary(uniqueKeysWithValues: arms.map { ($0.0, $0.1.immediate.runID) }),
            residualScales: Dictionary(uniqueKeysWithValues: arms.map { ($0.0, $0.1.residualScale) }),
            result: result
        )
    }

    private func stageIssues(_ run: ObservationRun, _ name: String, _ boundary: String,
                             _ control: ObservationRun, _ selection: Binding.Report) throws -> [String] {
        let path = "\(name).\(boundary)"
        var issues = [String]()
        if run.binding != selection.address {
            issues.append("\(path).binding")
        } else {
            _ = try run.measure(at: selection)
        }
        if run.afterBoundary != boundary { issues.append("\(path).afterBoundary") }
        let inputs = baseline.immediate.byID
        let fixed = control.byID
        issues += run.contextDifferences(from: baseline.immediate).map { "\(path).\($0)" }
        if run.byID.keys != inputs.keys { issues.append("\(path).caseID") }
        for item in run.cases {
            guard let input = inputs[item.caseID] else { continue }
            let prefix = "\(path)[\(item.caseID)]"
            issues += item.differences(from: input).map { "\(prefix).\($0)" }
            let original = fixed[item.caseID]?.after
            if name == "repeat", item.after.map(Set.init) != original.map(Set.init) {
                issues.append("\(prefix).after")
            }
            if name == "variant", boundary == "PlaneGate", let original, let changed = item.after {
                // With identical samples and plane, widening the gate can only retain more points.
                let smaller = variant.residualScale > 1 ? original : changed
                let larger = variant.residualScale > 1 ? changed : original
                if !Set(smaller).isSubset(of: Set(larger)) { issues.append("\(prefix).monotonicity") }
            }
        }
        return issues
    }
}

private extension Experiment.Arm {
    func controlIssues(_ name: String, baseline: Self) -> [String] {
        var issues = [String]()
        if !residualScale.isFinite || residualScale <= 0 || (name == "variant" ? residualScale == 1 : residualScale != 1) {
            issues.append("\(name).residualScale")
        }
        let reference = baseline.controls.byID
        let rows = controls.byID
        if controls.count != rows.count || Set(rows.keys) != Set(baseline.immediate.byID.keys) {
            issues.append("\(name).controls.caseID")
        }
        for row in controls {
            let path = "\(name).controls[\(row.caseID)]"
            guard let fixed = reference[row.caseID] else { continue }
            if row.mode != "relief" || row.mode != fixed.mode { issues.append("\(path).mode") }
            for (field, value, original) in [
                ("planeDigest", row.planeDigest, fixed.planeDigest),
                ("samplesDigest", row.samplesDigest, fixed.samplesDigest),
                ("initializationDigest", row.initializationDigest, fixed.initializationDigest)
            ] {
                if !Catalog.isSHA256(value) || value != original { issues.append("\(path).\(field)") }
            }
        }
        return issues
    }

    func pairingIssues(_ name: String, hits: inout Set<[String]>) -> [String] {
        var issues = [String]()
        if final.runID != immediate.runID { issues.append("\(name).final.runID") }
        let outputs = final.byID
        for item in immediate.cases {
            let path = "\(name).final[\(item.caseID)]"
            if let operation = item.operation, let invocation = item.invocation,
               !hits.insert([operation, invocation]).inserted {
                issues.append("\(name).immediate[\(item.caseID)].directReference")
            }
            guard let paired = outputs[item.caseID] else { continue }
            if item.operation != paired.operation { issues.append("\(path).operation") }
            if item.invocation != paired.invocation { issues.append("\(path).invocation") }
            if let final = paired.after, !Set(final).isSubset(of: Set(item.after ?? [])) {
                issues.append("\(path).after.pointID")
            }
        }
        return issues
    }
}

private extension Array where Element == Experiment.Control {
    var byID: [String: Element] {
        Dictionary(map { ($0.caseID, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

private extension ObservationRun {
    var byID: [String: Observation] {
        Dictionary(cases.map { ($0.caseID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func contextDifferences(from other: Self) -> [String] {
        var fields = [String]()
        if cases.contains(where: { $0.origin != other.cases.first?.origin }) { fields.append("origin") }
        if build != other.build { fields.append("build") }
        if revision != other.revision { fields.append("revision") }
        if device != other.device { fields.append("device") }
        if os != other.os { fields.append("os") }
        if configuration != other.configuration { fields.append("configuration") }
        if producerDigest != other.producerDigest { fields.append("producerDigest") }
        if toolVersion != other.toolVersion { fields.append("toolVersion") }
        if metricVersion != other.metricVersion { fields.append("metricVersion") }
        if matching != other.matching { fields.append("matching") }
        if split != other.split { fields.append("split") }
        if exclusions.sorted() != other.exclusions.sorted() { fields.append("exclusions") }
        if beforeBoundary != other.beforeBoundary { fields.append("beforeBoundary") }
        return fields
    }
}

private extension Observation {
    func differences(from input: Self) -> [String] {
        var fields = [String]()
        if inputDigest != input.inputDigest { fields.append("inputDigest") }
        if annotationDigest != input.annotationDigest { fields.append("annotationDigest") }
        if origin != input.origin { fields.append("origin") }
        if backgroundIDs?.sorted() != input.backgroundIDs?.sorted() { fields.append("backgroundIDs") }
        if before == nil || before.map(Set.init) != input.before.map(Set.init) { fields.append("before") }
        if let after {
            if !Set(after).isSubset(of: Set(before ?? [])) { fields.append("after.pointID") }
        } else {
            fields.append("after")
        }
        return fields
    }
}
