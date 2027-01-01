import LaneKit
import SpecTesting
import Testing

private struct Reader: PassReading {
    func isValid(_ pass: Int) -> Bool { pass == 7 }
}

@Test(.verifies(LaneSpec.scenarios.validPass))
func validPassChoosesPriority() throws {
    let links = Test.current?.traits.compactMap { ($0 as? VerifiesScenario)?.scenario }
    let scenario = try #require(links?.first)
    #expect(links == [LaneSpec.scenarios.validPass])
    #expect(scenario.id == "LANE-CHOOSE-0001-PRIORITY")
    #expect(scenario.nodeID == "LANE-SPEC-0001")
    #expect(scenario.key == "LaneSpec.scenarios.validPass")
    #expect(scenario.steps.last == "Then show the priority queue")
    #expect(scenario.criterion == "queue-choice")
    #expect(scenario.binding == "lane-binding")
    #expect(scenario.acceptance == "/acceptance/0")
    #expect(scenario.site == "LaneSpec.choose")
    #expect(scenario.element == "choose")

    let choose = ChooseLane(.init(pass: Reader()))
    #expect(showLane(bindLane(choose(7))) == "priority")
}

@Test(.verifies(LaneSpec.scenarios.invalidPass))
func invalidPassChoosesStandard() {
    let choose = ChooseLane(.init(pass: Reader()))
    #expect(showLane(bindLane(choose(8))) == "standard")
}
