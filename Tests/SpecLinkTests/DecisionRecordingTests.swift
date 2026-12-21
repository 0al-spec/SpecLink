import Foundation
import SpecLink
import Testing

private struct Choice: Sendable { let code: UInt32 }
private struct Argument: Sendable { let code: UInt32, privateText: String }
private struct Response: Sendable, Equatable { let code: UInt32 }

private typealias Recording = DecisionRecording<Choice, Argument, Response>

private struct Tape: Sendable {
    struct Entry: Sendable {
        let point: DecisionPoint
        let acceptedCode: UInt32?
    }
    enum Mode: Sendable { case off, on, dropInput, full }
    let pipe = AsyncStream<Entry>.makeStream()

    func recording(_ mode: Mode, operationID: UUID = UUID()) -> Recording? {
        guard mode != .off else { return nil }
        return .init(operationID: operationID, decision: { $0.code }, input: { $0.code }, output: { $0.code },
                     offer: { sample in
            if mode == .full { return false }
            if mode == .dropInput, case .input = sample.point.link { return false }
            pipe.continuation.yield(.init(point: sample.point, acceptedCode: sample.code))
            return true
        }, dropped: { point in
            pipe.continuation.yield(.init(point: point, acceptedCode: nil))
        })
    }

    func finish() async -> [Entry] {
        pipe.continuation.finish()
        var log: [Entry] = []
        for await entry in pipe.stream { log.append(entry) }
        return log
    }
}

@Test(arguments: [Tape.Mode.off, .on, .dropInput, .full])
private func observesActualHandoffWithoutChangingResponse(_ mode: Tape.Mode) async throws {
    let tape = Tape()
    let result = DecisionFlow.observe(tape.recording(mode), decide: { Choice(code: 1) },
        bind: { _ in Argument(code: 2, privateText: "sensitive field") }, consume: { _ in Response(code: 1) })
    #expect(result == Response(code: 1))
    let log = await tape.finish()
    if mode == .off { #expect(log.isEmpty); return }
    try #require(log.count == 3)
    let offered = log.map(\.acceptedCode)
    switch mode {
    case .on: #expect(offered == [1, 2, 1])
    case .dropInput: #expect(offered == [1, nil, 1])
    case .full: #expect(offered == [nil, nil, nil])
    case .off: break
    }
    #expect(log[1].point.follows(log[0].point))
    #expect(log[2].point.follows(log[1].point))
    #expect(!log[2].point.follows(log[0].point))
    #expect(!String(reflecting: log).contains("sensitive field"))
}

/// One test-controlled suspension. No wall-clock or scheduler ordering.
private actor Gate {
    private var blocked: CheckedContinuation<Void, Never>?
    private var ready: CheckedContinuation<Void, Never>?

    func park() async {
        await withCheckedContinuation {
            blocked = $0
            ready?.resume()
            ready = nil
        }
    }

    func waitForArrival() async {
        if blocked == nil { await withCheckedContinuation { ready = $0 } }
    }

    func resume() {
        blocked?.resume()
        blocked = nil
    }
}

private actor Consumer {
    private(set) var calls: [String] = []

    func receive(_ argument: Argument) -> Response {
        calls.append(argument.privateText)
        return Response(code: argument.code)
    }

    func cancellable(_ argument: Argument, gate: Gate) async throws -> Response {
        await gate.park()
        try Task.checkCancellation()
        return receive(argument)
    }
}

private func call(_ label: String, gate: Gate, service: Consumer, recording: Recording?) async -> Response {
    await DecisionFlow.observeAsync(recording, decide: { Choice(code: 1) }, bind: { value in
        await gate.park()
        return Argument(code: value.code, privateText: label)
    }, consume: { await service.receive($0) })
}

@Test(arguments: [false, true])
private func interleavedEqualDecisionsKeepTheirOwnReferences(_ repeatOperation: Bool) async throws {
    let service = Consumer()
    let tape = Tape()
    let firstOperation = UUID()
    let secondOperation = repeatOperation ? firstOperation : UUID()
    let gate1 = Gate(), gate2 = Gate()
    async let a = call("first", gate: gate1, service: service, recording: tape.recording(.on, operationID: firstOperation))
    await gate1.waitForArrival()
    async let b = call("second", gate: gate2, service: service, recording: tape.recording(.on, operationID: secondOperation))
    await gate2.waitForArrival()
    await gate2.resume()
    let second = await b
    await gate1.resume()
    let first = await a
    #expect(await service.calls == ["second", "first"])
    #expect(first == Response(code: 1) && first == second)
    let log = await tape.finish()
    try #require(log.count == 6)
    let points = log.map(\.point)
    guard case .decision(let firstRef) = points[0].link, case .decision(let secondRef) = points[1].link,
          case .input(let secondInput, _) = points[2].link, case .output(let secondResult, _) = points[3].link,
          case .input(let firstInput, _) = points[4].link, case .output(let firstResult, _) = points[5].link else {
        Issue.record("Unexpected boundary order")
        return
    }
    #expect(firstRef.operationID == firstOperation && secondRef.operationID == secondOperation)
    #expect(firstRef.callID != secondRef.callID)
    #expect(firstRef.callID == firstResult.callID && secondRef.callID == secondResult.callID)
    let ids = [firstRef.eventID, secondRef.eventID, firstInput.eventID,
               firstResult.eventID, secondInput.eventID, secondResult.eventID]
    #expect(Set(ids).count == 6)
    for (origin, input, result) in [(0, 4, 5), (1, 2, 3)] {
        #expect(points[input].follows(points[origin]))
        #expect(!points[input].follows(points[1 - origin]))
        #expect(points[result].follows(points[input]))
        #expect(!points[result].follows(points[input == 2 ? 4 : 2]))
    }
}

@Test(arguments: [Tape.Mode.off, .on, .full])
private func cooperativeCancellationReachesTheCaller(_ mode: Tape.Mode) async throws {
    let service = Consumer(), gate = Gate()
    let tape = Tape()
    let task = Task {
        try await DecisionFlow.observeAsync(tape.recording(mode), decide: { Choice(code: 1) },
            bind: { Argument(code: $0.code, privateText: "one") },
            consume: { try await service.cancellable($0, gate: gate) })
    }
    await gate.waitForArrival()
    task.cancel()
    await gate.resume()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(await service.calls.isEmpty)
    let log = await tape.finish()
    #expect(log.count == (mode == .off ? 0 : 2))
    #expect(!log.contains { if case .output = $0.point.link { true } else { false } })
}

private enum Fault: Int, Error, CaseIterable { case decide, bind, consume }

@Test(arguments: Fault.allCases, [Tape.Mode.off, .on, .full])
private func aThrownErrorNeverCreatesALaterSample(_ fault: Fault, _ mode: Tape.Mode) async {
    func decide() throws -> Choice {
        if fault == .decide { throw fault }
        return Choice(code: 1)
    }
    func bind(_ value: Choice) throws -> Argument {
        if fault == .bind { throw fault }
        return .init(code: value.code, privateText: "hidden")
    }
    func consume(_ value: Argument) throws -> Response { throw fault }

    let tape = Tape(), asyncTape = Tape()
    #expect(throws: fault) {
        try DecisionFlow.observe(tape.recording(mode), decide: decide, bind: bind, consume: consume)
    }
    await #expect(throws: fault) {
        try await DecisionFlow.observeAsync(asyncTape.recording(mode), decide: decide, bind: bind, consume: consume)
    }
    let expected = mode == .off ? 0 : fault.rawValue
    #expect(await tape.finish().count == expected)
    #expect(await asyncTape.finish().count == expected)
}

