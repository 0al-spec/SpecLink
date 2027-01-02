import Foundation
import ScenarioProjection
import SwiftParser
import SwiftSyntax

/// Follow the returned value, never an arbitrary constructor elsewhere in the file.
/// Only immutable locals, the report switch and direct calls are supported here.
struct Bridge {
    enum Problem: Error { case duplicate(String), unsupported(String) }

    private let locations: SourceLocationConverter
    private let methods: [FunctionDeclSyntax]
    private let aliases: [TypeAliasDeclSyntax]

    init(_ data: Data) throws {
        guard let text = String(data: data, encoding: .utf8) else { throw Invalid("expected UTF-8") }
        let tree = Parser.parse(source: text)
        locations = SourceLocationConverter(fileName: PlayerCheck.source, tree: tree)
        guard !tree.hasError else { throw Invalid("fix Swift syntax in PlaybackBridge") }
        let matches = tree.statements.compactMap { $0.item.as(EnumDeclSyntax.self) }.filter { $0.name.text == "PlaybackBridge" }
        guard matches.count == 1, let bridge = matches.first else {
            throw Invalid("expected one PlaybackBridge enum")
        }
        methods = bridge.memberBlock.members.compactMap { $0.decl.as(FunctionDeclSyntax.self) }
        aliases = bridge.memberBlock.members.compactMap { $0.decl.as(TypeAliasDeclSyntax.self) }
    }

    func projection(_ role: Role, line: inout Int?) throws -> ProjectionCall {
        let matches = methods.filter { $0.name.text == role.rawValue }
        if matches.count > 1 { throw Problem.duplicate("remove duplicate PlaybackBridge.\(role.rawValue) declarations") }
        guard let function = matches.first else { throw Invalid("add static func \(role.rawValue)") }
        line = function.startLocation(converter: locations).line
        guard function.modifiers.contains(where: { $0.name.text == "static" }), let body = function.body else {
            throw Invalid("provide a static function body")
        }
        var scope = Scope()
        var sourceVideo: ExprSyntax?
        for parameter in function.signature.parameterClause.parameters {
            let name = (parameter.secondName ?? parameter.firstName).text
            let type = parameter.type
            scope.types[name] = aliases.first { $0.name.text == type.as(IdentifierTypeSyntax.self)?.name.text }?.initializer.value ?? type
        }
        let value = try scope.result(body.statements)
        let relation: ExprSyntax
        switch role {
        case .resume:
            guard let pair = value.as(TupleExprSyntax.self), pair.elements.count == 2,
                  let report = pair.elements.first, let request = pair.elements.last else {
                throw Invalid("return (report, request) from the Player adapter")
            }
            relation = scope.resolve(request.expression)
            let result = scope.resolve(report.expression)
            let call = (result.as(TryExprSyntax.self)?.expression ?? result).as(FunctionCallExprSyntax.self)
            guard let member = call?.calledExpression.as(MemberAccessExprSyntax.self),
                  member.declName.baseName.text == "resume", let receiver = member.base,
                  let player = scope.resolve(receiver).as(FunctionCallExprSyntax.self),
                  player.calledExpression.trimmedDescription == "Admission.Player",
                  let media = player.arguments.first(where: { $0.label?.text == "media" }),
                  let key = scope.resolve(media.expression).as(MemberAccessExprSyntax.self),
                  key.declName.baseName.text == "id", let video = key.base?.as(DeclReferenceExprSyntax.self) else {
                throw Problem.unsupported("return the report from a direct Admission.Player.resume() call")
            }
            sourceVideo = ExprSyntax(video)
        case .first:
            guard let branch = value.as(SwitchExprSyntax.self),
                  let subject = branch.subject.as(MemberAccessExprSyntax.self), subject.declName.baseName.text == "first",
                  let name = subject.base?.as(DeclReferenceExprSyntax.self)?.baseName.text,
                  scope.types[name]?.trimmedDescription == "Admission.PlaybackReport" else {
                throw Problem.unsupported("switch directly on Admission.PlaybackReport.first")
            }
            var frames = [ExprSyntax]()
            var missing = false
            for item in branch.cases {
                guard let arm = item.as(SwitchCaseSyntax.self), let label = arm.label.as(SwitchCaseLabelSyntax.self),
                      label.caseItems.count == 1, let pattern = label.caseItems.first, pattern.whereClause == nil else {
                    throw Problem.unsupported("handle .observed and .unobserved directly")
                }
                var local = scope
                let output = try local.result(arm.statements)
                let tag = pattern.pattern.tokens(viewMode: .sourceAccurate).first { $0.text == "observed" || $0.text == "unobserved" }?.text
                if tag == "unobserved", output.as(MemberAccessExprSyntax.self)?.declName.baseName.text == tag {
                    missing = true
                } else if tag == "observed", let call = output.as(FunctionCallExprSyntax.self),
                          call.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text == tag,
                          call.arguments.count == 1, let arg = call.arguments.first {
                    frames.append(local.resolve(arg.expression))
                    scope = local
                } else { throw Invalid("return .unobserved on absence and .observed(presentation) on first observation") }
            }
            if frames.count > 1 { throw Problem.duplicate("keep one observed case") }
            guard missing, branch.cases.count == 2, let frame = frames.first else { throw Invalid("bind both first-frame cases") }
            relation = frame
        }
        guard let call = relation.as(FunctionCallExprSyntax.self),
              let generic = call.calledExpression.as(GenericSpecializationExprSyntax.self),
              let type = generic.expression.as(MemberAccessExprSyntax.self),
              type.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == "OntologySDK" else {
            throw Invalid("return a direct OntologySDK relationship constructor or its local let binding")
        }
        line = call.startLocation(converter: locations).line
        return ProjectionCall(name: type.declName.baseName.text, call: call, scope: scope, sourceVideo: sourceVideo)
    }
}

