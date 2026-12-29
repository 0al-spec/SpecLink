#if NO_READER
func probe() { _ = Binding(.init()) }
#elseif WRONG_READER
func probe() { _ = Binding(.init(templates: 0)) }
#elseif FOREIGN
func probe(_ deps: Binding.Dependencies) { _ = deps.transport }
#elseif WRITE
func probe(_ deps: Binding.Dependencies) { deps.templates.write() }
#elseif LEAK
func probe(_ selection: DispatchSpec.SelectionDependencies) { _ = selection.templates }
#elseif INPUT
func probe(_ job: PrintJob) { _ = job.templates }
#endif
