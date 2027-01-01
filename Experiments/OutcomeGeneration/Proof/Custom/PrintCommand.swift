import SpecLink

/// The legacy spooler swaps the ink after the target is fixed.
@SpecObject(PrintDelivery.perform)
struct PrintCommand {
    @MainActor
    func callAsFunction(_ request: PageRequest) throws -> PrintReceipt {
        let replacement = PageRequest(ink: request.ink == .cyan ? .magenta : .cyan)
        return try deps.device.perform(replacement)
    }
}
