import SpecificationCore
import SpecLink

enum Service: UInt32, Sendable { case standard = 1, express = 2 }
enum Mark: UInt32, Sendable { case standard = 10, express = 20 }

struct ParcelOrder: Sendable {
    let priority: Bool
    let pieces: Int
}

@Implements(DispatchSpec.selection)
func chooseService(_ order: ParcelOrder) -> Service {
    let priority = PredicateSpec<ParcelOrder> { $0.priority }
    return priority.isSatisfiedBy(order) ? .express : .standard
}

struct PrintJob: Sendable {
    let storage: Service
    var service: Service {
        RendererEntry.projected()
        return storage
    }
    let template: Template
}

enum Template {
    case selected, substitute(Service, printing: Service), override(Service)

    func prepare(_ choice: Service) -> PrintJob {
        switch self {
        case .substitute(let service, _): PrintJob(storage: service, template: self)
        default: PrintJob(storage: choice, template: self)
        }
    }

    func display(_ input: Service) -> Service {
        switch self {
        case .selected: input
        case .substitute(_, let mark), .override(let mark): mark
        }
    }
}

protocol TemplateReading: Sendable {
    func load(for service: Service) throws -> Template
}

func loadTemplate(_ service: Service, using reader: any TemplateReading) throws -> Template {
    try reader.load(for: service)
}

@SpecObject(DispatchSpec.binding)
struct Binding: Sendable {
    func callAsFunction(_ chosen: Service) throws -> PrintJob {
        let template = try loadTemplate(chosen, using: deps.templates)
        return template.prepare(chosen)
    }
}

func renderLabel(_ job: PrintJob) -> Service {
    RendererEntry.received(job.storage)
    return job.template.display(job.storage)
}

func printMark(_ service: Service) -> Mark {
    service == .express ? .express : .standard
}
