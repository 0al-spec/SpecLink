import RouteExample
import SpecTesting
import Testing

@Test(.verifies(RouteSpec.firstAvailable))
func picksFirstAvailable() {
    let candidates = [
        Candidate(.hills, isPassable: false),
        Candidate(.coast, isPassable: true),
        Candidate(.hills, isPassable: true)
    ]
    #expect(selectRoute(candidates) == .coast)
}

@Test(.verifies(RouteSpec.noPath))
func returnsNoPath() {
    #expect(selectRoute([Candidate(.coast, isPassable: false)]) == nil)
    #expect(selectRoute([]) == nil)
}

private struct OnlyCoast: RoadReading {
    func isOpen(_ route: Route) -> Bool { route == .coast }
}

@Test
func directInjectionUsesTheProvidedRoads() {
    let select = RouteSelector(.init(roads: OnlyCoast()))
    #expect(select([Candidate(.hills, isPassable: true),
                    Candidate(.coast, isPassable: true)]) == .coast)
    #expect(select([Candidate(.coast, isPassable: false)]) == nil)
}

@Test
func initializerCapturesOnlyTheRequestedPort() {
    final class Services: RouteSpec.SelectionSource {
        let roads: any RoadReading = OnlyCoast()
        let extraService = "not part of the specification"
    }
    var source: Services? = Services()
    weak var lifetime = source
    let select = RouteSelector(from: source!)
    source = nil
    #expect(lifetime == nil)
    #expect(select([Candidate(.hills, isPassable: true)]) == nil)
    #expect(select([Candidate(.coast, isPassable: true)]) == .coast)
}

@Test
func selectorsHaveIndependentDependencies() async {
    let first = RouteSelector(.init(roads: RoadSnapshot(closed: [.coast])))
    let second = RouteSelector(.init(roads: RoadSnapshot(closed: [.hills])))
    let input = [Candidate(.hills, isPassable: true), Candidate(.coast, isPassable: true)]
    async let lhs = first(input)
    async let rhs = second(input)
    let pair = await (lhs, rhs)
    #expect(pair.0 == .hills)
    #expect(pair.1 == .coast)
}
