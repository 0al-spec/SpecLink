import LaneKit
import SpecTesting
import Testing

private struct Passes: PassReading {
    func isValid(_ pass: Int) -> Bool { pass == 7 }
}

@Test(.verifies(LaneSpec.validPass))
func directsValidPass() {
    let choose = ChooseLane(.init(pass: Passes()))
    #expect(showLane(bindLane(choose(7))) == "priority")
}

@Test
func anotherTest() {
    #expect(showLane("standard") == "standard")
}
