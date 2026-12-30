import Admission

@main
@MainActor
enum Triple {
    static func main() throws {
        let Admit = AdmitAction(.jam)
        let gate = try Admit(TicketRequest(presentedAt: 99))
        let player = Player(apiMS: 42_000, mode: .regression)
        let video = try player.resume()
        let sheet = try PrintDesk(.residue).submit(PageRequest(ink: .cyan))

        precondition(gate.receipt == .sent(true) && gate.verdict == .violated(.blocked))
        precondition(video.receipt == .sent(true) && video.verdict == .violated(.position))
        precondition(sheet.receipt == .queued(.cyan) && sheet.verdict == .violated(.wrongInk))

        let criteria = [gate.criterion, video.criterion, sheet.criterion]
        precondition(criteria == ["ticket-expiry", "player.resume.preserves-position", "print-first-sheet"])
        precondition(Set(criteria).count == 3)
        precondition(Set([gate.operation, video.entryOperation, sheet.operation]).count == 3)
        precondition(Set([gate.scope, video.attempt, sheet.scope]).count == 3)
        precondition(gate.entries == 1 && video.entries == 1 && sheet.entries == 1)
        print("TRIPLE 3 accepted commands, 3 violations: blocked position wrongInk")
    }
}
