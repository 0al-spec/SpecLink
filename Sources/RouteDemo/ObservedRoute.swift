import Foundation
import RouteExample
import SpecLink

/// A local run of the route example. Nothing here reads the verifier's plan
/// or synthesizes a consumer observation from the decision afterwards.
enum ObservedRoute {
    struct Request { let route: Route? }
    struct Response { let name: String? }

    static func respond(_ request: Request) -> Response {
        Response(name: request.route?.rawValue)
    }

    static func run(_ arguments: [String]) throws {
        guard arguments.count == 3 || (arguments.count == 4 && arguments[3] == "--no-path"),
              !arguments[0].isEmpty, !arguments[2].isEmpty else {
            throw Usage()
        }
        let directory = URL(fileURLWithPath: arguments[2], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let routes: [Route] = [.ridge, .coast, .valley]
        let roads = RoadSnapshot(closed: arguments.count == 4 ? Set(routes) : [.ridge])
        let log = RouteJournal(operation: arguments[0], artifact: arguments[1])
        let candidates = routes.enumerated().map { index, route in
            let open = roads.isOpen(route)
            log.record(.attempt, ["invocation_order": String(index), "component_id": route.rawValue,
                                  "candidate_outcome": open ? "route" : "no_path"])
            return Candidate(route, isPassable: open)
        }

        // These fixtures have unique names. Project each observed value on its
        // own, including a nil input or output for an unsuccessful selection.
        func fields(_ name: String?) -> [String: String] {
            guard let name else { return ["result_kind": "no_path"] }
            let index = routes.firstIndex { $0.rawValue == name } ?? -1
            return ["result_kind": "route", "selected_candidate_reference": "candidate:\(index):route",
                    "selected_component_id": name, "selected_element_id": "route-check"]
        }
        let response = DecisionFlow.run(
            decide: { selectRoute(candidates) },
            bind: Request.init,
            consume: respond,
            onDecision: { choice in
                var value = fields(choice?.rawValue)
                value["rule_id"] = "choose-open-route"
                value["rule_match"] = choice == nil ? "no_match" : "matched"
                value["selection_decision"] = choice == nil ? "no_route" : "first_available"
                value["ordered_candidate_references"] = candidates.enumerated().map { index, candidate in
                    "candidate:\(index):" + (candidate.isPassable ? "route" : "no_path")
                }.joined(separator: ";")
                return log.record(.decision, value)
            },
            onInput: { request, decisionID in
                var value = fields(request.route?.rawValue)
                value["decision_event_id"] = decisionID
                return log.record(.input, value)
            },
            onReturn: { response, inputID in
                var value = fields(response.name)
                value["consumer_event_id"] = inputID
                log.record(.output, value)
            }
        )
        try log.write(to: directory)
        print("domain result=\(response.name ?? "noPath")")
    }

    private struct Usage: Error, CustomStringConvertible {
        let description = "Usage: route-demo --observe-use OPERATION ARTIFACT NEW_DIRECTORY [--no-path]"
    }
}

/// Demo provider for the separately pinned Observed/passport.json. Keep I/O
/// outside the decision and identify the fixture honestly as a local demo.
private final class RouteJournal {
    enum Site: String {
        case attempt, decision = "entry", input, output = "result"

        var source: (element: String, path: String, symbol: String) {
            let route = "Sources/RouteExample/RouteExample.swift"
            let demo = "Sources/RouteDemo/ObservedRoute.swift"
            switch self {
            case .attempt: return ("route-check", route, "RoadSnapshot.isOpen")
            case .decision: return ("candidate-selection", route, "RouteSelector.callAsFunction")
            case .input: return ("route-consumer", demo, "ObservedRoute.respond")
            case .output: return ("route-output", demo, "ObservedRoute.run")
            }
        }
    }

    private let operation, artifact: String
    private var events: [[String: Any]] = []

    init(operation: String, artifact: String) {
        self.operation = operation
        self.artifact = artifact
    }

    @discardableResult
    func record(_ site: Site, _ values: [String: String]) -> String {
        let id = UUID().uuidString
        let source = site.source
        var fields = values
        fields["trace_sequence"] = String(events.count + 1)
        fields["source_repository"] = "route-demo"
        fields["source_revision"] = "fixture"
        fields["source_path"] = source.path
        fields["source_symbol"] = source.symbol
        fields["contract_ref_id"] = "route-contract"
        fields["spec_id"] = "DEMO-SPEC-0001"
        fields["spec_review_state"] = "reviewed"
        fields["scenario_id"] = "DEMO-ROUTE-001"
        fields["spec_digest"] = "sha256:3ac2eca00e1f6aa0b36124ae80c7ff3e61d6096c3dbb83c425efc1a68bff83cf"
        events.append([
            "artifact_kind": "feature_observation", "schema_version": 1,
            "event_name": "fp.feature.code_path.executed",
            "feature_passport": [
                "feature_id": "feature.demo.route", "passport_id": "fp.demo.route", "version": "0.4.0",
                "digest": "sha256:1090b203b0a0b368861b0d19f0a638af22635e19febafe772d9586eb351f7579",
                "probe_id": "demo.route.\(site.rawValue)"
            ],
            "implementation_element_id": source.element,
            "delivery": ["environment": "local", "platform": "fixture",
                         "git_sha": "fixture", "artifact_digest": artifact],
            "runtime": ["operation_id": operation, "invocation_id": UUID().uuidString],
            "observation": ["occurred_at": ISO8601DateFormatter().string(from: Date()),
                            "result": "success", "attributes": fields] as [String: Any],
            "integrity": ["event_id": id, "idempotency_key": id]
        ])
        return id
    }

    func write(to directory: URL) throws {
        for (offset, event) in events.enumerated() {
            let bytes = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys, .prettyPrinted])
            try bytes.write(to: directory.appendingPathComponent("event-\(offset + 1).json"), options: .withoutOverwriting)
        }
    }
}
