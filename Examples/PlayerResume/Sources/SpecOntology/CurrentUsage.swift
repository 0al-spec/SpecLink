import Foundation
import ScenarioProjection
import SwiftParser
import SwiftSyntax

/// Check the two direct call sites in this example. This is a source-shape check,
/// not name lookup, arbitrary control-flow analysis or proof that an attempt ran.
struct CurrentUsage {
    static let source = "\(PlayerCheck.example)/Current.swift"
    private let methods: [FunctionDeclSyntax]
    private let locations: SourceLocationConverter

    init(_ data: Data) throws {
        guard let text = String(data: data, encoding: .utf8) else { throw Invalid("expected UTF-8") }
        let tree = Parser.parse(source: text)
        guard !tree.hasError else { throw Invalid("fix Swift syntax in Current") }
        locations = SourceLocationConverter(fileName: Self.source, tree: tree)
        let entries = tree.statements.compactMap { $0.item.as(StructDeclSyntax.self) }.filter { decl in
            decl.name.text == "Current" && decl.attributes.contains {
                $0.as(AttributeSyntax.self)?.attributeName.as(IdentifierTypeSyntax.self)?.name.text == "main"
            }
        }
        guard entries.count == 1, let entry = entries.first else { throw Invalid("restore one @main struct Current") }
        methods = entry.memberBlock.members.compactMap { $0.decl.as(FunctionDeclSyntax.self) }
    }

    func require(_ role: Role, in row: inout Binding) throws {
        let method = role == .resume ? "main" : "show"
        row.function = "\(Self.source)#Current.\(method)"
        row.line = nil
        row.state = .gap
        let matches = methods.filter { $0.name.text == method }
        guard let function = matches.first else { throw Invalid("restore Current.\(method)") }
        row.line = function.startLocation(converter: locations).line
        guard matches.count == 1, function.modifiers.contains(where: { $0.name.text == "static" }),
              let statements = function.body?.statements else {
            throw Bridge.Problem.unsupported("provide one direct static Current.\(method) body")
        }
        if role == .resume {
            try checkAttempts(statements, line: &row.line)
        } else {
            let parameters = function.signature.parameterClause.parameters
            guard parameters.count == 2, let attempt = parameters.last?.secondName?.text else {
                throw Bridge.Problem.unsupported("pass the attempt as the second parameter of Current.show")
            }
            try checkPresentation(statements, attempt: attempt, line: &row.line)
        }
    }

    private func checkAttempts(_ statements: CodeBlockItemListSyntax, line: inout Int?) throws {
        var attempts = Set<String>()
        var consumed = false
        for item in statements {
            if let binding = local(item), let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
               let value = binding.initializer?.value, directCall(value, member: "resume") != nil {
                attempts.insert(name)
            }
            guard let expression = item.item.as(ExprSyntax.self),
                  let call = unwrap(expression).as(FunctionCallExprSyntax.self),
                  call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text == "show" else { continue }
            line = call.startLocation(converter: locations).line
            guard call.arguments.count == 2, let name = call.arguments.last?.expression.as(DeclReferenceExprSyntax.self)?.baseName.text,
                  attempts.contains(name) else {
                throw Invalid("pass a local let from PlaybackBridge.resume directly to show(name, attempt)")
            }
            consumed = true
        }
        guard consumed else { throw Invalid("pass a PlaybackBridge.resume result to show(name, attempt) in Current.main") }
    }

    private func checkPresentation(_ statements: CodeBlockItemListSyntax, attempt: String, line: inout Int?) throws {
        var report: String?
        var found = false
        for item in statements {
            if let binding = local(item), binding.initializer?.value.as(DeclReferenceExprSyntax.self)?.baseName.text == attempt,
               let pair = binding.pattern.as(TuplePatternSyntax.self), pair.elements.count == 2 {
                report = pair.elements.first?.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
            }
            guard let branch = item.item.as(ExpressionStmtSyntax.self)?.expression.as(SwitchExprSyntax.self) else { continue }
            let call = directCall(branch.subject, member: "first")
            if call == nil {
                guard let report else { continue }
                if let helper = branch.subject.as(FunctionCallExprSyntax.self),
                   helper.arguments.contains(where: { $0.expression.as(DeclReferenceExprSyntax.self)?.baseName.text == report }) {
                    line = branch.startLocation(converter: locations).line
                    throw Bridge.Problem.unsupported("switch directly on PlaybackBridge.first(report) instead of a helper")
                }
                guard let access = branch.subject.as(MemberAccessExprSyntax.self), access.declName.baseName.text == "first",
                      access.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == report else { continue }
            }
            line = branch.startLocation(converter: locations).line
            guard !found, let report, let call, call.arguments.count == 1,
                  call.arguments.first?.expression.as(DeclReferenceExprSyntax.self)?.baseName.text == report else {
                throw Invalid("switch directly on PlaybackBridge.first(report) using the report from this attempt")
            }
            found = true
        }
        guard found else { throw Invalid("restore switch PlaybackBridge.first(report) in Current.show") }
    }

    private func local(_ item: CodeBlockItemSyntax) -> PatternBindingSyntax? {
        guard let decl = item.item.as(VariableDeclSyntax.self), decl.bindingSpecifier.text == "let",
              decl.bindings.count == 1 else { return nil }
        return decl.bindings.first
    }

    private func unwrap(_ expr: ExprSyntax) -> ExprSyntax { expr.as(TryExprSyntax.self)?.expression ?? expr }

    private func directCall(_ expr: ExprSyntax, member: String) -> FunctionCallExprSyntax? {
        guard let call = unwrap(expr).as(FunctionCallExprSyntax.self),
              let access = call.calledExpression.as(MemberAccessExprSyntax.self),
              access.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == "PlaybackBridge",
              access.declName.baseName.text == member else { return nil }
        return call
    }
}
