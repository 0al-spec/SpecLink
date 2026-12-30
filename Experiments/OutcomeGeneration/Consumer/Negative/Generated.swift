import Admission

@MainActor
func forbidden(_ request: TicketRequest) throws {
    let _ = GateBinding.check
}
