import SpecLink

@Implements(RouteSpec.selection)
public func selectRoute(_ candidates: [Route], roads: any RoadReading) -> RouteChoice {
    guard let route = candidates.filter(roads.isOpen).first else { return .noPath }
    return .selected(route)
}
