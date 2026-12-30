import Foundation
import SpecLink

public struct TicketRequest: Sendable {
    public let presentedAt: Int
    public let validUntil = 100
    public init(presentedAt: Int) { self.presentedAt = presentedAt }
}

/// A configured local model. The generated call creates a fresh device for each attempt.
public struct AdmitAction: Sendable {
    public typealias Input = TicketRequest
    public typealias Output = AdmitReport

    let configuration: GateMode
    public init(_ configuration: GateMode) { self.configuration = configuration }

    @MainActor
    func prepare(_ input: Input) throws -> (TicketRequest, TicketDevice) {
        (input, TicketDevice(configuration))
    }
}

public let Admit = AdmitAction(.normal)

public enum GateMode: Sendable {
    case normal, jam, missingFirst, stuckOpen, relock, earlyExpiry, changedInput, falseReply, off
    case foreignFirst, foreignLater, duplicateFirst, reversed, offWithReading
}

public typealias AdmissionError = OutcomeError
public enum TicketReason: Equatable, Sendable { case blocked, openedAfterExpiry }
public enum TicketEffect: Sendable { case closed, open }
public enum TicketReadingState: Equatable, Sendable { case observed(TicketEffect), unobserved }
public enum TicketAccess: Sendable { case none, admit, deny }
public enum TicketReceipt: Equatable, Sendable { case notSent, sent(Bool) }
public enum TicketTransfer: Sendable { case notSent, aligned, changed }

public struct TicketReading: Sendable {
    public enum Slot: Sendable { case first, later }
    public let scope: String
    public let slot: Slot
    public let value: TicketEffect
}

/// The verdict concerns the first latch response. Transfer and reply remain separate facts.
public struct AdmitReport: Sendable {
    public let scope: String
    public let operation: UInt64
    public let entries, commands: Int
    public let criterion, digest: String
    public let verdict: OutcomeVerdict<TicketReason>
    public let decision, input: TicketAccess
    public let receipt: TicketReceipt
    public let readings: [TicketReading]

    public var transfer: TicketTransfer {
        guard commands > 0 else { return .notSent }
        return decision == input ? .aligned : .changed
    }

    /// Dropping the first reading leaves a gap even if the later latch opens.
    public var first: TicketReadingState {
        readings.first { $0.slot == .first }.map { .observed($0.value) } ?? .unobserved
    }

    public var last: TicketReadingState {
        readings.last.map { .observed($0.value) } ?? .unobserved
    }

    @MainActor
    init(result: OutcomeResult<TicketReason, Bool>, device: TicketDevice) {
        scope = device.scope
        operation = result.operation
        entries = result.entries
        commands = device.commands
        criterion = result.criterion
        digest = result.digest
        verdict = result.verdict
        decision = device.decision
        input = device.input
        receipt = device.receipt
        readings = device.readings.map {
            TicketReading(scope: $0.scope, slot: $0.slot == .first ? .first : .later, value: $0.value)
        }
    }
}

struct TicketTarget { let shouldOpen: Bool }

@SpecObject(GateBinding.perform)
struct AdmitCommand {
    @MainActor
    func callAsFunction(_ request: TicketRequest) throws -> Bool {
        try deps.device.perform(request)
    }
}

private enum Fact: Equatable { case selected(TicketAccess), received(TicketAccess), returned(Bool) }

// Local turnstile model. Read the latch independently of command acceptance.
// Only the first latch state is compared here. Denial and transfer are checked separately.
@MainActor
final class TicketDevice: OutcomeDevice {
    let scope = UUID().uuidString
    let fault: GateMode
    private(set) var commands = 0
    private(set) var decision = TicketAccess.none
    private(set) var input = TicketAccess.none
    private(set) var receipt = TicketReceipt.notSent
    private var targetPinned = false
    private(set) var latch = TicketEffect.closed
    private(set) var readings = [Reading]()
    fileprivate private(set) var facts = [Fact]()
    private(set) var entries = 0

    init(_ fault: GateMode) { self.fault = fault }

