import Foundation

extension Catalog {
    /// The local catalog pins the mapping but does not duplicate its two link fields.
    /// The consumer supplies the four Flow type names and the binding closure.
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
        return """
        // Generated from the pinned local catalog and mapping. Do not edit.
        import Foundation
        import SpecLink

        private typealias _FlowCatalog = `\(namespace)`

        struct \(namespace)Flow: Sendable {
            enum BindingError: Error { case staleCatalog }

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
}

private struct FlowMapping: Decodable {
    struct Links: Decodable { let inputLink, outputLink: String }
    let client: Links
}
