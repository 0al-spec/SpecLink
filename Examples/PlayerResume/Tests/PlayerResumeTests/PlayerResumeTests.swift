import Admission
import Testing

// Each trait links a local model check to a scenario. These calls neither
// deploy builds nor observe an app session, a display or the release channel.
@MainActor
struct PlayerResumeTests {
    @Test("The generated keys follow the twelve scenarios in the canonical node")
    func scenarioKeys() {
        let suffixes = [
            "unknown", "known", "scope", "boundary", "regression", "recovery",
            "off", "foreign", "loss", "inventory", "rollback", "replay"
        ]
        let expected = suffixes.map { "ResumePosition.scenarios.\($0)" }
        #expect(ResumePosition.scenarios.all.map(\.key) == expected)
    }

    @Test(.verifies(ResumePosition.scenarios.regression))
    func firstFrame() throws {
        let attached = Test.current?.traits.compactMap { ($0 as? VerifiesScenario)?.scenario }
        let scenario = try #require(attached?.first)
        #expect(attached == [ResumePosition.scenarios.regression])
        #expect(scenario.id == "SPECLINK-RESUME-0052-REGRESSION")
        #expect(scenario.key == "ResumePosition.scenarios.regression")
        #expect(scenario.nodeID == "SPECLINK-SPEC-0052")
        #expect(scenario.nodeID != scenario.id)
        #expect(scenario.acceptance == "/acceptance/1")
        #expect(scenario.criterionPointer == "/acceptance/0")
        #expect(scenario.criterion == "player.resume.preserves-position")
        #expect(scenario.acceptance != scenario.criterionPointer)
        #expect(scenario.cases == ["reference", "regression", "wrong-video"])

        let reference = try Player(apiMS: 42_000).resume()
        let player = Player(apiMS: 42_000, mode: .regression)
        let report = try player.resume()

        #expect(scenario.criteria == [scenario.criterion])
        for attempt in [reference, report] {
            #expect(attempt.criterion == scenario.criterion)
            #expect(attempt.digest == scenario.passportDigest)
            #expect(attempt.expectedMS == 42_000)
            #expect(attempt.decision == .at(42_000))
            #expect(attempt.input == .at(42_000))
            #expect(attempt.receipt == .sent(true))
        }
        #expect(reference.attempt != report.attempt)
        #expect(reference.first == .observed(media: "clip-a", positionMS: 42_000))
        #expect(reference.verdict == .met)
        #expect(report.first == .observed(media: "clip-a", positionMS: 0))
        #expect(report.last == reference.first)
        #expect(report.verdict == .violated(.position))
    }

    @Test("The right time in the wrong video violates the criterion", .verifies(ResumePosition.scenarios.regression))
    func wrongVideo() throws {
        let report = try Player(apiMS: 42_000, mode: .wrongVideo).resume()

        #expect(report.input == .at(42_000))
        #expect(report.first == .observed(media: "clip-b", positionMS: 42_000))
        #expect(report.verdict == .violated(.media))
    }

    @Test("The player restores 42 s even though play receives zero",
          .verifies(ResumePosition.scenarios.recovery), arguments: [42_000, 17_000])
    func recovery(_ apiMS: Int) throws {
        let history = PlaybackHistory.current(media: "clip-a", positionMS: 42_000)
        let player = Player(apiMS: apiMS, history: history, mode: .recover)
        let report = try player.resume()

        #expect(report.expectedMS == 42_000)
        #expect(report.decision == .at(42_000))
        #expect(report.input == .at(0))
        #expect(report.transfer == .changed)
        #expect(report.receipt == .sent(true))
        #expect(report.first == .observed(media: "clip-a", positionMS: 42_000))
        #expect(report.verdict == .met)
    }

    @Test("A known position for this video in this session wins",
          .verifies(ResumePosition.scenarios.known), arguments: [0, 10_000])
    func currentPosition(_ ms: Int) throws {
        let player = Player(apiMS: 42_000, history: .current(media: "clip-a", positionMS: ms))
        let report = try player.resume()

        #expect(report.expectedSource == .player)
        #expect(report.expectedMS == ms)
        #expect(report.first == .observed(media: "clip-a", positionMS: ms))
        #expect(report.verdict == .met)
    }

    @Test("A stale API decision misses the known ten-second position", .verifies(ResumePosition.scenarios.known))
    func wrongSource() throws {
        let history = PlaybackHistory.current(media: "clip-a", positionMS: 10_000)
        let report = try Player(apiMS: 42_000, history: history, mode: .ignoreSession).resume()

        #expect(report.expectedMS == 10_000)
        #expect(report.first == .observed(media: "clip-a", positionMS: 42_000))
        #expect(report.verdict == .violated(.position))
    }

    @Test("Unknown time selects the API and leaves nothing to restore",
          .verifies(ResumePosition.scenarios.unknown))
    func unknownTime() throws {
        let normal = try Player(apiMS: 42_000, history: .unknown).resume()
        let cold = try Player(apiMS: 42_000, history: .unknown, mode: .recover).resume()

        #expect(normal.expectedSource == .api)
        #expect(normal.first == .observed(media: "clip-a", positionMS: 42_000))
        #expect(normal.verdict == .met)
        #expect(cold.expectedMS == 42_000)
        #expect(cold.input == .at(0))
        #expect(cold.first == .observed(media: "clip-a", positionMS: 0))
        #expect(cold.verdict == .violated(.position))
    }

    @Test("Only eligible history overrides the API", .verifies(ResumePosition.scenarios.scope), arguments: [
        PlaybackHistory.previousSession(media: "clip-a", positionMS: 10_000),
        .current(media: "clip-b", positionMS: 10_000)
    ])
    func savedPosition(_ history: PlaybackHistory) throws {
        let report = try Player(apiMS: 42_000, history: history).resume()

        #expect(report.expectedSource == .api)
        #expect(report.expectedMS == 42_000)
        #expect(report.first == .observed(media: "clip-a", positionMS: 42_000))
        #expect(report.verdict == .met)
    }

    // Synthetic millisecond offsets exercise the comparator, including ±501 ms.
    @Test("Both half-second limits are inclusive", .verifies(ResumePosition.scenarios.boundary), arguments: [
        (PlaybackMode.minusBeyond, 41_499), (.minusBoundary, 41_500),
        (.boundary, 42_500), (.beyond, 42_501)
    ])
    func tolerance(_ mode: PlaybackMode, _ firstMS: Int) throws {
        let report = try Player(apiMS: 42_000, mode: mode).resume()

        #expect(report.first == .observed(media: "clip-a", positionMS: firstMS))
        #expect(report.verdict == ((41_500...42_500).contains(firstMS) ? .met : .violated(.position)))
    }

    @Test("A later matching frame cannot replace the missing first frame", .verifies(ResumePosition.scenarios.loss))
    func missingFirst() throws {
        let report = try Player(apiMS: 42_000, mode: .missing).resume()

        #expect(report.input == .at(42_000))
        #expect(report.receipt == .sent(true))
        #expect(report.first == .unobserved)
        #expect(report.last == .observed(media: "clip-a", positionMS: 42_000))
        #expect(report.verdict == .unknown)
    }

    @Test("Confirmed disablement sends no play command", .verifies(ResumePosition.scenarios.off))
    func disabled() throws {
        let report = try Player(apiMS: 42_000, mode: .disabled).resume()

        #expect(report.commands == 0)
        #expect(report.receipt == .notSent)
        #expect(report.readings.isEmpty)
        #expect(report.verdict == .unavailable)
    }
}