    func scope(for request: TicketRequest) -> String { scope }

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
        guard availability(request) == .enabled else {
            if fault == .offWithReading { sense(.first, scope: scope) }
            return false
        }
        return DecisionFlow.run(
            decide: { () -> TicketAccess in
                let expiry = request.validUntil - (fault == .earlyExpiry ? 1 : 0)
                return request.presentedAt < expiry ? .admit : .deny
            },
            bind: { fault == .changedInput ? .admit : $0 },
            consume: { access in
                commands += 1
                drive(access, for: request)
                return fault != .falseReply
            },
            onDecision: { access in
                decision = access
                facts.append(.selected(access))
            },
            onInput: { command, _ in
                input = command
                facts.append(.received(command))
            },
            onReturn: { reply, _ in
                receipt = .sent(reply)
                facts.append(.returned(reply))
            })
    }

    typealias Reading = EffectObservation<String, TicketEffect>

    private func drive(_ access: TicketAccess, for request: TicketRequest) {
        // The interlock independently checks expiry, even for a substituted admit.
        let unlock = access == .admit && request.presentedAt < request.validUntil
        let stuck = fault == .jam || fault == .missingFirst
        if fault == .stuckOpen || fault == .relock || (unlock && !stuck) { latch = .open }
        // A denied command also produces a first response when the latch stays closed.
        sense(.first, scope: scope)
        if (stuck && unlock) || fault == .relock {
            latch = fault == .relock ? .closed : .open
            sense(.later, scope: scope)
        } else if fault == .foreignLater || fault == .reversed {
            sense(.later, scope: scope)
        }
    }

    private func sense(_ slot: Reading.Slot, scope: String) {
        if slot == .first && fault == .missingFirst { return }
        let foreign = slot == .first ? fault == .foreignFirst : fault == .foreignLater
        let reading = Reading(scope: foreign ? "foreign" : scope, slot: slot, value: latch)
        readings.append(reading)
        if fault == .duplicateFirst { readings.append(reading) }
        if fault == .reversed && slot == .later { readings.reverse() }
    }

    func observe(_ request: TicketRequest) throws -> [Reading] {
        precondition(entries == 1)
        return readings
    }

    nonisolated static func compare(_ target: TicketTarget, _ effect: TicketEffect) -> EffectMatch<TicketReason> {
        if target.shouldOpen { return effect == .open ? .met : .violated(.blocked) }
        return effect == .closed ? .met : .violated(.openedAfterExpiry)
    }
}

// Independent expectations exercise both paths on fresh instances with the same inputs.
private typealias Finding = Result<OutcomeVerdict<TicketReason>, OutcomeError>

@MainActor
package func checkGate() throws -> Int {
    typealias Trial = (time: Int, fault: GateMode, facts: [Fact], reply: Bool, result: Finding)
    let granted: [Fact] = [.selected(.admit), .received(.admit), .returned(true)]
    let denied: [Fact] = [.selected(.deny), .received(.deny), .returned(true)]
    let cases: [Trial] = [
        (99, .normal, granted, true, .success(.met)),
        (100, .normal, denied, true, .success(.met)),
        (101, .normal, denied, true, .success(.met)),
        (101, .stuckOpen, denied, true, .success(.violated(.openedAfterExpiry))),
        (101, .relock, denied, true, .success(.violated(.openedAfterExpiry))),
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
    for test in cases {
        let request = TicketRequest(presentedAt: test.time)
        let device = TicketDevice(test.fault)
        let available = device.availability(request)
        let target = try device.expected(request)
        let direct = OutcomeCheck(scope: device.scope, target: target, rule: TicketDevice.compare)
        let returned = try device.perform(request)
        if test.fault == .relock {
            // The transient opening must already be in the journal at the return boundary.
            precondition(device.latch == .closed && device.readings.map(\.value) == [.open, .closed])
        }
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
        precondition(generated.scope != device.scope && generated.commands == device.commands)
        precondition(generated.latch == device.latch && generated.readings.map(\.value) == readings.map(\.value))
    }
    return cases.count
}
