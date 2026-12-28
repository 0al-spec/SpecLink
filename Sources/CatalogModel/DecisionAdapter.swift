import Foundation

extension Catalog {
    /// The local catalog pins the mapping but does not duplicate its two link fields.
    /// The consumer supplies the four Flow type names. An optional binding owns its port.
    public func decisionAdapter(mapping: Data) throws -> String {
        guard let client else { throw Problem("emit-flow requires a local client catalog") }
        guard Self.sha256(mapping) == client.mappingDigest else { throw Problem("Flow mapping digest mismatch") }
        let links = try CheckedJSON.decode(FlowMapping.self, from: mapping).client
        let reserved = Set(["trace_sequence", links.inputLink, links.outputLink])
        guard reserved.count == 3, !reserved.contains(""),
              client.roles.allSatisfy({ !reserved.contains($0.field) }) else {
            throw Problem("Expected distinct flow links and projection fields")
        }
        func function(_ role: ClientBinding.Role) throws -> String {
            let name = role.anchor.symbol
            guard name.first?.isLetter == true,
                  name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }),
                  !["observe", "fields"].contains(name) else {
                throw Problem("Expected a top-level Swift function identifier for \(role.element)")
            }
            return "`\(name)`"
        }
        let select = try function(client.decision)
        let receive = try function(client.consumer)
        let render = try function(client.output)
        let binding = try Self.flowBinding(mapping)
        if binding != nil {
            guard ports.isEmpty, sites[0].requires.isEmpty,
                  !client.roles.contains(where: { ["init", "Binding", "Recording", "BindingDependencies", "BindingSource", "BindingError", "Fields"].contains($0.anchor.symbol) }) else {
                throw Problem("Bound flow requires a decision without ports and distinct Swift symbols")
            }
        }
        let body = binding?.adapter(select: select, receive: receive, render: render, digest: digest)
            ?? explicitAdapter(select: select, receive: receive, render: render)
        return """
        // Generated from the pinned local catalog and mapping. Do not edit.
        import Foundation
        import SpecLink

        private typealias _FlowCatalog = `\(namespace)`

        struct \(namespace)Flow: Sendable {
            enum BindingError: Error { case staleCatalog }

        \(body)

            typealias Fields = (
                element: String, probe: String, field: String, sequence: Int, links: [String: String],
                eventID: String, operationID: UUID, callID: UUID
            )

            func fields(for sample: DecisionSample) -> Fields {
                func row<Stage>(_ role: SpecRole<Stage>, _ ref: DecisionReference<Stage>,
                                _ sequence: Int, _ links: [String: String]) -> Fields {
                    (role.elementID, role.probeID, role.field, sequence, links,
                     role.eventID(for: ref), ref.operationID, ref.callID)
                }
                switch sample.point.link {
                case let .decision(ref):
                    return row(_FlowCatalog.decisionRole, ref, 1, [:])
                case let .input(ref, after: parent):
                    return row(_FlowCatalog.consumerRole, ref, 2,
                        [\(String(reflecting: links.inputLink)): _FlowCatalog.decisionRole.eventID(for: parent)])
                case let .output(ref, after: parent):
                    return row(_FlowCatalog.outputRole, ref, 3,
                        [\(String(reflecting: links.outputLink)): _FlowCatalog.consumerRole.eventID(for: parent)])
                }
            }
        }

        """
    }

    private func explicitAdapter(select: String, receive: String, render: String) -> String {
        """
            init() throws(BindingError) {
                guard _FlowCatalog.decisionRole.catalogDigest == "\(digest)" else {
                    throw .staleCatalog
                }
            }

            enum Recording: Sendable {
                case disabled
                case recording(
                    operationID: UUID,
                    decision: @Sendable (FlowDecision) -> UInt32,
                    input: @Sendable (FlowInput) -> UInt32,
                    output: @Sendable (FlowOutput) -> UInt32,
                    offer: @Sendable (DecisionSample) -> Bool,
                    dropped: @Sendable (DecisionPoint) -> Void)
            }

            func observe(_ _request: FlowRequest, bind _bind: (FlowDecision) -> FlowInput,
                         recording _mode: Recording) -> FlowOutput {
                let _recording: DecisionRecording<FlowDecision, FlowInput, FlowOutput>?
                switch _mode {
                case .disabled:
                    _recording = nil
                case let .recording(id, decision, input, output, offer, dropped):
                    _recording = .init(operationID: id, decision: decision, input: input, output: output,
                                       offer: offer, dropped: dropped)
                }
                return DecisionFlow.observe(_recording,
                    decide: { \(select)(_request) },
                    bind: _bind,
                    consume: { \(render)(\(receive)($0)) })
            }
        """
    }
}

