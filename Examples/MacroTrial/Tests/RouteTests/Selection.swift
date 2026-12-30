import RouteExample
import SpecTesting
import Testing

@Test(.verifies(RouteSpec.firstAvailable))
func picksFirstAvailable() {
    #expect(builtForCurrentTrial(#filePath))
    let roads = RoadSnapshot(closed: [.hills])
    #expect(selectRoute([.hills, .coast, .valley], roads: roads) == .selected(.coast))
}

@Test
func closedRoad() {
    #expect(builtForCurrentTrial(#filePath))
    #expect(!RoadSnapshot(closed: [.hills]).isOpen(.hills))
}
