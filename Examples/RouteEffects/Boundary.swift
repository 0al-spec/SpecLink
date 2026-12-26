import RouteContracts

/// Only this one road at two instants is visible to the comparison.
protocol CoastObservation {
    func around(_ call: () -> Result<RouteChoice, RouteViolation>) -> (Bool, Finding.Comparison)
}

struct Finding: Encodable {
    enum Comparison: String, Encodable {
        case changed, endpointsEqual = "endpoints_equal", uncovered
    }

    let operationID: String
    let routeAgrees: Bool
    let comparison: Comparison
}

struct CoastEndpoints: CoastObservation {
    let read: () -> RoadState

    func around(_ call: () -> Result<RouteChoice, RouteViolation>) -> (Bool, Finding.Comparison) {
        let before = read()
        let choice = call()
        let after = read()
        return (choice == .success(.selected(.coast)), before == after ? .endpointsEqual : .changed)
    }
}

struct WithoutEndpoints: CoastObservation {
    func around(_ call: () -> Result<RouteChoice, RouteViolation>) -> (Bool, Finding.Comparison) {
        (call() == .success(.selected(.coast)), .uncovered)
    }
}
