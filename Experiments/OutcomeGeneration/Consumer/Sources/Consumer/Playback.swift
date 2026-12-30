import Admission

extension Consumer {
    static func playback() throws {
        let current = PlaybackHistory.current(media: "clip-a", positionMS: 10_000)
        let player = Player(apiMS: 42_000, history: current)
        let report = try player.resume()
        let again = try player.resume()
        var attempts = [report, again]
        for reading in attempts {
            precondition(reading.expectedMS == 10_000 && reading.expectedSource == .player)
            precondition(reading.decision == .at(10_000) && reading.input == .at(10_000))
            precondition(reading.first == .observed(media: "clip-a", positionMS: 10_000) && reading.verdict == .met)
        }

        let zero = try Player(apiMS: 42_000, history: .current(media: "clip-a", positionMS: 0)).resume()
        precondition(zero.expectedMS == 0 && zero.expectedSource == .player && zero.input == .at(0))
        precondition(zero.first == .observed(media: "clip-a", positionMS: 0) && zero.verdict == .met)
        attempts.append(zero)

        let histories: [PlaybackHistory] = [
            .unknown, .current(media: "clip-b", positionMS: 10_000), .previousSession(media: "clip-a", positionMS: 10_000)
        ]
        let saved = PlaybackReadingState.observed(media: "clip-a", positionMS: 42_000)
        for history in histories {
            let api = try Player(apiMS: 42_000, history: history).resume()
            precondition(api.expectedSource == .api && api.expectedMS == 42_000 && api.input == .at(42_000))
            precondition(api.first == saved && api.verdict == .met)
            attempts.append(api)
        }
        for (mode, offset) in [(PlaybackMode.boundary, 500), (.beyond, 501), (.minusBoundary, -500), (.minusBeyond, -501)] {
            let limit = try Player(apiMS: 42_000, mode: mode).resume()
            precondition(limit.first == .observed(media: "clip-a", positionMS: 42_000 + offset))
            precondition(limit.verdict == (abs(offset) <= 500 ? .met : .violated(.position)))
            attempts.append(limit)
        }

        let regression = try Player(apiMS: 42_000, mode: .regression).resume()
        precondition(regression.input == .at(42_000) && regression.receipt == .sent(true))
        precondition(regression.first == .observed(media: "clip-a", positionMS: 0) && regression.last == saved)
        precondition(regression.verdict == .violated(.position) && regression.transfer == .aligned)

        let restored = try Player(apiMS: 17_000, history: .current(media: "clip-a", positionMS: 42_000),
                                  mode: .recover).resume()
        precondition(restored.expectedMS == 42_000 && restored.expectedSource == .player)
        precondition(restored.decision == .at(42_000) && restored.input == .at(0) && restored.transfer == .changed)
        precondition(restored.receipt == .sent(true) && restored.first == saved && restored.verdict == .met)

        let wrong = try Player(apiMS: 42_000, mode: .wrongVideo).resume()
        precondition(wrong.first == .observed(media: "clip-b", positionMS: 42_000) && wrong.verdict == .violated(.media))
        let reply = try Player(apiMS: 42_000, mode: .falseReply).resume()
        precondition(reply.receipt == .sent(false) && reply.first == saved && reply.verdict == .met)
        let lost = try Player(apiMS: 42_000, mode: .missing).resume()
        precondition(lost.receipt == .sent(true) && lost.first == .unobserved && lost.last == saved)
        precondition(lost.verdict == .unknown && lost.readings.map(\.slot) == [.later])

        let off = try Player(apiMS: 42_000, mode: .disabled).resume()
        precondition(off.source == .disabled && off.input == .notSent && off.decision == .notSent)
        precondition(off.receipt == .notSent && off.transfer == .notSent && off.verdict == .unavailable)
        precondition(off.first == .unobserved && off.readings.isEmpty)

        attempts += [regression, restored, wrong, reply, lost, off]
        precondition(attempts.count == 16 && Set(attempts.map(\.entryOperation)).count == attempts.count)
        precondition(Set(attempts.flatMap { [$0.attempt, $0.operation, $0.session] }).count == attempts.count * 3)
        for result in attempts {
            precondition(result.entries == 1 && result.commands == (result.attempt == off.attempt ? 0 : 1))
            precondition(result.readings.allSatisfy { $0.scope == result.attempt })
            precondition(result.criterion == report.criterion && result.digest == report.digest)
        }
        let invalid: [(PlaybackMode, PlaybackError)] = [
            (.foreignFirst, .scopeMismatch), (.foreignLater, .scopeMismatch),
            (.duplicateFirst, .duplicateFirst), (.reversed, .firstAfterLater),
            (.disabledWithReading, .disabledWithObservations)
        ]
        for (mode, expected) in invalid {
            do {
                _ = try Player(apiMS: 42_000, mode: mode).resume()
                preconditionFailure("Invalid sequence produced a playback report")
            } catch let error as PlaybackError {
                precondition(error == expected)
            }
        }
        print(report.criterion, report.digest)
        print("RESUME REPEAT SOURCE ZERO LIMIT REGRESSION TRANSFER MEDIA REPLY LOSS OFF INVALID")
    }
}
