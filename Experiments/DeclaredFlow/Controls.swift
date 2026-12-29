import SpecLink

#if SDK_OWNER
@SpecObject(DispatchSpec.selection)
struct SDKBinding {
    func callAsFunction(_ chosen: Service) throws -> PrintJob {
        let template = try loadTemplate(chosen, using: deps.templates)
        return PrintJob(actual: chosen, templateOverride: template.override)
    }
}
#elseif FOREIGN
extension Binding { func probe() { _ = self.transport } }
#elseif WRITE
extension Binding { func probe() { self.templates.write() } }
#elseif LEAK
func probe(_ selection: DispatchSpec.SelectionDependencies) { _ = selection.templates }
#elseif INPUT
func probe(_ job: PrintJob) { _ = job.templates }
#elseif BAD_OWNER
func probe() { _ = Binding(templates: 0) }
#elseif NONREADER
func probe() { _ = Binding() }
#endif
