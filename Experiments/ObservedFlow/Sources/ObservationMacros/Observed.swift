import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

@main
struct Plugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [Observed.self]
}

struct Observed: ExpressionMacro {
    static func expansion(of node: some FreestandingMacroExpansionSyntax,
                          in context: some MacroExpansionContext) throws -> ExprSyntax {
        // Splice syntax nodes only. Neither source lookup nor a type-name table belongs here.
        let args = node.arguments.map(\.expression)
        guard args.count == 6, node.trailingClosure == nil else {
            throw MacroExpansionErrorMessage("Expected a catalog, four functions and an input key path")
        }
        let catalog = args[0]
        return """
        ObservedFlow(decision: \(args[1]), bind: \(args[2]), consumer: \(args[3]),
                     output: \(args[4]), input: \(args[5]),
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
        """
    }
}
