import Admission

@main
@MainActor
enum Consumer {
    static func main() throws {
        let request = TicketRequest(presentedAt: 99)
        let report = try Admit(request)
        precondition(report.verdict == .met && report.receipt == .sent(true))
        precondition(report.first == .observed(.open) && report.decision == .admit && report.input == .admit)
        precondition(report.transfer == .aligned)

        var all = [report] + (try repeatedJam(request, normal: report))
        for time in [100, 101] {
            let denied = try Admit(TicketRequest(presentedAt: time))
            all.append(denied)
            precondition(denied.decision == .deny && denied.input == .deny && denied.transfer == .aligned)
            precondition(denied.first == .observed(.closed) && denied.verdict == .met && denied.receipt == .sent(true))
        }
        let again = try Admit(request)
        precondition(again.verdict == .met && again.first == report.first && again.receipt == report.receipt)

        let expired = TicketRequest(presentedAt: 101)
        let relocked = try AdmitAction(.relock)(expired)
        precondition(relocked.decision == .deny && relocked.input == .deny)
        precondition(relocked.receipt == .sent(true) && relocked.transfer == .aligned)
        precondition(relocked.first == .observed(.open) && relocked.last == .observed(.closed))
        precondition(relocked.verdict == .violated(.openedAfterExpiry))

        let early = try AdmitAction(.earlyExpiry)(request)
        precondition(early.decision == .deny && early.input == .deny && early.transfer == .aligned)
        precondition(early.receipt == .sent(true) && early.first == .observed(.closed) && early.verdict == .violated(.blocked))

        let lost = try AdmitAction(.missingFirst)(request)
        precondition(lost.receipt == .sent(true) && lost.first == .unobserved && lost.last == .observed(.open))
        precondition(lost.readings.count == 1 && lost.readings[0].slot == .later && lost.verdict == .unknown)

        let off = try AdmitAction(.off)(request)
        precondition(off.receipt == .notSent)
        precondition(off.decision == .none && off.input == .none && off.transfer == .notSent)
        precondition(off.readings.isEmpty && off.first == .unobserved && off.last == .unobserved && off.verdict == .unavailable)

        let changed = try AdmitAction(.changedInput)(TicketRequest(presentedAt: 100))
        precondition(changed.decision == .deny && changed.input == .admit && changed.transfer == .changed)
        precondition(changed.first == .observed(.closed) && changed.verdict == .met && changed.receipt == .sent(true))

        let rejected = try AdmitAction(.falseReply)(request)
        precondition(rejected.receipt == .sent(false) && rejected.verdict == .met)
        precondition(rejected.transfer == .aligned && rejected.first == report.first)
        precondition(rejected.decision == report.decision && rejected.input == report.input)

        all += [again, relocked, early, lost, off, changed, rejected]
        precondition(all.count == 12)
        precondition(Set(all.map(\.operation)).count == all.count)
        precondition(Set(all.map(\.scope)).count == all.count)
        for attempt in all {
            let disabled = attempt.operation == off.operation
            precondition(attempt.criterion == report.criterion && attempt.digest == report.digest)
            precondition(attempt.entries == 1 && attempt.commands == (disabled ? 0 : 1))
            precondition(!attempt.scope.isEmpty && attempt.readings.isEmpty == disabled)
            precondition(attempt.readings.allSatisfy { $0.scope == attempt.scope })
        }
        try checkInvalid(request)
        print(report.criterion, report.digest)
        print("CALL REPEAT PROVIDER JAM RELOCK EARLY LOSS OFF INVALID TRANSFER REPLY")
        try playback()
    }

    static func repeatedJam(_ request: TicketRequest, normal: AdmitReport) throws -> [AdmitReport] {
        let Admit = AdmitAction(.jam)
        let first = try Admit(request)
        let second = try Admit(request)
        for report in [first, second] {
            precondition(report.decision == normal.decision && report.input == normal.input)
            precondition(report.receipt == .sent(true) && report.verdict == .violated(.blocked))
            precondition(report.readings.map(\.slot) == [.first, .later])
            precondition(report.first == .observed(.closed) && report.last == .observed(.open))
        }
        return [first, second]
    }

    static func checkInvalid(_ request: TicketRequest) throws {
        let invalid: [(GateMode, AdmissionError)] = [
            (.foreignFirst, .scopeMismatch), (.foreignLater, .scopeMismatch),
            (.duplicateFirst, .duplicateFirst), (.reversed, .firstAfterLater),
            (.offWithReading, .disabledWithObservations)
        ]
        for (mode, expected) in invalid {
            do {
                _ = try AdmitAction(mode)(request)
                preconditionFailure("Malformed observations produced a report")
            } catch let error as AdmissionError {
                precondition(error == expected)
            }
        }
    }
}
