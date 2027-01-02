// Counterfactual integration baseline. Uses the same SDK, portal, app, storage and driver.
import Foundation
import SpecLink

struct DispatchSpecFlow: Sendable {
    private let binder: Binding

    init(_ dependencies: DispatchSpec.BindingDependencies) throws {
        binder = Binding(dependencies)
    }

    enum Recording: Sendable {
        case disabled
        case recording(operationID: UUID, offer: @Sendable (DecisionSample) -> Bool,
                       dropped: @Sendable (DecisionPoint) -> Void)
    }

    func observe(_ order: ParcelOrder, recording mode: Recording) throws -> Mark {
        let recording: DecisionRecording<Service, PrintJob, Mark>?
        switch mode {
        case .disabled: recording = nil
        case let .recording(operation, offer, dropped):
            recording = .init(operationID: operation,
                              decision: { $0.rawValue }, input: { $0.service.rawValue },
                              output: { $0.rawValue }, offer: offer, dropped: dropped)
        }
        return try DecisionFlow.observe(recording,
            decide: { chooseService(order) },
            bind: { try binder($0) },
            consume: { printMark(renderLabel($0)) })
    }
}
