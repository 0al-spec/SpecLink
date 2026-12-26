import SpecLink
import SpecificationCore

public enum Route: Sendable { case hills, coast, valley, ridge }
public enum RoadState: Sendable { case open, closed, unknown }

public struct RouteCandidate: Sendable {
    public let route: Route
    public let isPassable: Bool

    public init(_ route: Route, isPassable: Bool) {
        self.route = route
        self.isPassable = isPassable
    }
}

public struct RouteRequest: Sendable {
    public let candidates: [RouteCandidate]
    public init(_ candidates: [RouteCandidate]) { self.candidates = candidates }
}

public protocol RoadReading: Sendable {
    var snapshot: RoadSnapshot { get }
}

public struct RoadSnapshot: RoadReading {
    private let states: [Route: RoadState]
    public init(_ states: [Route: RoadState]) { self.states = states }
    public var snapshot: RoadSnapshot { self }
    public func state(_ route: Route) -> RoadState { states[route, default: .unknown] }
}

public enum RouteChoice: Equatable, Sendable {
    case selected(Route)
    case noPath
}

public enum RouteRule: Sendable { case knownRoads, firstAvailable }

public enum RouteViolation: Error, Equatable {
    case preconditionFailed(RouteRule)
    case postconditionFailed(RouteRule)
}

/// The two checks and the implementation share one immutable road snapshot per call.
public struct RouteRules: Sendable {
    public let roads: RoadSnapshot

    public init(_ dependencies: RouteSpec.SelectionDependencies) {
        roads = dependencies.roads.snapshot
    }

    public var requires: PredicateSpec<RouteRequest> {
        PredicateSpec { request in
            request.candidates.allSatisfy { roads.state($0.route) != .unknown }
        }
    }

    public var ensures: PredicateSpec<(RouteRequest, RouteChoice)> {
        PredicateSpec { request, choice in
            let first = request.candidates.first { $0.isPassable && roads.state($0.route) == .open }
            return choice == (first.map { .selected($0.route) } ?? .noPath)
        }
    }

    public var preconditionFailure: RouteViolation { .preconditionFailed(.knownRoads) }
    public var postconditionFailure: RouteViolation { .postconditionFailed(.firstAvailable) }
}

@SpecObject(RouteSpec.selection, contract: RouteRules.self)
public struct CheckedRouteSelector: Sendable {
    public func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        for candidate in request.candidates where candidate.isPassable {
            if deps.roads.state(candidate.route) == .open { return .selected(candidate.route) }
        }
        return .noPath
    }
}
