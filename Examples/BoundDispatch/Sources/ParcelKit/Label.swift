import SpecLink

enum Service: UInt32, Sendable { case standard = 1, express = 2 }
enum Mark: UInt32, Sendable { case standard = 10, express = 20 }

struct PrintJob {
    let actual: Service
    var service: Service {
        Witness.projections.withLock { $0 += 1 }
        return actual
    }
    let templateOverride: Service?
    var displayed: Service { templateOverride ?? actual }
}

struct ParcelOrder: Decodable {
    let priority: Bool
    let pieces: Int
}

// spec-index --emit-flow reads ParcelOrder and Service from this declaration.
// binding.json separately chooses the job member to record and the binding's read port.
@Implements(DispatchSpec.selection)
func chooseService(_ order: ParcelOrder) -> Service {
    // Deliberate choice fault: a priority shipment with two pieces also requires express.
    order.priority && order.pieces == 1 ? .express : .standard
}

struct Template {
    let substitute: Service?
    let override: Service?
}

protocol TemplateReading: Sendable {
    func load(for service: Service) throws -> Template
}

func loadTemplate(_ service: Service, using reader: any TemplateReading) throws -> Template {
    try reader.load(for: service)
}

extension DispatchSpecFlow.Binding {
    func callAsFunction(_ chosen: Service) throws -> PrintJob {
        let template = try loadTemplate(chosen, using: deps.templates)
        return PrintJob(actual: template.substitute ?? chosen, templateOverride: template.override)
    }
}

// Flow consumer input is the first argument here, before the label override.
func renderLabel(_ job: PrintJob) -> Service {
    // Test witness reads independent storage at renderer entry, before applying the override.
    Witness.received.withLock { $0.append(job.actual) }
    return job.displayed
}

// Flow output is the result type here.
func printMark(_ service: Service) -> Mark {
    let result: Mark = service == .express ? .express : .standard
    Witness.writes.withLock { $0 += 1 }
    Witness.label.withLock { $0 = result }
    return result
}
