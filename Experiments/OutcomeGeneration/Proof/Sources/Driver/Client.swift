import Admission

@main
@MainActor
enum PrintClient {
    static func main() {
        do {
            try run()
        } catch {
            print("PrintClient rejected:", error)
        }
    }

    static func run() throws {
        let desk = PrintDesk(.calibrated)
        let request = PageRequest(ink: .cyan)
        let first: PrintReport = try desk.submit(request)
        let wrong = try PrintDesk(.residue).submit(request)
        let lost = try PrintDesk(.lostSample).submit(request)
        let repeated = try desk.submit(request)

        precondition(first.sheets == [.cyan, .cyan] && first.verdict == .met)
        precondition(wrong.sheets == [.magenta, .cyan] && wrong.verdict == .violated(.wrongInk))
        precondition(lost.sheets == [.cyan] && lost.verdict == .unknown)
        precondition(repeated.sheets == first.sheets && repeated.verdict == .met)
        let reports = [first, wrong, lost, repeated]
        precondition(Set(reports.map(\.operation)).count == reports.count)
        precondition(Set(reports.map(\.scope)).count == reports.count)
        for report in reports {
            precondition(!report.scope.isEmpty)
            precondition(report.entries == 1 && report.receipt == .queued(.cyan))
            precondition(report.criterion == first.criterion && report.digest == first.digest)
        }
        print(first.criterion, first.digest)
        print("MET WRONG LOSS REPEAT")
    }
}