private struct Scope {
    var types = [String: TypeSyntax]()
    var locals = [String: ExprSyntax]()

    mutating func result(_ body: CodeBlockItemListSyntax) throws -> ExprSyntax {
        for statement in body {
            if let returned = statement.item.as(ReturnStmtSyntax.self)?.expression { return resolve(returned) }
            if let expression = statement.item.as(ExpressionStmtSyntax.self)?.expression {
                if expression.is(SwitchExprSyntax.self) { return expression }
                throw Bridge.Problem.unsupported("use direct returns without conditional control flow")
            }
            if let decl = statement.item.as(VariableDeclSyntax.self), decl.bindingSpecifier.text == "let" {
                for binding in decl.bindings {
                    guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
                          let expr = binding.initializer?.value else { continue }
                    guard locals[name] == nil else { throw Bridge.Problem.duplicate("remove duplicate let \(name)") }
                    locals[name] = expr
                    types[name] = binding.typeAnnotation?.type
                }
            } else if statement.item.is(StmtSyntax.self) || statement.item.is(IfExprSyntax.self) ||
                        statement.item.is(IfConfigDeclSyntax.self) {
                throw Bridge.Problem.unsupported("use a direct return with local let bindings")
            }
        }
        if body.count == 1, let expression = body.first?.item.as(ExprSyntax.self) { return resolve(expression) }
        throw Invalid("missing returned value")
    }

    func resolve(_ expression: ExprSyntax) -> ExprSyntax {
        resolve(expression) { _ in }
    }

    func resolve(_ expression: ExprSyntax, check: (TypeSyntax?) throws -> Void) rethrows -> ExprSyntax {
        var value = expression
        var visited = Set<String>()
        while let key = value.as(DeclReferenceExprSyntax.self)?.baseName.text,
              visited.insert(key).inserted {
            try check(types[key])
            guard let next = locals[key] else { break }
            value = next
        }
        return value
    }
}

struct ProjectionCall {
    let name: String
    let call: FunctionCallExprSyntax
    fileprivate let scope: Scope
    let sourceVideo: ExprSyntax?

