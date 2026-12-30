import SpecLink

struct TicketRequest {
    let scope: String
    let presentedAt: Int
    let validUntil = 100
}

struct TicketTarget { let shouldOpen: Bool }
enum TicketEffect { case closed, open }
enum TicketReason: Equatable { case blocked, openedAfterExpiry }

@SpecObject(GateBinding.perform)
struct Admit {
    @MainActor
    func callAsFunction(_ request: TicketRequest) throws -> Bool {
        try deps.device.perform(request)
    }
}

private enum Access { case admit, deny }
private enum Fact: Equatable { case selected(Access), received(Access), returned(Bool) }

// Local turnstile model. Read the latch independently of command acceptance.
// Only the first latch state is compared here. Denial and transfer are checked separately.
@MainActor
final class TicketDevice: OutcomeDevice {
    enum Fault {
        case none, jam, missingFirst, stuckOpen, earlyExpiry, changedInput, falseReply, off
        case foreignFirst, foreignLater, duplicateFirst, reversed, offWithReading
    }

    let fault: Fault
    private var targetPinned = false
    private var latch = TicketEffect.closed
    fileprivate private(set) var facts = [Fact]()
    private(set) var entries = 0

    init(_ fault: Fault) { self.fault = fault }

    func availability(_ request: TicketRequest) -> OutcomeAvailability {
        fault == .off || fault == .offWithReading ? .disabled : .enabled
    }

    func expected(_ request: TicketRequest) throws -> TicketTarget {
        precondition(!targetPinned && entries == 0)
        targetPinned = true
        return TicketTarget(shouldOpen: request.presentedAt < request.validUntil)
    }

    func perform(_ request: TicketRequest) throws -> Bool {
        precondition(targetPinned && entries == 0)
        entries += 1
        guard availability(request) == .enabled else { return false }
        return DecisionFlow.run(
            decide: { () -> Access in
                let expiry = request.validUntil - (fault == .earlyExpiry ? 1 : 0)
                return request.presentedAt < expiry ? .admit : .deny
            },
            bind: { fault == .changedInput ? .admit : $0 },
            consume: { access in
                // The interlock independently checks expiry, even for a substituted admit.
                let unlock = access == .admit && request.presentedAt < request.validUntil
                if fault == .stuckOpen || (unlock && fault != .jam && fault != .missingFirst) {
                    latch = .open
                }
                return fault != .falseReply
            },
            onDecision: { facts.append(.selected($0)) },
            onInput: { command, _ in facts.append(.received(command)) },
            onReturn: { reply, _ in facts.append(.returned(reply)) })
    }

    typealias Reading = EffectObservation<String, TicketEffect>

    func observe(_ request: TicketRequest) throws -> [Reading] {
        precondition(entries == 1)
        let first = Reading(scope: request.scope, slot: .first, value: latch)
        let later = Reading(scope: request.scope, slot: .later, value: latch)
        switch fault {
        case .off: return []
        case .foreignFirst: return [Reading(scope: "foreign", slot: .first, value: latch)]
        case .foreignLater: return [first, Reading(scope: "foreign", slot: .later, value: latch)]
        case .duplicateFirst: return [first, first]
        case .reversed: return [later, first]
        case .jam, .missingFirst:
            latch = .open  // Release the stuck latch only after the first reading.
            let recovered = Reading(scope: request.scope, slot: .later, value: latch)
            return fault == .jam ? [first, recovered] : [recovered]
        default: return [first]
        }
    }

    nonisolated static func compare(_ target: TicketTarget, _ effect: TicketEffect) -> EffectMatch<TicketReason> {
        if target.shouldOpen { return effect == .open ? .met : .violated(.blocked) }
        return effect == .closed ? .met : .violated(.openedAfterExpiry)
    }
}

// Independent expectations exercise both paths on fresh instances with the same inputs.
private typealias Finding = Result<OutcomeVerdict<TicketReason>, OutcomeError>

@MainActor
func checkGate() throws -> Int {
    typealias Trial = (time: Int, fault: TicketDevice.Fault, facts: [Fact], reply: Bool, result: Finding)
    let granted: [Fact] = [.selected(.admit), .received(.admit), .returned(true)]
    let denied: [Fact] = [.selected(.deny), .received(.deny), .returned(true)]
    let cases: [Trial] = [
        (99, .none, granted, true, .success(.met)),
        (100, .none, denied, true, .success(.met)),
        (101, .none, denied, true, .success(.met)),
        (101, .stuckOpen, denied, true, .success(.violated(.openedAfterExpiry))),
        (99, .jam, granted, true, .success(.violated(.blocked))),
        (99, .missingFirst, granted, true, .success(.unknown)),
        (99, .off, [], false, .success(.unavailable)),
        (99, .earlyExpiry, denied, true, .success(.violated(.blocked))),
        // A closed first latch meets the effect rule despite a broken denial transfer.
        (100, .changedInput, [.selected(.deny), .received(.admit), .returned(true)], true, .success(.met)),
        (99, .falseReply, [.selected(.admit), .received(.admit), .returned(false)], false, .success(.met)),
        (99, .foreignFirst, granted, true, .failure(.scopeMismatch)),
        (99, .foreignLater, granted, true, .failure(.scopeMismatch)),
        (99, .duplicateFirst, granted, true, .failure(.duplicateFirst)),
        (99, .reversed, granted, true, .failure(.firstAfterLater)),
        (99, .offWithReading, [], false, .failure(.disabledWithObservations))
    ]
    for (index, test) in cases.enumerated() {
        let request = TicketRequest(scope: "gate-\(index)", presentedAt: test.time)
        let device = TicketDevice(test.fault)
        let available = device.availability(request)
        let target = try device.expected(request)
        let direct = OutcomeCheck(scope: request.scope, target: target, rule: TicketDevice.compare)
        let returned = try device.perform(request)
        let readings = try device.observe(request)
        let baseline = Result { () throws(OutcomeError) in
            try direct.check(readings, availability: available)
        }
        precondition(baseline == test.result && returned == test.reply, "direct \(test.fault)")
        precondition(device.facts == test.facts)

        let generated = TicketDevice(test.fault)
        do {
            let report = try GateBinding.check(request, using: generated)
            precondition(Finding.success(report.verdict) == baseline && report.returned == returned)
            precondition(report.entries == 1 && report.criterion == "ticket-expiry")
            precondition(report.digest == GateBinding.passportDigest)
            precondition(report.obligation == TestObligation(code: 1, catalogDigest: GateBinding.perform.catalogDigest))
        } catch let error as OutcomeError {
            precondition(Finding.failure(error) == baseline, "generated \(test.fault)")
        }
        precondition(generated.entries == 1 && generated.facts == test.facts)
    }
    return cases.count
}
