import Foundation
import SpecLink
import Synchronization

// Raw SDK hits come from @SpecScope inside the SDK macro. The runner keeps
// these receipts out of the use journal and never replays an entry as a decision.
final class Entries: ProbeSink {
    private let captured = Mutex([ProbeHit]())

    func offer(_ hit: ProbeHit) { captured.withLock { $0.append(hit) } }

    func write(in directory: URL, operation: UInt64) throws {
        struct Log: Encodable {
            struct Hit: Encodable {
                let operation: UInt64
                let code: UInt32
                let digest: String
                let source: ProbeSource?
            }

            let operation: UInt64
            let hits: [Hit]
        }
        let hits = captured.withLock { $0 }.map { hit in
            Log.Hit(operation: hit.operation, code: hit.site.code,
                    digest: hit.site.catalogDigest, source: hit.source)
        }
        let data = try JSONEncoder().encode(Log(operation: operation, hits: hits))
        try data.write(to: directory.appendingPathComponent("entries.json"), options: .withoutOverwriting)
    }
}
