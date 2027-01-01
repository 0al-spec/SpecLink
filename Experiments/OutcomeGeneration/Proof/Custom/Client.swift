import Admission

@main
@MainActor
enum CustomClient {
    static func main() {
        do {
            let desk = PrintDesk(.calibrated)
            let report = try desk.submit(PageRequest(ink: .cyan))
            precondition(report.entries == 1 && report.receipt == .queued(.magenta))
            precondition(report.sheets == [.magenta, .magenta])
            precondition(report.verdict == .violated(.wrongInk))
            print(report.criterion, report.digest)
            print("CUSTOM cyan -> magenta: wrongInk")
        } catch {
            print("PrintClient rejected:", error)
        }
    }
}
