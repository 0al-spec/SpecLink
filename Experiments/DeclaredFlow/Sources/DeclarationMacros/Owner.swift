import PinnedFlow
import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

@main
struct Plugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [Owner.self, RoleCheck.self]
}

struct RoleCheck: PeerMacro {
    static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol,
                          in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        let (pin, binding) = try Contract.load()
        guard let fn = declaration.as(FunctionDeclSyntax.self),
              case .argumentList(let args) = node.arguments else {
            throw MacroExpansionErrorMessage("Expected an anchored function")
        }
        let consumer = node.attributeName.trimmedDescription == "Consumes"
        let symbol = (consumer ? pin.client.consumer : pin.client.output).anchor.symbol
        let role = consumer ? "consumerRole" : "outputRole"
        guard fn.name.text == symbol, args.first?.expression.trimmedDescription == "\(pin.namespace).\(role)" else {
            throw MacroExpansionErrorMessage("Expected \(symbol) for \(role)")
        }
        if consumer {
            let input = fn.signature.parameterClause.parameters.first?.type.trimmedDescription
            guard let input, args.last?.expression.trimmedDescription == "\\\(input).\(binding.inputMember)" else {
                throw MacroExpansionErrorMessage("Consumer member differs from pinned \(binding.inputMember)")
            }
        }
        return []
    }
}

struct Owner: MemberMacro, PeerMacro {
    static func expansion(of node: AttributeSyntax, providingMembersOf declaration: some DeclGroupSyntax,
                          conformingTo protocols: [TypeSyntax], in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        let (_, binding) = try Contract.load()
        let port = binding.port
        return ["let \(raw: port.name): any \(raw: port.interface)"]
    }

    static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol,
                          in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        let (pin, binding) = try Contract.load()
        guard let owner = declaration.as(StructDeclSyntax.self),
              case .argumentList(let args) = node.arguments,
              let catalog = args.first?.expression, catalog.trimmedDescription == pin.namespace + ".self" else {
            throw MacroExpansionErrorMessage("Expected the pinned catalog type on a binding struct")
        }
        let roles = pin.client
        return ["""
        let dispatch = ObservedFlow(decision: \(raw: roles.decision.anchor.symbol), bind: \(owner.name).callAsFunction,
            consumer: \(raw: roles.consumer.anchor.symbol), output: \(raw: roles.output.anchor.symbol),
            input: \\.\(raw: binding.inputMember),
            roles: Roles(\(catalog).decisionRole, \(catalog).consumerRole, \(catalog).outputRole)) {
            flow, request, owner, policy in
            let key = flow.input
            let recording = flow.record(policy) { id, offer, dropped in
                DecisionRecording(operationID: id, decision: { $0.rawValue },
                    input: { $0[keyPath: key].rawValue }, output: { $0.rawValue },
                    offer: offer, dropped: dropped)
            }
            return try DecisionFlow.observe(recording, decide: { flow.decision(request) },
                bind: flow.bind(owner), consume: { flow.output(flow.consumer($0)) })
        }
        """]
    }
}
