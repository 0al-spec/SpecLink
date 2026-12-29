
private struct OtherTemplates: TemplateReading {
    func load(for service: Service) -> Template {
        Template(substitute: .standard, override: service)
    }
}
