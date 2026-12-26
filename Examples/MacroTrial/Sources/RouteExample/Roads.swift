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
