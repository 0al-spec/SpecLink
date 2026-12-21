# Defect · A missing terminal record hid a contradictory publication

[Review](review.md) · [Draft 0009](../../drafts/SPECLINK-SPEC-0009.yaml) · [Supervisor proposal](../../proposals/0004-supervisor-prompt-use.md)

Reported against [d09dbc1](https://github.com/0al-spec/SpecLink/tree/d09dbc1ac258ddf2006768b0553f61950e1bf510).
The affected criteria are `SPECLINK-SPEC-0009#/acceptance/2` (preserve a
contradiction alongside a gap) and `/acceptance/4` (positive refusal evidence).
The product workspace still treats this specification as a candidate.

## Reproduce

Use the [Supervisor replay](core-2.md#use-an-existing-supervisor-capture)
with the receipt task and the `tied` operation. Work on a copy outside the
sealed capture. Change only `observation.attributes.stdout_bytes` in the
third event to the string `5`. The retained stdout is longer. Supply an
absent path for `terminal.json`. Keep the original question, state, event
links, task and stdout.

The CLI returned 2 with only `missing_file` for `terminal.json`. It also lost
a mismatch against the request when only the publication's `state_sha256`
changed. The missing terminal record prevented the reader from comparing
bytes still available to it and discarded a comparison it had already made.

A reviewer needs both findings in the same operation. An observed refusal
requires a retained terminal, a linked publication and a retained empty
output. An absent file never proves zero bytes.

## Resolution and scope

[PromptRelease](../../../../Sources/SpecEvidence/PromptRelease.swift)
reports a missing file independently of the checks it can still perform.
[SupervisorProfile](../../../../Sources/SpecEvidence/SupervisorProfile.swift)
also compares a linked, explicitly emitted document to the requested task
when the terminal is absent. In the captured `wrong_goal` operation the byte
count and digest both agree with the event. Only comparing the document to
the independently retained goal exposes the substitution. This exercises
[draft 0010](../../drafts/SPECLINK-SPEC-0010.yaml), `/acceptance/3`.

With a lost terminal, the doctored count and the substituted goal now each
return 1. Their reports retain both `missing_file` and `mismatch`. A refusal
that declares nonzero output can contradict itself even if both files are
lost. Only actual retained bytes can demonstrate a leak. A broken link
withholds comparisons beyond the broken boundary.

## Verification

The [regression tests](../../../../Tests/SpecLinkTests/SupervisorPromptTests.swift)
run on synthetic calls in the ordinary suite. Set `SPECLINK_PROMPT_RUN` to
the sealed observations directory to replay the original captures as well.

For the additional CLI comparison on macOS, keep the same eight captured
operations, original task for each request, and event order. Run each with
both side files, without the terminal, without stdout and without either.
For `tied` and `change_during_render` repeat those four combinations on
four separate publication edits per operation.

- Set `state_sha256` to 64 zeroes.
- Set `stdout_bytes` to `5`.
- Set `stdout_sha256` to 64 ones.
- Change both the state digest and `render_event_id` to break the link.

Of 64 comparisons, 52 kept their status and finding lists. Eleven went from
`missing_evidence` to `inconsistent`. The substituted node with no terminal
already contradicted the consumer binding and gained the document findings.
All 12 differences involved a missing terminal. No missing-file case yielded
`stale` or `consistent`. All 49 sealed files kept their original digests.

This is a correction to the local SpecLink reader. The controlled faults
were inputs to the experiment. They do not establish a defect in SpecGraph,
a production incident or an admission decision.
