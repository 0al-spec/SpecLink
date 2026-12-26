import RouteContracts
import SpecTesting
import Testing

private let coast = RouteCandidate(.coast, isPassable: true)
private let valley = RouteCandidate(.valley, isPassable: true)
private let hills = RouteCandidate(.hills, isPassable: false)

@Test(.verifies(RouteSpec.preservesOrder))
func selectionFollowsRequestOrderAndPreservesRepeatedCandidates() {
    let roads = RoadSnapshot([.coast: .open, .hills: .open, .valley: .open])
    let select = CheckedRouteSelector(.init(roads: roads))
    #expect(select(RouteRequest([hills, coast, valley])) == .success(.selected(.coast)))
    #expect(select(RouteRequest([hills, valley, coast])) == .success(.selected(.valley)))
    let laterHills = RouteCandidate(.hills, isPassable: true)
    #expect(select(RouteRequest([hills, laterHills, coast])) == .success(.selected(.hills)))
    #expect(select(RouteRequest([hills, coast, laterHills])) == .success(.selected(.coast)))
}

@Test(.verifies(RouteSpec.noPath))
func completeRequestWithoutAnEligibleCandidateReturnsNoPath() {
    let roads = RoadSnapshot([.coast: .closed, .hills: .open, .valley: .closed])
    let select = CheckedRouteSelector(.init(roads: roads))
    let openHills = RouteCandidate(.hills, isPassable: true)
    #expect(select(RouteRequest([coast, openHills])) == .success(.selected(.hills)))
    #expect(select(RouteRequest([hills, coast])) == .success(.noPath))
    #expect(select(RouteRequest([coast, valley])) == .success(.noPath))
    #expect(select(RouteRequest([])) == .success(.noPath))
}

@Test(.verifies(RouteSpec.skipsBody))
func unknownRoadAfterAnOpenCandidateRecordsEntryAndSkipsBody() {
    let witness = Witness([.coast: .open])
    let select = AlwaysCoast(.init(roads: witness))
    let result = witness.invoke(expectingCalls: 0) { select(RouteRequest([coast, hills])) }
    #expect(result == .failure(.preconditionFailed(.knownRoads)))
}

@Test(.verifies(RouteSpec.rejectsUnknown))
func unknownRoadAlsoRejectsAnImpassableCandidate() {
    let roads = RoadSnapshot([.coast: .open, .hills: .unknown])
    let select = CheckedRouteSelector(.init(roads: roads))
    #expect(select(RouteRequest([coast, hills])) == .failure(.preconditionFailed(.knownRoads)))
}

@Test(.verifies(RouteSpec.frozenSnapshot))
func liveClosureAfterCaptureDoesNotInvalidateTheOriginalChoice() {
    let roads: [Route: RoadState] = [.coast: .open, .valley: .open]
    let request = RouteRequest([coast, valley])
    let live = Witness(roads)
    let checked = CheckedRouteSelector(.init(roads: live))
    let choice = live.invoke { checked(request) }
    #expect(choice == .success(.selected(.coast)))

    let witness = Witness(roads)
    let select = AlwaysCoast(.init(roads: witness))
    let result = witness.invoke(expectingCalls: 1) { select(request) }
    #expect(result == .success(.selected(.coast)))
}

@Test(.verifies(RouteSpec.rejectsIneligible))
func postconditionWithholdsClosedAndImpassableChoices() {
    func check(_ road: RoadState, _ candidates: [RouteCandidate]) {
        let witness = Witness([.coast: road, .valley: .open])
        let select = AlwaysCoast(.init(roads: witness))
        let result = witness.invoke(expectingCalls: 1) { select(RouteRequest(candidates)) }
        #expect(result == .failure(.postconditionFailed(.firstAvailable)))
    }
    check(.closed, [coast, valley])
    check(.open, [RouteCandidate(.coast, isPassable: false), valley])
}

@Test(.verifies(RouteSpec.rejectsWrongChoice))
func postconditionWithholdsLaterChoiceAndFalseAbsenceForTheSameRequest() {
    let roads: [Route: RoadState] = [.coast: .open, .valley: .open]
    let request = RouteRequest([coast, valley])
    let later = Witness(roads)
    let selectValley = AlwaysValley(.init(roads: later))
    let choice = later.invoke(expectingCalls: 1) { selectValley(request) }
    #expect(choice == .failure(.postconditionFailed(.firstAvailable)))

    let absent = Witness(roads)
    let selectNothing = AlwaysNoPath(.init(roads: absent))
    let noPath = absent.invoke(expectingCalls: 1) { selectNothing(request) }
    #expect(noPath == .failure(.postconditionFailed(.firstAvailable)))
}
