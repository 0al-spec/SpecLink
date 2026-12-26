import SpecLink

@SpecObject(RouteSpec.selection)
public struct RouteSelector: Sendable {
    public func callAsFunction(_ candidates: [Route]) -> RouteChoice {
        guard let route = candidates.filter(deps.roads.isOpen).first else { return .noPath }
        return .selected(route)
    }
}

public func selectRoute(_ candidates: [Route], roads: any RoadReading) -> RouteChoice {
    RouteSelector(.init(roads: roads))(candidates)
}
