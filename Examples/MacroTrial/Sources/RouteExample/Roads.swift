import Foundation

// Check the compiled paths of both the shared Route code and its caller.
package func builtForCurrentTrial(_ caller: String) -> Bool {
    let client = ProcessInfo.processInfo.environment["SPECLINK_M1_CLIENT"] ?? FileManager.default.currentDirectoryPath
    let root = URL(fileURLWithPath: client).resolvingSymlinksInPath().pathComponents
    return [#filePath, caller].allSatisfy {
        // Each fixture source lives at Sources/<target>/<file> or Tests/<target>/<file>.
        URL(fileURLWithPath: $0).resolvingSymlinksInPath().pathComponents.dropLast(3).elementsEqual(root)
    }
}

public enum Route: String, Sendable { case hills, coast, valley }

public enum RouteChoice: Equatable, Sendable {
    case selected(Route)
    case noPath

    public var label: String {
        switch self {
        case .selected(let route): route.rawValue
        case .noPath: "noPath"
        }
    }
}

public protocol RoadReading: Sendable {
    func isOpen(_ route: Route) -> Bool
}

public struct RoadSnapshot: RoadReading {
    private let closed: Set<Route>
    public init(closed: Set<Route>) { self.closed = closed }
    public func isOpen(_ route: Route) -> Bool { !closed.contains(route) }
}
