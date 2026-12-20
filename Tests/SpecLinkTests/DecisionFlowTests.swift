import SpecLink
import Testing

@Test
func observeTheArgumentEvenWhenTheReturnMasksAWrongBinding() {
    struct Request { let route: String }
    struct Response { let route: String }
    var steps: [String] = []
    let response = DecisionFlow.run(
        decide: { "coast" },
        bind: { decision in
            steps.append("bind \(decision)")
            return Request(route: "valley")
        },
        consume: { input in
            steps.append("consume \(input.route)")
            return Response(route: "coast")
        },
        onDecision: { decision in
            steps.append("decide \(decision)")
            return 11
        },
        onInput: { input, previous in
            steps.append("input \(input.route) from \(previous)")
            return 12
        },
        onReturn: { output, previous in
            steps.append("output \(output.route) from \(previous)")
        }
    )
    #expect(steps == ["decide coast", "bind coast", "input valley from 11",
                      "consume valley", "output coast from 12"])
    #expect(response.route == "coast")
}

private enum Stop: Error, Equatable { case decision, binding, consumer }

@Test(arguments: [Stop.decision, .binding, .consumer])
private func throwingStagesDoNotProduceLaterObservations(_ failure: Stop) {
    var seen: [Int] = []
    #expect(throws: failure) {
        try DecisionFlow.run(
            decide: {
                if failure == .decision { throw failure }
                return 1
            },
            bind: { value in
                if failure == .binding { throw failure }
                return value + 1
            },
            consume: { value in
                if failure == .consumer { throw failure }
                return value + 1
            },
            onDecision: { seen.append($0) },
            onInput: { value, _ in seen.append(value) },
            onReturn: { value, _ in seen.append(value) }
        )
    }
    switch failure {
    case .decision: #expect(seen.isEmpty)
    case .binding: #expect(seen == [1])
    case .consumer: #expect(seen == [1, 2])
    }
}