private struct FlowMapping: Decodable {
    struct Links: Decodable {
        let inputLink, outputLink: String
        let bind: FlowBinding?
    }
    let client: Links
}

// A single synchronous binding owns a single port. The decision site stays port-free.
// As with link names, only the exact mapping pinned by the catalog can supply this data.
private struct FlowBinding: Decodable {
    let port: Catalog.Port
    let inputMember: String

    func adapter(select: String, receive: String, render: String, digest: String) -> String {
        """
        \(Catalog.dependencies([port], source: "BindingSource", type: "BindingDependencies"))

            struct Binding: Sendable {
                let deps: BindingDependencies
            }
            private let _binding: Binding

            init(_ dependencies: BindingDependencies) throws(BindingError) {
                guard _FlowCatalog.decisionRole.catalogDigest == "\(digest)" else {
                    throw .staleCatalog
                }
                _binding = Binding(deps: dependencies)
            }

            enum Recording: Sendable {
                case disabled
                case recording(operationID: UUID, offer: @Sendable (DecisionSample) -> Bool,
                               dropped: @Sendable (DecisionPoint) -> Void)
            }

            func observe(_ _request: FlowRequest, recording _mode: Recording = .disabled) throws -> FlowOutput {
                let _recording: DecisionRecording<FlowDecision, FlowInput, FlowOutput>?
                switch _mode {
                case .disabled:
                    _recording = nil
                case let .recording(id, offer, dropped):
                    _recording = .init(operationID: id,
                        decision: { $0.rawValue },
                        input: { (_value: FlowInput) in
                            let _actual: FlowDecision = _value.`\(inputMember)`
                            return _actual.rawValue
                        },
                        output: { $0.rawValue }, offer: offer, dropped: dropped)
                }
                return try DecisionFlow.observe(_recording,
                    decide: { \(select)(_request) },
                    bind: { try _binding($0) },
                    consume: { \(render)(\(receive)($0)) })
            }
        """
    }
}

extension Catalog {
    /// Validate the opt-in mapping during projection, before a digest is pinned.
    package static func validateFlowBinding(_ mapping: Data) throws {
        _ = try flowBinding(mapping)
    }

    private static func flowBinding(_ mapping: Data) throws -> FlowBinding? {
        let links = try CheckedJSON.decode(FlowMapping.self, from: mapping).client
        guard let raw = try JSONSerialization.jsonObject(with: mapping) as? [String: Any],
              let client = raw["client"] as? [String: Any], client.keys.contains("bind") else { return nil }
        func identifier(_ name: String) -> Bool {
            name.first?.isLetter == true &&
                name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
        }
        let roles = ["decision", "consumer", "output"]
        guard roles.allSatisfy({ key in
                  guard let role = client[key] as? [String: Any] else { return false }
                  return Set(role.keys) == ["element", "field"]
              }),
              let binding = links.bind, let bind = client["bind"] as? [String: Any],
              Set(bind.keys) == ["inputMember", "port"], let port = bind["port"] as? [String: Any],
              Set(port.keys) == ["capability", "name", "interface"],
              (raw["ports"] as? [Any])?.isEmpty == true, (client["requires"] as? [Any])?.isEmpty == true,
              !binding.port.capability.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              identifier(binding.port.name), identifier(binding.port.interface),
              identifier(binding.inputMember) else {
            throw Problem("Expected one binding port, one input member and a decision without ports")
        }
        return binding
    }
}
