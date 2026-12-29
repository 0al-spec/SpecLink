import Testing
import SpecTesting
@testable import GateKit

@Test(.verifies(GateSpec.expiry))
func closesAtExpiry() throws {
    let flow = try GateSpecFlow(.init(signs: RussianSigns()))
    let ticket = Ticket(validUntil: 100, presentedAt: 100)
    #expect(try flow.observe(ticket) == .closed)
}

@Test
func opensBeforeExpiry() throws {
    let flow = try GateSpecFlow(.init(signs: RussianSigns()))
    let ticket = Ticket(validUntil: 100, presentedAt: 99)
    #expect(try flow.observe(ticket) == .open)
}
