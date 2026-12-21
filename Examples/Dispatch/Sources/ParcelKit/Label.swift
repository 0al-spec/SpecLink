import SpecLink

public enum Service: UInt32, Sendable {
    case standard = 1, express = 2
}

public struct PrintJob: Sendable {
    public let service: Service
    let templateOverride: Service?
}

public enum Mark: UInt32, Sendable {
    case standard = 10, express = 20
}

@Implements(DispatchSpec.selection)
public func chooseService(priority: Bool) -> Service {
    priority ? .express : .standard
}

public func renderLabel(_ job: PrintJob) -> Mark {
    printMark(for: job.templateOverride ?? job.service)
}

public func printMark(for service: Service) -> Mark {
    service == .express ? .express : .standard
}

/// The fault is in the binding. The template can mask it at the return boundary.
public func label(priority: Bool, substitute: Bool,
                  recording: DecisionRecording<Service, PrintJob, Mark>? = nil) -> Mark {
    DecisionFlow.observe(recording,
        decide: { chooseService(priority: priority) },
        bind: { chosen in
            if substitute { return PrintJob(service: .standard, templateOverride: .express) }
            return PrintJob(service: chosen, templateOverride: nil)
        },
        consume: renderLabel)
}
