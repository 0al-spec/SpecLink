/// Small keys are only meaningful with their exact build catalog.
public struct SpecSite: Hashable, Sendable {
    public let code: UInt32
    public let catalogDigest: String
    public init(code: UInt32, catalogDigest: String) {
        self.code = code
        self.catalogDigest = catalogDigest
    }
}

public struct TestObligation: Hashable, Sendable {
    public let code: UInt32
    public let catalogDigest: String
    public init(code: UInt32, catalogDigest: String) {
        self.code = code
        self.catalogDigest = catalogDigest
    }
}

/// Static mapping only. Suitable when a different macro already owns the body.
@attached(peer)
public macro Implements(_ site: SpecSite) =
    #externalMacro(module: "SpecLinkMacros", type: "ImplementsMacro")

/// Declare the consumer's projection. The compiler checks the role stage and key path.
/// For a local binding owner, spec-index checks the pinned role, declaration and member.
@attached(peer)
public macro Consumes<Input, Value>(_ role: SpecRole<DecisionPoint.Argument>, input: KeyPath<Input, Value>) =
    #externalMacro(module: "SpecLinkMacros", type: "RoleMacro")

/// Declare the output function. The index checks its Swift anchor against the local catalog.
/// Both role markers leave the function body and recording policy to the existing flow.
@attached(peer)
public macro Produces(_ role: SpecRole<DecisionPoint.Result>) =
    #externalMacro(module: "SpecLinkMacros", type: "RoleMacro")

/// Record entry. A contract supplied by SpecObject checks the request and returned choice.
@attached(body)
public macro SpecScope(_ site: SpecSite, contract: Any.Type = Never.self) =
    #externalMacro(module: "SpecLinkMacros", type: "ScopeMacro")

/// Physical Swift declaration coordinates supplied by the body macro. The host
/// normalizes the path against its repository before joining the observation.
public struct ProbeSource: Codable, Hashable, Sendable {
    public let path, symbol: String
    public let line, column: Int

    public init(path: String, symbol: String, line: Int, column: Int) {
        self.path = path
        self.symbol = symbol
        self.line = line
        self.column = column
    }
}

/// This is a local observation. No domain arguments, result values or free text.
public struct ProbeHit: Equatable, Sendable {
    public let operation: UInt64
    public let site: SpecSite
    public let source: ProbeSource?
}

public protocol ProbeSink: Sendable {
    /// Implementations must not throw, perform I/O, or wait for a network request.
    /// A full queue may drop the observation. Count drops in the sink.
    func offer(_ hit: ProbeHit)
}

public enum SpecRuntime {
    private struct Context: Sendable {
        let id: UInt64
        let sink: any ProbeSink
    }

    @TaskLocal private static var active: Context?

    /// Typically called by an adapter at a request, command or UI event boundary.
    public static func withOperation<R>(
        _ id: UInt64, sink: any ProbeSink, perform body: () throws -> R
    ) rethrows -> R {
        try $active.withValue(Context(id: id, sink: sink), operation: body)
    }

    public nonisolated(nonsending) static func withOperation<R>(
        _ id: UInt64, sink: any ProbeSink,
        perform body: nonisolated(nonsending) () async throws -> R
    ) async rethrows -> R {
        try await $active.withValue(Context(id: id, sink: sink), operation: body)
    }

    /// Entry point for code emitted by the macro.
    public static func enter(_ site: SpecSite, source: ProbeSource? = nil) {
        guard let context = active else { return }
        context.sink.offer(ProbeHit(operation: context.id, site: site, source: source))
    }
}

/// Project the site's dependencies. Opt into a synchronous checked Result with `contract: Rules.self`.
@attached(member, names: named(Dependencies), named(deps), named(init))
@attached(memberAttribute)
public macro SpecObject(_ site: SpecSite, contract: Any.Type = Never.self) =
    #externalMacro(module: "SpecLinkMacros", type: "ObjectMacro")
