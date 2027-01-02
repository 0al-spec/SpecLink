import Foundation
import SpecLink

enum ReadError: Error { case refused }

struct LocalTemplates: TemplateReading {
    func load(for service: Service) -> Template { .selected }
}

struct RemoteTemplates: TemplateReading {
    enum State { case current, alteredJob, alteredReturn, unavailable }
    let state: State
    func load(for service: Service) throws -> Template {
        switch state {
        case .current: .selected
        case .alteredJob: .substitute(.standard, printing: service)
        case .alteredReturn: .override(.standard)
        case .unavailable: throw ReadError.refused
        }
    }
}

/// Independent application tap. It sees storage at renderer entry, never the projected member.
enum RendererEntry {
    @TaskLocal static var projected: @Sendable () -> Void = {}
    @TaskLocal static var received: @Sendable (Service) -> Void = { _ in }
}

// Application composition. The parity check builds this root twice with one selected provider.
func selectedTemplates() -> any TemplateReading {
    LocalTemplates()
}

func dispatch(_ request: ParcelOrder, templates: any TemplateReading,
              recording: DispatchSpecFlow.Recording = .disabled) throws -> Mark {
    let printer = try DispatchSpecFlow(.init(templates: templates))
    return try printer.observe(request, recording: recording)
}
