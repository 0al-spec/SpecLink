# 0001 · One checked catalog for one Swift object

Proposed for [SPECLINK-SPEC-0001](../drafts/SPECLINK-SPEC-0001.yaml). This proposal authorizes no canonical promotion or evidence admission.

A developer marks an object once and selects test obligations by typed names. The product owner needs to distinguish the exact operation, the tests that were run, and the parts that remain unverified.

## Failure being addressed

The original index mapped a small integer back to the currently supplied catalog. Changing workspace, scenario, revision or binding could yield the same report and a matching local passport event. The runtime had no way to detect an event from a different catalog with the same integer.

## Decision proposed

Use an explicit local generation step. Select one implementation element and one passport criterion. Follow their shared binding to a single SpecGraph contract and resolve one probe for this element. Require a matching workspace, node, source digest, review state and scenario. Interpret only the selected provider locator. Require one Swift anchor for the selected element with a canonical repository-relative path. Check the path and syntactic symbol. Carry the declared implementation revision separately from the spec digest. Reject ambiguous or incomplete joins and duplicate JSON members. Preserve the distinction between a passport criterion and a SpecGraph acceptance item. No text matching or assumed one-to-one mapping is involved.

Read the optional capability list only from the selected scenario in this profile. The Swift mapping provides aliases, numeric codes, test obligation names and capability-to-protocol mappings. If the scenario requests no ports, the object receives none. This is a local projection convention and grants no authority over external APIs.

Check the generated snapshot into the consumer project. The SwiftPM build plugin uses the snapshot offline. Carry the exact catalog digest in generated references, observed entries and reports. Recreate the snapshot from the independent sources during verification. Index all authored Swift files of the selected targets listed by SwiftPM. Require each local journal entry to identify the actual declaration by the macro-emitted file, syntactic symbol, line and column and match those coordinates to the unique indexed scope whose path and symbol match the source anchor. Normalize file paths within the repository. Preserve the verified relative coordinates in the report. Match the passport separately from test and admission decisions.

Verify the prepared dependency recipe and installed file trees before the local check. The fixture's CI asserts the expected full and filtered test findings and requires exactly the selected passing test in the filtered attempt. Validate the local xUnit document structure before using test outcomes. Arbitrary filters can produce diagnostic reports independently of these fixture expectations.

## Scope

The shared example uses synthetic inputs. A private workspace can be checked in place using the same command. Missing bindings, missing test results, local observations and trusted receipts have different meanings. This slice covers no production delivery, automatic publishing, or protection against a malicious producer forging every input.
