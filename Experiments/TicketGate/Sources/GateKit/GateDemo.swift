import Foundation
import SpecLink
import Synchronization

struct RussianSigns: SignReading {
    func text(for access: Access) -> String {
        access == .admit ? "Проходите" : "Билет недействителен"
    }
}

private final class GateEntries: ProbeSink {
    let hits = Mutex([ProbeHit]())

    func offer(_ hit: ProbeHit) {
        hits.withLock { $0.append(hit) }
    }
}

@main
struct GateDemo {
    static func main() throws {
        let ticket = Ticket(validUntil: 100, presentedAt: 99)
        let prepare = PrepareGate(.init(signs: RussianSigns()))
        let command = prepare(decideAccess(ticket))
        precondition(command.access == .admit && command.text == "Проходите")

        let flow = try GateSpecFlow(.init(signs: RussianSigns()))
        for time in [99, 100, 101] {
            let ticket = Ticket(validUntil: 100, presentedAt: time)
            let operation = UInt64(time)
            let sink = GateEntries()
            let samples = Mutex([DecisionSample]())
            let operationID = UUID()
            let recording = GateSpecFlow.Recording.recording(operationID: operationID, offer: { sample in
                samples.withLock { $0.append(sample) }
                return true
            }, dropped: { _ in preconditionFailure("Unexpected drop") })

            let state = try SpecRuntime.withOperation(operation, sink: sink) {
                try flow.observe(ticket, recording: recording)
            }

            let hits = sink.hits.withLock { $0 }
            precondition(hits.count == 1 && hits[0].operation == operation && hits[0].site == GateSpec.prepare)
            let events = samples.withLock { $0 }
            let codes = events.map(\.code)
            let expected: [UInt32] = time == 99 ? [2, 2, 20] : [1, 1, 10]
            precondition(codes == expected && state.rawValue == expected[2])
            precondition(events[1].point.follows(events[0].point) && events[2].point.follows(events[1].point))
            let fields = events.map { flow.fields(for: $0) }
            precondition(fields.map(\.sequence) == [1, 2, 3])
            precondition(fields.map(\.element) == ["choose", "drive", "state"])
            precondition(fields.map(\.field) == ["chosen_access", "received_access", "gate_state"])
            precondition(fields.allSatisfy { $0.operationID == operationID && $0.callID == fields[0].callID })
            precondition(Set(fields.map(\.eventID)).count == 3 && fields[0].links.isEmpty)
            precondition(fields[1].links == ["decision_event_id": fields[0].eventID])
            precondition(fields[2].links == ["consumer_event_id": fields[1].eventID])
            print(time, state, codes, "prepare", hits[0].site.code)
        }
    }
}
