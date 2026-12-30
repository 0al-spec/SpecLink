import Admission
import Testing

@MainActor
struct PlayerResumeTests {
    @Test("Decision, argument and reply agree even when the first frame is wrong")
    func firstFrame() throws {
        let player = Player(apiMS: 42_000, mode: .regression)
        let report = try player.resume()

        #expect(report.criterion == "player.resume.preserves-position")
        #expect(report.decision == .at(42_000))
        #expect(report.input == .at(42_000))
        #expect(report.receipt == .sent(true))
        #expect(report.first == .observed(media: "clip-a", positionMS: 0))
        #expect(report.last == .observed(media: "clip-a", positionMS: 42_000))
        #expect(report.verdict == .violated(.position))
    }

    @Test("The right time in the wrong video violates the criterion")
    func wrongVideo() throws {
        let report = try Player(apiMS: 42_000, mode: .wrongVideo).resume()

        #expect(report.input == .at(42_000))
        #expect(report.first == .observed(media: "clip-b", positionMS: 42_000))
        #expect(report.verdict == .violated(.media))
    }

    @Test("The player restores 42 s even though play receives zero", arguments: [42_000, 17_000])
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

    @Test("A known position for this video in this session wins", arguments: [0, 10_000])
    func currentPosition(_ ms: Int) throws {
        let player = Player(apiMS: 42_000, history: .current(media: "clip-a", positionMS: ms))
        let report = try player.resume()

        #expect(report.expectedSource == .player)
        #expect(report.expectedMS == ms)
        #expect(report.first == .observed(media: "clip-a", positionMS: ms))
        #expect(report.verdict == .met)
    }

    @Test("Only eligible history overrides the API", arguments: [
        PlaybackHistory.unknown,
        .previousSession(media: "clip-a", positionMS: 10_000),
        .current(media: "clip-b", positionMS: 10_000)
    ])
    func savedPosition(_ history: PlaybackHistory) throws {
        let report = try Player(apiMS: 42_000, history: history).resume()

        #expect(report.expectedSource == .api)
        #expect(report.expectedMS == 42_000)
        #expect(report.first == .observed(media: "clip-a", positionMS: 42_000))
        #expect(report.verdict == .met)
    }

    @Test("Both half-second limits are inclusive", arguments: [
        (PlaybackMode.minusBeyond, 41_499), (.minusBoundary, 41_500),
        (.boundary, 42_500), (.beyond, 42_501)
    ])
    func tolerance(_ mode: PlaybackMode, _ firstMS: Int) throws {
        let report = try Player(apiMS: 42_000, mode: mode).resume()

        #expect(report.first == .observed(media: "clip-a", positionMS: firstMS))
        #expect(report.verdict == ((41_500...42_500).contains(firstMS) ? .met : .violated(.position)))
    }

    @Test("A later matching frame cannot replace the missing first frame")
    func missingFirst() throws {
        let report = try Player(apiMS: 42_000, mode: .missing).resume()

        #expect(report.receipt == .sent(true))
        #expect(report.first == .unobserved)
        #expect(report.last == .observed(media: "clip-a", positionMS: 42_000))
        #expect(report.verdict == .unknown)
    }

    @Test("Confirmed disablement sends no play command")
    func disabled() throws {
        let report = try Player(apiMS: 42_000, mode: .disabled).resume()

        #expect(report.commands == 0)
        #expect(report.receipt == .notSent)
        #expect(report.readings.isEmpty)
        #expect(report.verdict == .unavailable)
    }
}
