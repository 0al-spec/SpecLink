# Core 6 · Can another Swift package explain a masked error?

[Draft 0015](../../drafts/SPECLINK-SPEC-0015.yaml) · [Current client](../../../../Examples/Dispatch/README.md) · [Original trial](https://github.com/0al-spec/SpecLink/tree/1552aabf4b39ec9350f14b026e80b8b79b29b220/Examples/Dispatch) · [Proposed exit test](../../proposals/0007-core-mvp.md)

**Original Host trial, 2026-12-21.** A priority parcel should use express delivery.
The choice was correct. A faulty binding sent standard delivery to the
renderer. A template override still printed EXPRESS. A test of the mark
passed. The observed-use report located the discrepancy in the argument
to the renderer, before its return.

## Observed behavior

| Operation | Chosen | Received | Mark, recording off and on | Findings |
| --- | --- | --- | --- | --- |
| `9BFACA90-86EF-4C8F-9FD9-F61153E184B6` | express | express | EXPRESS | `consistent` at all three boundaries |
| `8C9C9D3F-35BF-4510-A639-0224F7847583` | express | standard | EXPRESS | `inconsistent`, `consumer_input` sequence 2, expected express |
| `B05BBF86-04AA-4E93-B149-4B22422A4A7F` | express | unobserved | EXPRESS | `missing_evidence`, `missing_event` at sequence 2 |

In the last operation the recorder declined the input during the call.
The client counted one drop. Events 1 and 3 remained. The verifier listed
only the decision as a match. The caller could see the mark but its link
to the chosen service could no longer be established.

All questions were recorded before launch. The local FeaturePassport
`fp.demo.parcel-label@0.1.0` selects `priority-service` through
`service-binding`. The client-owned `parcel_label_v1` comparison uses the
returned uppercase mark. The application, domain names and comparison
live in the client package. The trial used a standalone copy outside the
SDK and outside the authoring repository. It required no SpecGraph service,
collector or changes to the shared verifier.

The independent Swift Testing attempts used `ParcelChecks.printsExpress()`.
It checked both template paths. The full run yielded `passed`. Filtering
to `standardOrder` yielded `no_result` for the bound test. Neither result
decides the runtime claim.

## Frozen inputs and retained record

Apple Swift 6.4, arm64 macOS 27.0. These SHA-256 values identify one
specific capture. Rebuilding tools or making a new observation changes
digests. The [original source lock](https://github.com/0al-spec/SpecLink/blob/1552aabf4b39ec9350f14b026e80b8b79b29b220/Examples/Dispatch/source-lock.json)
pins the package manifest, SDK selection and all four Swift files. Each
was also compared with the Git object at the client source revision.

| Item | Revision or SHA-256 |
| --- | --- |
| SDK and Host source | [172e014b939be4cc33b0e90d8e147ce049f556af](https://github.com/0al-spec/SpecLink/commit/172e014b939be4cc33b0e90d8e147ce049f556af) |
| Client source before catalog generation | [c7dbf9963e1375dd51097de86a30781e38449832](https://github.com/0al-spec/SpecLink/commit/c7dbf9963e1375dd51097de86a30781e38449832) |
| Client Package.resolved | `22dc4023844255c6492b27b02e82c561e5d931df1366f06c9ea53e6bd655ac90` |
| spec-catalog | `f39b3b6c33db1ad630b72cc0604b2e23cd3c2e1a2c90270fb464d3093c7761e2` |
| spec-index | `b7f9a57746fa78fbb3533126ccf8c98ba2898d1fe641f91c090d9f1e55e748cc` |
| Passport | `766f91a44437b9707877c05519960ff43a1321d7bc3e9045f4598777a48e5c7c` |
| Plan | `7715a5160fbcfb88f38722f019c9a5ee69a7d3ceea2dc3c920d04303aa1ecc9f` |
| Generated catalog | `ecada48f0b75f92c846bd5f64c15ba20f9196dc1585e9b6997095604f4f06301` |
| parcel-run | `1bf3bc1381810813addcbf4cbe95eeae32adb57adc8a3e6464198445923e76c9` |
| parcel-review | `7f8fa8fd1cacdedca0c868ce893e46f0d8cb1ee946c362b7417db220f896a916` |
| Bound report | `83ee822c31f32f17defcac4071c8482e553fcdc9da2b88efccb12c5e9204bcca` |
| Filtered report | `f4c6e9f57646f613e4b7e51eb9e3353ab8cf3cbac0f678e5c7fc0eeec0c2fd82` |
| Manifest covering 41 observation files and 26 reviewer files | `5df0c09ac93fd2501b4f3a8210b996d33f5e48057809097329b9979f5e9e42da` |

The first unconstrained SwiftPM resolution selected different transitive
versions from the host. The checked-in client lock matches the host's pins.
Copying just `parcel-review` also lost SwiftPM resources. The handoff now
includes the schema bundles and verifies them before launching the reviewer.

## Offline handoff and controls

The application and verifier ran with network access denied. A second
directory received copies of the sealed observations and trusted reviewer
kit. All three reports matched byte for byte in fresh processes. The same
comparison passed with reads of the original client, build directory, SDK
and SpecGraph denied by the macOS sandbox. This exercised the reviewer's
procedure on the same machine. A different operator or second machine has
yet to reproduce that particular handoff.

The [negative controls](../../../../Examples/Dispatch/check-replay.py)
rejected the wrong manifest or executable, a missing or changed schema,
missing journal, plan, request, test XML or filtered report, and a replaced
report even after recalculating its file list. A crossed input failed with
`operation_id mismatch` in the verifier itself. A separately retained
digest and trusted local executable are prerequisites. No build or producer
authentication follows from the manifest.

## Earlier domains on the same SDK

The frozen host passed 68 host tests and 5 Route tests. The
[Route check](core-1.md) reproduced the complete path, no route, a
masked substitution, missing output and mixed contradiction plus gap.
A fresh [Supervisor capture](core-2.md) at SpecGraph
`a7531de82c0fd30160fd0c08c6c3cb76497c21b1` yielded four consistent
operations, two observed stale refusals and two contradictions (wrong
goal and wrong node). Removing stdout from a refusal yielded
`missing_evidence`. The host executable digests stayed unchanged. Two
clean [runtime clients](core-5.md) also resolved this SDK from GitHub
and returned 42 with and without recording, including offline replay.

These are local `provider_reported` observations with `admission: not_evaluated`. The use report leaves source resolution `not_requested`.
SwiftPM membership and source checks ran separately. The boundary ends at
the returned mark. Neither shipment nor delivery was observed. The results
are available for review of the drafts and confer no canonical status.

## Installation through the Developer package

The [current trial](../../../../Examples/Dispatch/README.md) repeats the
same three questions with the [optional package](../../../../Developer/README.md).
Only the application manifest, dependency resolution, installation and
their pins changed. The four authored Swift files are identical to the
original client. The kit's verifier, generator, plugin and runtime sources
are byte-identical to those of the original SDK. The sparse installation
under the client includes no Host, Route or preparation script.

One local run used Git objects already fetched from the upstream repositories.
The [client lock](../../../../Examples/Dispatch/source-lock.json) covers
the client sources and kit revision. The eight SwiftPM pins match the kit.
The bound test passed. The filtered test produced `no_result`. Both
instrumented and plain calls returned EXPRESS in all three cases.

| Operation | Observed input | Result |
| --- | --- | --- |
| `AC943D7F-476C-462F-BC4A-36ADE9EE2C09` | express | `consistent` |
| `25D47236-2DE3-414A-AE53-037F512C9D82` | standard | `inconsistent` at the renderer input |
| `825484E4-C5CF-48F4-848A-71DA46E56349` | No sample | `missing_evidence` at the same input |

| Retained item | Revision or SHA-256 |
| --- | --- |
| Developer kit | `8ec45ec3e92aa66a42f7501e757dbfb0319b1b2a` |
| Runtime revision in the resolved graph | `172e014b939be4cc33b0e90d8e147ce049f556af` |
| Client before regenerating the catalog | `ba409632982884259f05c12df0246035c361ede9` |
| Client Package.resolved | `e039762417060f01b42178896c7442ecbd01e3be0c22c2ccb1ad2c9ae3ffec9b` |
| Catalog | `8b6a84bf86b54750e6e326415c02d0b88be160373e9920d33c70248afda09ef0` |
| Manifest with 41 observation files, tool digests and 26 reviewer files | `494b31818b05d10f90b186811fcda9abd01db047779e7f56a1624742f8feae08` |

A fresh directory with an empty home reproduced all three reports byte
for byte. The Swift verifier was denied network access and reads from the
authoring checkout, original kit, builds and original observation directories.
An explicit read of the original manifest failed under the same policy.
The installation check separately refused a different kit location, edited
SDK source, changed SDK revision and a client dependency substitution.

For a comparison across packages, replay the five Route cases in
[Core 1](core-1.md) and the eight Supervisor operations plus missing stdout
in [Core 2](core-2.md) with each build of `spec-index`. Hold the requests,
tasks, observations and artifact bytes fixed. Both builds gave identical
JSON and exit status in all 14 comparisons. This includes two stale refusals
and the simultaneous contradiction and gap. This remains a local replay
by one operator on macOS. No claim of third-party acceptance follows.

A second installation fetched the SDK and dependencies from their remote
Git URLs into new scratch and cache directories. It produced the same
three outcomes and passed the missing-file, substituted-report, schema
and crossed-operation controls. Its manifest SHA-256 was
`7a908e252461cc74096efd75b2dfa998dc1b25eba0133a9a105d4adf6f3211da`.
The newly built CLI reproduced the 14 retained comparisons as well.
