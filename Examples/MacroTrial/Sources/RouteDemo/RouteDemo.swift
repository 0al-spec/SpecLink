import Foundation
import RouteExample
import SpecLink

private struct Entry: Encodable {
    let operation: UInt64
    let site: UInt32
    let catalogDigest: String
    let source: ProbeSource?
}

private final class Capture: ProbeSink, @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [Entry] = []

    func offer(_ hit: ProbeHit) {
        lock.withLock {
            entries.append(Entry(operation: hit.operation, site: hit.site.code,
                                 catalogDigest: hit.site.catalogDigest, source: hit.source))
        }
    }

    var hits: [Entry] { lock.withLock { entries } }
}

@main
enum Demo {
    static func main() throws {
        precondition(builtForCurrentTrial(#filePath), "RouteDemo belongs to another client")
        let operation = UInt64.random(in: 1 ... UInt64.max)
        let sink = Capture()
        let candidates: [Route] = [.hills, .coast, .valley]
        let roads = RoadSnapshot(closed: [.hills])
        let selected = SpecRuntime.withOperation(operation, sink: sink) {
            selectRoute(candidates, roads: roads)
        }
        print(operation, selected.label)
        for entry in sink.hits {
            print(String(decoding: try JSONEncoder().encode(entry), as: UTF8.self))
        }
    }
}
