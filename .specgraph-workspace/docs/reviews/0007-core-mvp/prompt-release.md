# Prompt release when a file is missing

[Core MVP review](review.md) · [Findings](../../drafts/SPECLINK-SPEC-0009.yaml) · [Profiles](../../drafts/SPECLINK-SPEC-0010.yaml) · [Terminal loss](terminal-loss.md)

A retained empty stdout can corroborate a refusal. A missing stdout can
only establish a gap. A missing terminal still leaves an independently
linked document available for comparison with the requested goal.

## Design

The [profile](../../../../Sources/SpecEvidence/SupervisorProfile.swift)
reads the terminal first and validates its digest before asking for stdout.
The first experiment kept the optional public readers. The
[public API trial](#public-api-trial) subsequently replaced them with
`EvidenceFile`. Read and decoding errors still propagate.

[PromptRelease](../../../../Sources/SpecEvidence/PromptRelease.swift)
defines what a terminal can establish. RecordedTerminal checks the state
transition, exit and publication. MissingTerminal reports the gap and still
checks an explicitly emitted document. It has no authority to confirm a
refusal. PromptOutput defines what can be checked about the bytes.
RetainedOutput can demonstrate leaked bytes. MissingOutput records a gap
and can still check a refusal's declared length and digest against the
promise of silence. It supplies no document.

The shared journal owns missing events and broken links. No document is
interpreted through a broken link. The profile preserves independently
established contradictions alongside missing files.

## Replay on 2026-12-21

Compared with SpecLink `58a580b65094d69afd3c777987a4db1ed05eaa90`.
Both Host builds used the same retained inputs and SwiftPM resources on
arm64 macOS. Each verifier ran in a separate process with network access
denied. The original baseline also matched the standalone developer tool.
All 132 JSON outputs matched byte for byte, including finding order and
artifact identities. Exit codes and stderr matched too.

| Cases | Retained inputs or control | Expected status |
| ---: | --- | --- |
| 64 | All subsets of six Route events for an absent route | One consistent, 63 missing evidence |
| 32 | All subsets of three events, terminal and stdout for a released prompt | One consistent, 31 missing evidence |
| 32 | Same subsets for a changed goal during rendering | One stale, 31 missing evidence |
| 1 | Original prompt supplied alongside the refusal | Inconsistent at stdout |
| 1 | New run with the revised goal | Consistent |
| 2 | Exchange the expected goals while preserving both recorded outputs | Inconsistent at document.goal |

Only 68 cases exercise Supervisor. Route is an independent control. The
[synthetic test](../../../../Tests/SpecLinkTests/RefusalTests.swift) repeats
the 64 Supervisor subsets in ordinary CI without the private capture.
Run `sh Tools/check.sh --expect-fixture full` after dependency preparation.
For a separate local capture see the [replay procedure](core-2.md).
The reports remain provider-reported and admission stays unevaluated.

## Cost of the change

| Production scope | Before | After |
| --- | ---: | ---: |
| PromptRelease.swift, nonblank lines excluding comment lines | 50 | 96 |
| PromptRelease.swift, peak function complexity | 9 | 2 |
| Both files, nonblank lines excluding comment lines | 141 | 189 |
| Both files, peak function complexity | 9 | 4 |
| Both files, explicit if and guard statements | 17 | 13 |
| Both files, ternary expressions | 6 | 2 |

Both files means PromptRelease.swift and SupervisorProfile.swift. Measure
each revision with SwiftLint 0.63.3, only `cyclomatic_complexity` enabled,
warning threshold 0, cache disabled. Count nonblank source lines after
excluding lines beginning with `//` after trimming whitespace. Count
`if` and `guard` keywords and spaced ternary question marks separately.
The first profile used two nil-coalescing expressions to adapt the file
readers. The object design reduces branching within individual methods
at the cost of more declarations and dispatch. This experiment makes no
claim about execution speed or general applicability to every optional.

## Public API trial

The new [EvidenceFile](../../../../Sources/SpecEvidence/EvidenceFile.swift)
gives each retained or missing file responsibility for its contribution
to the report. One snapshot supplies both the comparison and artifact identity.
The verifier chooses the role. [Migration instructions](../../../../Developer/README.md#read-supervisor-evidence)
cover the source-breaking change to the two reader closures.

Compared with `2c6a4b3`, all 132 retained CLI reports, stderr and exit
codes matched. A separate [SwiftPM executable](../../../../Examples/Lane/Adoption/PromptReader.swift)
built outside the repository with the installed developer package reproduced
the same 68 Supervisor reports byte for byte on arm64 macOS with network
access denied. The 64 Route controls only ran through the CLI. The client
returns success for a produced report regardless of verdict. It reports
read errors separately. The fixture author and operator were the same.

The [installation trial](../../../../Tools/check-developer-install.py)
generates a synthetic refusal and exercises retained empty output, lost
output, substituted bytes and an unreadable directory. The client depends
only on the public `SpecEvidence` product. The synthetic trial needs no
private capture and leaves admission unevaluated.
