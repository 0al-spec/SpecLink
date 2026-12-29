
struct OtherTemplates: TemplateReading {
    func load(for service: Service) -> Template {
        Template(substitute: nil, override: nil)
    }
}
