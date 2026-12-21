import ParcelKit
import SpecTesting
import Testing

// This obligation checks the visible label only. The second call also passes.
@Test(.verifies(DispatchSpec.priorityMark))
func printsExpress() {
    #expect(label(priority: true, substitute: false) == .express)
    #expect(label(priority: true, substitute: true) == .express)
}

@Test
func standardOrder() {
    #expect(label(priority: false, substitute: false) == .standard)
}
