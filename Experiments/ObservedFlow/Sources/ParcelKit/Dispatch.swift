import SpecLink

// The author chooses an actual read port and a job member before rendering.
struct Binding: Sendable {
    let templates: any TemplateReading
}

let dispatch = #observed(DispatchSpec.self,
    decision: chooseService, bind: Binding.callAsFunction,
    consumer: renderLabel, output: printMark, input: \.service)
