import Foundation
import SpecEvidence
import SpecLink
import Synchronization

enum Path {
    case explicit
    case generated(RouteSpecFlow)

    var name: String {
        switch self {
        case .explicit: "explicit"
        case .generated: "generated"
        }
    }
}

private struct Trial {
    let selected: Route
    let argument: Route
    let returned: Route

    func run(operation: UUID, path: Path, enabled: Bool) -> [DecisionSample] {
        let tape = Mutex([DecisionSample]())
        let projections = Mutex(0)
        let project: @Sendable (Route) -> UInt32 = { value in
            projections.withLock { $0 += 1 }
            return value.rawValue
        }
        let offer: @Sendable (DecisionSample) -> Bool = { sample in
            tape.withLock { $0.append(sample) }
            return true
        }
        var received: [Route] = []
        let bind: (Route) -> FlowInput = { decision in
            precondition(decision == selected)
            // A fixed response can conceal the wrong route reaching the consumer.
            return FlowInput(route: argument == selected ? decision : argument) { actual in
                received.append(actual)
                return returned
            }
        }
        let request = FlowRequest(selected: selected)
        let result: FlowOutput
        switch path {
        case let .generated(adapter):
            result = adapter.observe(request, bind: bind, recording: enabled ? .recording(
                operationID: operation, decision: project, input: { project($0.route) },
                output: { project($0.route) }, offer: offer,
                dropped: { _ in preconditionFailure("Unexpected drop") }) : .disabled)
        case .explicit:
            let recording = DecisionRecording<FlowDecision, FlowInput, FlowOutput>(
                operationID: operation, decision: project, input: { project($0.route) },
                output: { project($0.route) }, offer: offer,
                dropped: { _ in preconditionFailure("Unexpected drop") })
            result = DecisionFlow.observe(enabled ? recording : nil,
                decide: { chooseRoute(request) }, bind: bind, consume: { renderRoute(receiveRoute($0)) })
        }

        precondition(received == [argument] && result.route == returned, "Changed consumer call or return")
        let samples = tape.withLock { $0 }
        precondition(projections.withLock { $0 } == (enabled ? 3 : 0), "Wrong projection count")
        precondition(samples.map(\.code) == (enabled ? [selected, argument, returned].map(\.rawValue) : []))
        if enabled {
            precondition(samples[1].point.follows(samples[0].point) && samples[2].point.follows(samples[1].point))
        }
        return samples
    }
}

@main
enum TrialRunner {
    static func main() throws {
        if CommandLine.arguments.dropFirst() == ["--expect-stale"] {
            do {
                _ = try RouteSpecFlow()
                preconditionFailure("Accepted a stale adapter")
            } catch .staleCatalog {
                print("Rejected stale adapter before the call")
                return
            }
        }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let review = try Review(directory: directory, artifact: CommandLine.arguments[2])
        let generated = try RouteSpecFlow()
        let scenarios = [
            "match": Trial(selected: .coast, argument: .coast, returned: .coast),
            "alternate": Trial(selected: .valley, argument: .valley, returned: .valley),
            "masked": Trial(selected: .coast, argument: .valley, returned: .coast),
            "output": Trial(selected: .coast, argument: .coast, returned: .valley)
        ]
        var eventIDs = Set<String>()
        var calls = Set<UUID>()
        for (name, trial) in scenarios {
            var control: [String: UseReport] = [:]
            for path in [Path.explicit, .generated(generated)] {
                let samples = trial.run(operation: review.operation, path: path, enabled: true)
                let report = try review.report(samples, expected: trial.selected, path: path)
                guard case let .decision(first) = samples[0].point.link else {
                    preconditionFailure("Expected a decision")
                }
                precondition(calls.insert(first.callID).inserted, "Reused call identity")
                for event in report.events {
                    precondition(event.invocationID == "\(first.callID.uuidString)-\(event.sequence)")
                    precondition(eventIDs.insert(event.eventID).inserted, "Reused event identity")
                }

                var reports = [name: report]
                if name == "masked" {
                    // Remove just the argument. Keep the original output and its reference to that argument.
                    reports["gap"] = try review.report([samples[0], samples[2]], expected: trial.selected, path: path)
                    let off = trial.run(operation: review.operation, path: path, enabled: false)
                    precondition(off.isEmpty)
                    print("\(path.name) off: received valley, returned coast, 0 projections, 0 samples")
                }
                for (scenario, report) in reports {
                    check(report, scenario: scenario, selected: trial.selected)
                    let url = directory.appendingPathComponent("\(path.name)-\(scenario).json")
                    try JSONEncoder().encode(report).write(to: url, options: .withoutOverwriting)
                    print("\(path.name) \(scenario): \(report.status.rawValue) \(report.findings.first?.boundary.rawValue ?? "")")
                    switch path {
                    case .explicit:
                        control[scenario] = report
                    case .generated:
                        guard let original = control[scenario] else { preconditionFailure("Missing control") }
                        precondition(report.findings == original.findings && report.matches == original.matches)
                    }
                }
            }
        }
    }

    private static func check(_ report: UseReport, scenario: String, selected: Route) {
        precondition(report.mode == "provider_reported" && report.admission == "not_evaluated")
        let gap = scenario == "gap"
        precondition(report.events.map(\.sequence) == (gap ? [1, 3] : [1, 2, 3]))
        precondition(report.matches.allSatisfy { $0.value == selected.text })
        let boundaries = report.matches.map(\.boundary)
        switch scenario {
        case "masked", "output":
            let masked = scenario == "masked"
            precondition(report.status == .inconsistent && report.findings.count == 1)
            let mismatch = report.findings[0]
            precondition(mismatch.reason == .mismatch && mismatch.expected == "coast" && mismatch.observed == "valley")
            precondition(mismatch.boundary == (masked ? .consumerInput : .output))
            precondition(boundaries == (masked ? [.decision, .output] : [.decision, .consumerInput]))
        case "gap":
            precondition(report.status == .missingEvidence && report.findings.count == 1)
            let finding = report.findings[0]
            precondition(finding.boundary == .consumerInput && finding.reason == .missingEvent)
            precondition(boundaries == [.decision] && report.lastObserved == .output)
        default:
            precondition(report.status == .consistent && report.findings.isEmpty)
            precondition(boundaries == [.decision, .consumerInput, .output])
        }
    }
}
