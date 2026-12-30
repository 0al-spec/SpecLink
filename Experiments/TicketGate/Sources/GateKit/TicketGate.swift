import SpecLink

struct Ticket {
    let validUntil: Int
    let presentedAt: Int
}

enum Access: UInt32, Sendable {
    case deny = 1
    case admit = 2
}

@Implements(GateSpec.access)
func decideAccess(_ ticket: Ticket) -> Access {
    ticket.presentedAt < ticket.validUntil ? .admit : .deny
}

protocol SignReading: Sendable {
    func text(for access: Access) -> String
}

struct GateCommand: Sendable {
    let access: Access
    let text: String
}

@SpecObject(GateSpec.prepare)
struct PrepareGate: Sendable {
    func callAsFunction(_ access: Access) -> GateCommand {
        GateCommand(access: access, text: deps.signs.text(for: access))
    }
}

enum GateMotion {
    case unlock, lock
}

@Consumes(GateSpec.consumerRole, input: \GateCommand.access)
func driveGate(_ command: GateCommand) -> GateMotion {
    command.access == .admit ? .unlock : .lock
}

enum GateState: UInt32, Sendable {
    case closed = 10
    case open = 20
}

@Produces(GateSpec.outputRole)
func resultingState(_ motion: GateMotion) -> GateState {
    motion == .unlock ? .open : .closed
}
