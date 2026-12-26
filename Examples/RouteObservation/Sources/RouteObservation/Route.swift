enum Route: UInt32 {
    case coast = 1, valley = 2

    var text: String { self == .coast ? "coast" : "valley" }
}

struct FlowRequest {
    let selected: Route
}

typealias FlowDecision = Route

struct FlowInput {
    let route: Route
    let respond: (Route) -> Route
}

struct FlowOutput {
    let route: Route
}

func chooseRoute(_ request: FlowRequest) -> Route {
    request.selected
}

func receiveRoute(_ argument: FlowInput) -> Route {
    return argument.respond(argument.route)
}

func renderRoute(_ value: Route) -> FlowOutput {
    FlowOutput(route: value)
}
