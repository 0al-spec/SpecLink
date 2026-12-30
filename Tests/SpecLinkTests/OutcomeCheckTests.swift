import SpecLink
import Testing

private typealias Reading = EffectObservation<Int, Int>
private enum Failure: Equatable { case tooLow, tooHigh }

@Test
private func outcomeEqualityKeepsTheObservedValue() throws {
    enum Latch { case open, locked }
    let expected = OutcomeCheck(scope: 1, target: Latch.open)
    #expect(try expected.check([.init(scope: 1, slot: .first, value: .open)]) == .met)
    #expect(try expected.check([.init(scope: 1, slot: .first, value: .locked)]) == .violated(.locked))
}

@Test
private func outcomeUsesOnlyTheFirstEffect() throws {
    var comparisons = 0
    let check = OutcomeCheck<Int, Int, Int, Failure>(scope: 10, target: 7) { expected, seen in
        comparisons += 1
        if seen < expected { return .violated(.tooLow) }
        if seen > expected { return .violated(.tooHigh) }
        return .met
    }
    let late = Reading(scope: 10, slot: .later, value: 7)
    #expect(try check.check([]) == .unknown)
    #expect(try check.check([late, late]) == .unknown)
    #expect(try check.check([], availability: .disabled) == .unavailable)
    #expect(comparisons == 0)

    let low = Reading(scope: 10, slot: .first, value: 6)
    let high = Reading(scope: 10, slot: .first, value: 8)
    #expect(try check.check([low, late]) == .violated(.tooLow))
    #expect(try check.check([high, late]) == .violated(.tooHigh))
    let exact = Reading(scope: 10, slot: .first, value: 7)
    #expect(try check.check([exact, .init(scope: 10, slot: .later, value: 0)]) == .met)
    #expect(comparisons == 3)
}

@Test
private func outcomeValidatesTheWholeJournalBeforeRunningTheRule() {
    let check = OutcomeCheck<Int, Int, Int, Failure>(scope: 10, target: 7) { _, _ in
        Issue.record("The rule ran on inconsistent evidence")
        return .met
    }
    let first = Reading(scope: 10, slot: .first, value: 7)
    let later = Reading(scope: 10, slot: .later, value: 7)
    let foreign = Reading(scope: 11, slot: .later, value: 7)
    #expect(throws: OutcomeError.scopeMismatch) { try check.check([first, later, foreign]) }
    #expect(throws: OutcomeError.scopeMismatch) { try check.check([foreign]) }
    #expect(throws: OutcomeError.duplicateFirst) { try check.check([first, later, first]) }
    #expect(throws: OutcomeError.firstAfterLater) { try check.check([later, first]) }
    for row in [first, later] {
        #expect(throws: OutcomeError.disabledWithObservations) {
            try check.check([row], availability: .disabled)
        }
    }
}
