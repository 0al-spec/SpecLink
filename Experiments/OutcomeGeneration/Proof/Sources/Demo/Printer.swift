import Foundation
import SpecLink

public enum Ink: Sendable { case cyan, magenta }
public struct PageRequest: Sendable {
    let ink: Ink
    public init(ink: Ink) { self.ink = ink }
}

public struct PrintDesk: Sendable {
    public typealias Input = PageRequest
    public typealias Output = PrintReport
    public enum Mode: Sendable { case calibrated, residue, lostSample }

    let mode: Mode
    public init(_ mode: Mode) { self.mode = mode }

    @MainActor
    func prepare(_ input: Input) throws -> (PageRequest, PrintDevice) {
        (input, PrintDevice(mode))
    }
}

public enum PrintReceipt: Equatable, Sendable { case queued(Ink) }
public enum PrintReason: Equatable, Sendable { case wrongInk }
public struct PrintReport: Sendable {
    public let receipt: PrintReceipt
    public let verdict: OutcomeVerdict<PrintReason>
    public let operation: UInt64
    public let scope: String
    public let entries: Int
    public let criterion, digest: String
    public let sheets: [Ink]

    @MainActor
    init(result: OutcomeResult<PrintReason, PrintReceipt>, device: PrintDevice) {
        receipt = result.returned
        verdict = result.verdict
        operation = result.operation
        scope = device.attempt
        entries = result.entries
        criterion = result.criterion
        digest = result.digest
        sheets = device.sheets.map(\.value.ink)
    }
}

@SpecObject(PrintDelivery.perform)
struct PrintCommand {
    @MainActor
    func callAsFunction(_ request: PageRequest) throws -> PrintReceipt {
        try deps.device.perform(request)
    }
}

struct Sheet { let ink: Ink }

/// A synthetic tray sensor samples the model's output, independently of the queue receipt.
@MainActor
final class PrintDevice: OutcomeDevice {
    let mode: PrintDesk.Mode
    let attempt = UUID().uuidString
    private(set) var sheets: [EffectObservation<String, Sheet>] = []

    init(_ mode: PrintDesk.Mode) { self.mode = mode }

    func scope(for request: PageRequest) -> String { attempt }
    func availability(_ request: PageRequest) -> OutcomeAvailability { .enabled }
    func expected(_ request: PageRequest) throws -> Ink { request.ink }

    func perform(_ request: PageRequest) throws -> PrintReceipt {
        let queued = PrintReceipt.queued(request.ink)
        let residue: Ink = request.ink == .cyan ? .magenta : .cyan
        let first = Sheet(ink: mode == .residue ? residue : request.ink)
        if mode != .lostSample {
            sheets.append(.init(scope: attempt, slot: .first, value: first))
        }
        sheets.append(.init(scope: attempt, slot: .later, value: Sheet(ink: request.ink)))
        return queued
    }

    func observe(_ request: PageRequest) throws -> [EffectObservation<String, Sheet>] {
        sheets
    }

    nonisolated static func compare(_ expected: Ink, _ actual: Sheet) -> EffectMatch<PrintReason> {
        actual.ink == expected ? .met : .violated(.wrongInk)
    }
}