/// A caller can keep actor-owned, non-Sendable state in its own isolation domain.
@MainActor
private final class LocalService {
    private final class Token { var code: UInt32 = 1 }
    private let token = Token()

    func perform(_ recording: Recording?) async -> Response {
        await DecisionFlow.observeAsync(recording, decide: {
            Choice(code: self.token.code)
        }, bind: { value in
            await Task.yield()
            return Argument(code: value.code + self.token.code, privateText: "inside actor")
        }, consume: { value in
            self.token.code = value.code
            return Response(code: self.token.code)
        })
    }
}

@Test @MainActor
private func actorIsolationPersistsAcrossSuspension() async {
    let tape = Tape()
    let plain = await LocalService().perform(nil)
    let traced = await LocalService().perform(tape.recording(.on))
    #expect(plain == traced)
    #expect(await tape.finish().map(\.acceptedCode) == [1, 2, 2])
}

@Test
private func concurrentCallsRemainSeparateUnderLoad() async throws {
    let tape = Tape()
    let recording = tape.recording(.on)
    let results = await withTaskGroup(of: Response.self, returning: [Response].self) { group in
        for _ in 0..<64 {
            group.addTask {
                await DecisionFlow.observeAsync(recording, decide: { Choice(code: 8) },
                    bind: { value in
                        await Task.yield()
                        return Argument(code: value.code, privateText: "sensitive")
                    }, consume: { input in
                        await Task.yield()
                        return Response(code: input.code)
                    })
            }
        }
        var results: [Response] = []
        for await value in group { results.append(value) }
        return results
    }
    #expect(results == Array(repeating: Response(code: 8), count: 64))
    let log = await tape.finish()
    let groups = Dictionary(grouping: log) { event in
        switch event.point.link {
        case .decision(let id): id.callID
        case .input(let id, _): id.callID
        case .output(let id, _): id.callID
        }
    }
    try #require(groups.count == 64)
    for entries in groups.values {
        try #require(entries.count == 3)
        #expect(entries[1].point.follows(entries[0].point))
        #expect(entries[2].point.follows(entries[1].point))
    }
}

@Test(arguments: [Tape.Mode.off, .on, .dropInput, .full])
private func theConsumerCanSucceedDespiteCancellation(_ mode: Tape.Mode) async throws {
    let gate = Gate()
    let tape = Tape()
    let task = Task {
        await DecisionFlow.observeAsync(tape.recording(mode), decide: { Choice(code: 1) },
            bind: { Argument(code: $0.code, privateText: "local") },
            consume: { value in
                await gate.park()
                return Response(code: value.code + 1)
            })
    }
    await gate.waitForArrival()
    task.cancel()
    await gate.resume()
    #expect(await task.value == Response(code: 2))
    let log = await tape.finish()
    #expect(log.count == (mode == .off ? 0 : 3))
    if mode == .on { #expect(log.map(\.acceptedCode) == [1, 1, 2]) }
}
