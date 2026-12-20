import SpecLink
import SpecificationCore

public enum Route: String, Sendable { case coast, hills, ridge, valley }

public struct Candidate: Sendable {
    public let route: Route
    public let isPassable: Bool

    public init(_ route: Route, isPassable: Bool) {
        self.route = route
        self.isPassable = isPassable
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

@SpecObject(RouteSpec.selection)
public struct RouteSelector: Sendable {
    public func callAsFunction(_ candidates: [Candidate]) -> Route? {
        let available = PredicateSpec<Candidate> {
            $0.isPassable && deps.roads.isOpen($0.route)
        }
        return candidates.first(where: available.isSatisfiedBy)?.route
    }
}

/// Keep the original example API when the input already encodes all road closures.
public func selectRoute(_ candidates: [Candidate]) -> Route? {
    let select = RouteSelector(.init(roads: RoadSnapshot(closed: [])))
    return select(candidates)
}
