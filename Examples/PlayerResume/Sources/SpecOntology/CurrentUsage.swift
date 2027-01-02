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
        let uses = ClientUses(viewMode: .sourceAccurate)
        uses.walk(statements)
        var attempts = Set<String>()
        var checked = Set<SyntaxIdentifier>()
        for item in statements {
            if let binding = local(item), let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
               let value = binding.initializer?.value, directCall(value, member: "resume") != nil {
                attempts.insert(name)
            }
            guard let expression = item.item.as(ExprSyntax.self),
                  let call = unwrap(expression).as(FunctionCallExprSyntax.self),
                  ClientUses.isShow(call) else { continue }
            line = call.startLocation(converter: locations).line
            guard call.arguments.count == 2, let name = call.arguments.last?.expression.as(DeclReferenceExprSyntax.self)?.baseName.text,
                  attempts.contains(name) else {
                throw Invalid("pass a local let from PlaybackBridge.resume directly to show(name, attempt)")
            }
            checked.insert(call.id)
        }
        if let extra = uses.displays.first(where: { !checked.contains($0.id) }) {
            line = extra.startLocation(converter: locations).line
            throw Bridge.Problem.unsupported("move show(name, attempt) to a direct statement in Current.main")
        }
        guard !checked.isEmpty else { throw Invalid("pass a PlaybackBridge.resume result to show(name, attempt) in Current.main") }
    }

    private func checkPresentation(_ statements: CodeBlockItemListSyntax, attempt: String, line: inout Int?) throws {
        let uses = ClientUses(viewMode: .sourceAccurate)
        uses.walk(statements)
        let pairs = uses.pairs.filter { $0.initializer?.value.as(DeclReferenceExprSyntax.self)?.baseName.text == attempt }
        if let duplicate = pairs.dropFirst().first {
            line = duplicate.startLocation(converter: locations).line
            throw Bridge.Problem.unsupported("unpack \(attempt) once in a direct let in Current.show")
        }
        var report: String?
        var checked = Set<SyntaxIdentifier>()
        for item in statements {
            if let binding = local(item), binding.id == pairs.first?.id,
               let pair = binding.pattern.as(TuplePatternSyntax.self), pair.elements.count == 2 {
                report = pair.elements.first?.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
            }
            guard let branch = item.item.as(ExpressionStmtSyntax.self)?.expression.as(SwitchExprSyntax.self) else { continue }
            guard let report else { continue }
            if !isPresentation(branch.subject, report: report) {
                guard let helper = branch.subject.as(FunctionCallExprSyntax.self),
                      helper.arguments.contains(where: { $0.expression.as(DeclReferenceExprSyntax.self)?.baseName.text == report }) else { continue }
                line = branch.startLocation(converter: locations).line
                throw Bridge.Problem.unsupported("switch directly on PlaybackBridge.first(report) instead of a helper")
            }
            line = branch.startLocation(converter: locations).line
            guard checked.isEmpty, let call = directCall(branch.subject, member: "first"), call.arguments.count == 1,
                  call.arguments.first?.expression.as(DeclReferenceExprSyntax.self)?.baseName.text == report else {
                throw Invalid("switch directly on PlaybackBridge.first(report) using the report from this attempt")
            }
            checked.insert(branch.id)
        }
        if let report, let extra = uses.branches.first(where: { !checked.contains($0.id) && isPresentation($0.subject, report: report) }) {
            line = extra.startLocation(converter: locations).line
            throw Bridge.Problem.unsupported("use one direct top-level switch PlaybackBridge.first(report) in Current.show")
        }
        guard !checked.isEmpty else { throw Invalid("restore switch PlaybackBridge.first(report) in Current.show") }
    }

    private func isPresentation(_ subject: ExprSyntax, report: String) -> Bool {
        if directCall(subject, member: "first") != nil { return true }
        if let access = subject.as(MemberAccessExprSyntax.self) {
            return access.declName.baseName.text == "first" && access.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == report
        }
        return false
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

/// Walk all syntax branches, including closures and conditional compilation.
/// Only the direct statements checked above may establish a binding.
private final class ClientUses: SyntaxVisitor {
    var displays = [FunctionCallExprSyntax]()
    var branches = [SwitchExprSyntax]()
    var pairs = [PatternBindingSyntax]()

    static func isShow(_ call: FunctionCallExprSyntax) -> Bool {
        if let name = call.calledExpression.as(DeclReferenceExprSyntax.self) { return name.baseName.text == "show" }
        guard let access = call.calledExpression.as(MemberAccessExprSyntax.self),
              let base = access.base?.as(DeclReferenceExprSyntax.self) else { return false }
        return access.declName.baseName.text == "show" && ["Self", "Current"].contains(base.baseName.text)
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        if Self.isShow(node) { displays.append(node) }
        return .visitChildren
    }

    override func visit(_ node: PatternBindingSyntax) -> SyntaxVisitorContinueKind {
        if node.pattern.is(TuplePatternSyntax.self) { pairs.append(node) }
        return .visitChildren
    }

    override func visit(_ node: SwitchExprSyntax) -> SyntaxVisitorContinueKind {
        branches.append(node)
        return .visitChildren
    }
}
