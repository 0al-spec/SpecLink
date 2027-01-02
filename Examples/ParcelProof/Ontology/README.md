# Parcel label actions

The [draft package](package.yaml) models one synchronous handoff in
[Executable Intent](../../../.specgraph-workspace/docs/proposals/0010-executable-intent.md#check-the-rule-separately-from-the-handoff).
The [passport](../passport.json) requires “Select express for a priority
order, pass express to the renderer and return the EXPRESS mark.”
The actor names below are local to this example.

| Relation | Actor and action | Object in the [Swift example](../Sources/ParcelKit/Label.swift) |
| --- | --- | --- |
| `parcel:chosen` | `ServiceSelector` chooses a service | Result of `chooseService` |
| `parcel:reads` | `JobBinder` reads the template for that service | Template requested through `TemplateReading` |
| `parcel:supplied` | `LabelRenderer` receives a service | Service in the job at entry, before any override |
| `parcel:returned` | `LabelComposer` returns a mark | Result of `printMark` |

The selected and received services share a type. Compare their values
within one call. In [0050's MASK case](../../../.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0050.yaml),
the renderer receives standard despite an express choice and an EXPRESS
mark. Without the input observation the handoff remains unknown.
The mark establishes no physical printing.

Run `ontologyc check package.yaml` here with
[Ontology 0.12.0](https://github.com/0al-spec/Ontology/tree/0.12.0).
This checks the declarations. The application supplies the observations.
