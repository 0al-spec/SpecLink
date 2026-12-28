@testable import ParcelKit
import SpecTesting
import Testing

private struct TestTemplates: TemplateReading {
    func load(for service: Service) -> Template { Template(substitute: nil, override: nil) }
}

@Test(.verifies(DispatchSpec.priorityMark))
func printsExpress() throws {
    let flow = try DispatchSpecFlow(.init(templates: TestTemplates()))
    #expect(try flow.observe(.init(priority: true, pieces: 1)) == .express)
}

@Test
func standardOrder() throws {
    let flow = try DispatchSpecFlow(.init(templates: TestTemplates()))
    #expect(try flow.observe(.init(priority: false, pieces: 1)) == .standard)
}
