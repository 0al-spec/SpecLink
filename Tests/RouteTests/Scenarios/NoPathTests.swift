import RouteExample
import SpecTesting
import Testing

// A nested SwiftPM source exercises complete indexing in the filtered run.
@Test(.verifies(RouteSpec.noPath))
func returnsNoPath() {
    #expect(selectRoute([Candidate(.coast, isPassable: false)]) == nil)
    #expect(selectRoute([]) == nil)
}
