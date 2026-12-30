import Admission

@MainActor
func forbidden(_ request: TicketRequest) throws {
    let _ = TicketRequest(presentedAt: 99, scope: "reuse")
}
