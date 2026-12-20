import Foundation
import SpecLink
import RouteExample
#if CoreTracing
import SpecificationCore
#endif

// Single-threaded demonstration only. A production sink would enqueue a small record.
private struct DemoSink: ProbeSink {
    private struct Entry: Encodable {
        let operation: UInt64
        let site: UInt32
        let catalogDigest, event: String
        let timeMS: Int64
        let source: ProbeSource?
    }

    let entriesOnly: Bool
    func offer(_ hit: ProbeHit) {
        if entriesOnly {
            let time = Int64(Date().timeIntervalSince1970 * 1_000)
            let id = UUID().uuidString
            let entry = Entry(operation: hit.operation, site: hit.site.code,
                              catalogDigest: hit.site.catalogDigest, event: id, timeMS: time,
                              source: hit.source)
            do {
                print(String(decoding: try JSONEncoder().encode(entry), as: UTF8.self))
            } catch {
                preconditionFailure("Could not encode the local entry: \(error)")
            }
            return
        }
        print("local entry operation=\(hit.operation) site=\(hit.site.code)")
    }
}

// The generated projection keeps only roads. The sink belongs to the operation.
private struct AppServices: RouteSpec.SelectionSource {
    let roads: any RoadReading
    let sink: DemoSink
}

@main
enum Demo {
    static func main() {
        if CommandLine.arguments.dropFirst().first == "--observe-use" {
            do {
                try ObservedRoute.run(Array(CommandLine.arguments.dropFirst(2)))
            } catch {
                FileHandle.standardError.write(Data("route-demo: \(error)\n".utf8))
                exit(1)
            }
            return
        }
        #if CoreTracing
        // This one-shot program has exactly one operation. Validate the optional Core spans.
        let timeline = SpecificationTraceTimeline()
        let recorder = SpecificationTraceRecorder(timeline: timeline)
        let start = timeline.mark()
        SpecificationTraceRuntime.defaultRecorder = recorder
        #endif
        let entriesOnly = CommandLine.arguments.contains("--entries-only")
        let services = AppServices(roads: RoadSnapshot(closed: [.hills]),
                                   sink: DemoSink(entriesOnly: entriesOnly))
        let select = RouteSelector(from: services)
        let route = SpecRuntime.withOperation(42, sink: services.sink) {
            select([Candidate(.hills, isPassable: true), Candidate(.coast, isPassable: true)])
        }
        #if CoreTracing
        SpecificationTraceRuntime.defaultRecorder = nil
        let end = timeline.mark()
        let events = recorder.events
        precondition(events.map(\.outcome) == [.unsatisfied, .satisfied])
        precondition(events.allSatisfy {
            ($0.startPosition?.sequence ?? 0) > start.sequence &&
            ($0.completionPosition?.sequence ?? .max) < end.sequence
        })
        if !entriesOnly { print("core trace=unsatisfied,satisfied") }
        #endif
        if entriesOnly { return }
        print("domain result=\(route?.rawValue ?? "noPath")")
    }
}
