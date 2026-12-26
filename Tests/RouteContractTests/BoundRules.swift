import RouteContracts
import SpecLink
import SpecificationCore

struct BoundRules {
    let base: RouteRules
    init(_ deps: RouteSpec.SelectionDependencies) { base = RouteRules(deps) }
    var requires: PredicateSpec<RouteRequest> { base.requires }
    var ensures: PredicateSpec<(RouteRequest, RouteChoice)> { base.ensures }
    var preconditionFailure: RouteViolation { base.preconditionFailure }
    var postconditionFailure: RouteViolation { base.postconditionFailure }
}

@SpecObject(RouteSpec.selection, contract: BoundRules.self)
struct ContractSelector {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        return .noPath
    }
}