    func verify(_ relation: Relation) throws {
        guard let generic = call.calledExpression.as(GenericSpecializationExprSyntax.self),
              generic.genericArgumentClause.arguments.count == 1,
              generic.genericArgumentClause.arguments.first?.argument.trimmedDescription == "String" else {
            throw Invalid("use OntologySDK.\(name)<String>, got \(call.calledExpression.trimmedDescription)")
        }
        let args = try arguments(call, labels: ["subject", "action", "object"])
        try checkRef(args["subject"], expected: relation.subject, path: "subject")
        try checkRef(args["object"], expected: relation.object, path: "object")
        if let sourceVideo {
            try checkRef(sourceVideo, expected: relation.object, path: "player.media")
        }
        guard let action = args["action"].flatMap({ scope.resolve($0).as(FunctionCallExprSyntax.self) }) else {
            throw Bridge.Problem.unsupported("construct action \(relation.action) inline or in a local let")
        }
        try checkType(args["action"], name: term(relation.action), generic: ["String"], path: "action")
        let fields = try arguments(action, labels: relation.fields.map(\.id))
        for field in relation.fields {
            if let target = field.target { try checkRef(fields[field.id], expected: target, path: "action.\(field.id)") }
        }
    }

    private func arguments(_ call: FunctionCallExprSyntax, labels: [String]) throws -> [String: ExprSyntax] {
        var values = [String: ExprSyntax]()
        for argument in call.arguments {
            guard let label = argument.label?.text, values.updateValue(argument.expression, forKey: label) == nil else {
                throw Invalid("supply exactly one of each \(labels), got \(call.arguments.trimmedDescription)")
            }
        }
        guard values.keys.sorted() == labels.sorted() else {
            throw Invalid("expected fields \(labels), got \(values.keys.sorted())")
        }
        return values
    }

    private func term(_ id: String) -> String { String(id.dropFirst("playback:".count)) }

    private func checkRef(_ expr: ExprSyntax?, expected: String, path: String) throws {
        try checkType(expr, name: "Ref", generic: ["OntologySDK.\(term(expected))", "String"], path: path)
    }

    /// Only a base-free .init can take its type entirely from the call site.
    private func checkType(_ expr: ExprSyntax?, name: String, generic: [String], path: String) throws {
        let expected = "OntologySDK.\(name)<\(generic.joined(separator: ", "))>"
        guard let expr else { throw Invalid("supply \(path): \(expected)") }
        func verify(_ module: String?, _ type: String?, _ args: GenericArgumentClauseSyntax?, got: String) throws {
            guard module == "OntologySDK", type == name, args?.arguments.map({ $0.argument.trimmedDescription }) == generic else {
                throw Invalid("\(path) expects \(expected), got \(got)")
            }
        }
        // A contextual initializer needs a type where it is written. An
        // annotation on a later alias cannot supply context to an earlier let.
        var hasContext = true
        let value = try scope.resolve(expr) { declared in
            hasContext = declared != nil
            guard let declared else { return }
            let member = declared.as(MemberTypeSyntax.self)
            try verify(member?.baseType.as(IdentifierTypeSyntax.self)?.name.text, member?.name.text,
                       member?.genericArgumentClause, got: declared.trimmedDescription)
        }
        guard let call = value.as(FunctionCallExprSyntax.self) else {
            if hasContext, value.is(DeclReferenceExprSyntax.self) { return }
            throw Bridge.Problem.unsupported("declare \(path) as \(expected), got \(value.trimmedDescription)")
        }
        var callee = call.calledExpression
        if let member = callee.as(MemberAccessExprSyntax.self), member.declName.baseName.text == "init" {
            guard let base = member.base else {
                guard hasContext else {
                    throw Bridge.Problem.unsupported("give the local .init for \(path) an explicit \(expected) type")
                }
                return
            }
            callee = base
        } else if let ref = callee.as(DeclReferenceExprSyntax.self), ref.baseName.text.first?.isLowercase == true {
            throw Bridge.Problem.unsupported("use an explicit \(expected) at \(path), got \(callee.trimmedDescription)")
        }
        let type = callee.as(GenericSpecializationExprSyntax.self)
        let member = type?.expression.as(MemberAccessExprSyntax.self)
        try verify(member?.base?.as(DeclReferenceExprSyntax.self)?.baseName.text, member?.declName.baseName.text,
                   type?.genericArgumentClause, got: callee.trimmedDescription)
    }
}
