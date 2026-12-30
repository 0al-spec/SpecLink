import Admission

@MainActor
func forbidden(_ request: TicketRequest) throws {
    let _: Bool = try Admit(request)
}
