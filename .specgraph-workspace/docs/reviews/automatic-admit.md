# What did the ordinary Admit call check?

A [separate SwiftPM client](../../../Experiments/OutcomeGeneration/Consumer/Sources/Consumer/Client.swift)
ran against `Admission` at `30c86516c7031ae148282e2acccfc7bc5d698b19`
on macOS with Swift 6.4 and the default SwiftBuild backend. The
[experiment](../../../Experiments/OutcomeGeneration/README.md#run-from-the-repository-root)
ran twice with `--live` (once in a fresh clone) and once with `--local`.

For [proposal 0013](../proposals/0013-automatic-admit.md) and
[draft 0053](../drafts/0013/SPECLINK-SPEC-0053.yaml), the client exercised
11 runtime scenarios. `ACCESS` checked the public interface separately.
In each run, 12 calls returned reports with distinct scopes and operations.
Five more threw the expected errors. Each report recorded one entry and one
command, except the disabled gate, which recorded one entry and no command.

| Draft pointer | Scenarios | Observation |
| --- | --- | --- |
| `/acceptance/0` | CALL, ACCESS | `let report = try Admit(request)` returned `.met` and `.sent(true)` at 99. An ordinary import exposed no raw command. |
| `/acceptance/1` | REPEAT, PROVIDER | Two calls on one locally injected jammed gate had separate readings. The default gate still opened for the same request. |
| `/acceptance/2` | JAM, RELOCK, EARLY | A later opening could not repair a blocked first response. Opening after expiry gave `.violated(.openedAfterExpiry)` despite relocking. At 99 with expiry 100, the controller received the incorrect denial and replied `true`. The closed latch yielded `.violated(.blocked)`. |
| `/acceptance/3` | LOSS, OFF, INVALID | A later opening alone left `.unknown`. Disablement gave `.unavailable` and `.notSent`. Foreign first and later readings, duplicate first, reversed order and readings while disabled threw the expected errors. |
| `/acceptance/4` | TRANSFER, REPLY | At expiry the interlock stayed closed despite deny → admit. The effect was `.met` and transfer `.changed`. Separately, a valid opening with `.sent(false)` remained `.met`. |

## Could a new entry bypass the check?

The [public client checks](../../../Experiments/OutcomeGeneration/public_client.py)
first type-checked the working client with `swiftc`. With the same flags,
ten negative fixtures each produced the expected diagnostic. The extracted
public symbol graph matched four entries after filtering types, cases and
data properties. They were `Admit`, `AdmitAction.init(_:)`,
`TicketRequest.init(presentedAt:)` and `AdmitAction.callAsFunction(_:)`.

Before measurement, two variants were built in turn in one temporary
copy using the native SwiftPM backend. One added `scanBadge(_:)`, the
other `callAsFunction(_ presentedAt: Int)`. Each added a public path that
could issue a command without checking the outcome. The client and all
ten negative checks still passed for each variant. The graph rejected
both additions, catching the overload by counting duplicate paths.
Restoring the source restored the four entries. Neither addition appears
in the measured commit.

## Repeatability

The three runs agreed on source digests, controls and consumer results
apart from the executable digest. All six copies of `Outcome.generated.swift`
shared SHA-256 `7f316c9c5bb7568ede38400aad7acaff784cdf2299554f44e65b4725abcd34b5`.
Each run covered 16 gate cases, four numeric video limits and seven typed
video sequences. It rejected 55 invalid catalogs, eight synthetic journals
and a stale client.

In each live run, 19 of 20 player launches reached `play` and 18 had an
observed first frame. Twelve met the target, five missed the position
and one showed the wrong video. One was unavailable and one unknown.
All 130 run, activation, session, attempt and operation IDs were distinct.
Normalized rows matched [V4](spec-object-outcome.md#v4-repeatability) byte for byte.
For each live run, offline replay returned identical findings and the
controls rejected 35 archive substitutions. All 103 distinct input files matched the commit.

These `provider_reported` findings cover a local model and ordinary imports.
They establish neither physical gate behavior nor full `ticket-expiry`
coverage. The experiment makes no product SDK guarantee and cannot prevent
deliberate falsification inside the implementation. Admission stays
`not_evaluated`.
