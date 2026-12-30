import SpecLink
import Synchronization

@MainActor
protocol OutcomeDevice: AnyObject, Sendable {
    associatedtype Request
    associatedtype Target
    associatedtype Effect
    associatedtype Reason

    func availability(_ request: Request) -> OutcomeAvailability
    func expected(_ request: Request) throws -> Target
    func perform(_ request: Request) throws -> Bool
    func observe(_ request: Request) throws -> [EffectObservation<String, Effect>]
    nonisolated static func compare(_ target: Target, _ effect: Effect) -> EffectMatch<Reason>
}

@MainActor
func evaluateOutcome<Device: OutcomeDevice>(
    _ request: Device.Request, using device: Device, scope: String, site: SpecSite,
    criterion: String, digest: String, obligation: TestObligation, invoke: () throws -> Bool
) throws -> OutcomeResult<Device.Reason> {
    guard !scope.isEmpty else { throw AttemptError.emptyScope }
    let available = device.availability(request)
    let target = try device.expected(request)
    let expectation = OutcomeCheck(scope: scope, target: target, rule: Device.compare)
    let entry = OutcomeEntry()
    let returned = try SpecRuntime.withOperation(entry.operation, sink: entry, perform: invoke)
    let entries = try entry.count(at: site)
    let readings = try device.observe(request)
    let verdict = try expectation.check(readings, availability: available)
    return OutcomeResult(verdict: verdict, returned: returned, operation: entry.operation, criterion: criterion,
                         digest: digest, obligation: obligation, entries: entries)
}

struct OutcomeResult<Reason> {
    let verdict: OutcomeVerdict<Reason>
    let returned: Bool
    let operation: UInt64
    let criterion: String
    let digest: String
    let obligation: TestObligation
    let entries: Int
}

/// The in-package comparison driver only needs the projected identities.
package var demoCatalog: (sites: [String: String], gateDigest: String, videoDigest: String) {
    (["gate": GateBinding.perform.catalogDigest, "resume": ResumePosition.perform.catalogDigest],
     GateBinding.passportDigest, ResumePosition.passportDigest)
}

enum AttemptError: Error {
    case emptyScope, invalidEntry
}

/// The probe sees entry into the request wrapper, including on a disabled
/// device. Only the device can say whether it issued a domain command.
final class OutcomeEntry: ProbeSink {
    let operation = UInt64.random(in: 1...UInt64.max)
    private let entries = Mutex<[ProbeHit]>([])

    func offer(_ hit: ProbeHit) {
        // Keep one extra hit to reject duplicates without growing the buffer.
        entries.withLock { if $0.count < 2 { $0.append(hit) } }
    }

    func count(at site: SpecSite) throws -> Int {
        try entries.withLock { hits in
            guard hits.count == 1, hits[0].operation == operation, hits[0].site == site else {
                throw AttemptError.invalidEntry
            }
            return hits.count
        }
    }
}
