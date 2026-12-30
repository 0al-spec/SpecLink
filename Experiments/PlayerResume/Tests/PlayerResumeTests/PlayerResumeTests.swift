import XCTest
@testable import PlayerResume

final class PlayerResumeTests: XCTestCase {
    func testPolicy() {
        for (time, source, expected) in [(PlayerTime.unknownTime, "api", 42_000),
                                         (.known(0), "player", 0),
                                         (.known(10_000), "player", 10_000)] {
            let choice = ResumePolicy(playerTime: time, apiMS: 42_000).select()
            XCTAssertEqual(choice.source, source)
            XCTAssertEqual(choice.positionMS, expected)
        }
    }

    // Deliberately ends at the consumer's return. The separate frame observer
    // must decide whether playback actually began at the requested position.
    @MainActor
    func testDelivery() {
        let player = Player(media: "clip-a", apiMS: 42_000, enabled: true, mode: .normal)
        let receipt = player.resume(run: UUID()) { _, _, _, _ in }
        XCTAssertEqual(player.calls, 1)
        XCTAssertEqual(player.entryMS, 42_000)
        XCTAssertEqual(receipt.handoff, "linked")
        XCTAssertEqual(receipt.samples.map(\.point), ["decision", "input", "output"])
        XCTAssertEqual(receipt.samples.map(\.code), [42_000, 42_000, 1])
        XCTAssertEqual(Set(receipt.samples.map(\.operation)), [receipt.operation])
        XCTAssertEqual(Set(receipt.samples.map(\.call)).count, 1)
        XCTAssertEqual(Set(receipt.samples.map(\.event)).count, 3)
        XCTAssertEqual(receipt.samples.map(\.after), [nil] + receipt.samples.prefix(2).map(\.event))

        // A failed sink must not erase the consumer's entry or its actual rejection.
        let failed = Player(media: "clip-a", apiMS: 42_000, enabled: true, mode: .normal)
        let rejection = failed.resume(run: UUID()) { slot, _, _, _ in
            XCTAssertEqual(slot, .first)
            throw PresentationError.noDisplay
        }
        XCTAssertEqual(failed.entryMS, 42_000)
        XCTAssertEqual(failed.firstError, "noDisplay")
        XCTAssertNil(failed.laterError)
        XCTAssertEqual(rejection.handoff, "linked")
        XCTAssertEqual(rejection.samples.map(\.code), [42_000, 42_000, 0])

        #if REGRESS_START
        let delayed = Player(media: "clip-a", apiMS: 42_000, enabled: true, mode: .normal)
        var accepted: [Player.Slot] = []
        let partial = delayed.resume(run: UUID()) { slot, _, _, _ in
            if slot == .later { throw PresentationError.gpuFailure }
            accepted.append(slot)
        }
        XCTAssertEqual(accepted, [.first])
        XCTAssertNil(delayed.firstError)
        XCTAssertEqual(delayed.laterError, "gpuFailure")
        XCTAssertEqual(partial.samples.map(\.code), [42_000, 42_000, 0])
        #endif
    }
}
