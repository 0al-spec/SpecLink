# M3 and M4 lifecycle · 2026-12-26

The project owner approved the three [M3 criteria](../../specs/nodes/SPECLINK-SPEC-0027.yaml)
and the two [M4 criteria](../../specs/nodes/SPECLINK-SPEC-0028.yaml) for these synchronous Route pilots.
The decisions cover the declared behaviors. The local reports remain
`provider_reported` with admission `not_evaluated`.

## What the checks established

Pointers below are zero-based. The [M3 replay](../../../Examples/RouteObservation/README.md)
compares the explicit and generated paths. The [M4 replay](../../../Examples/RouteEffects/README.md)
compares the endpoint observer with separate test counters.

| Node and pointer | Observation |
| --- | --- |
| 0027 `/acceptance/0` | Both paths detected `valley` at consumer input while the decision and return were `coast`. Changing only the return moved the mismatch to output. |
| 0027 `/acceptance/1` | Removing event 2 left events 1 and 3. Both reports flagged a missing input. A matching return cannot supply that observation. |
| 0027 `/acceptance/2` | With recording off, each path still delivered `valley` and returned `coast`. Both logged zero projections and zero samples to the console. |
| 0028 `/acceptance/0` | The compiler rejected the absent writer and the read-only port write. The direct consumer case counted one global write by selector entry. Moving it to the adapter kept the final count at one but failed the entry check. The hidden case wrote to a different store. |
| 0028 `/acceptance/1` | All six routes agreed. Only the persistent change was detected. Two intervening writes left equal endpoints. Missing observations remained uncovered. |

The entry count distinguishes these two controlled cases. It cannot identify
an arbitrary caller. The endpoint comparison cannot certify the absence of writes.

## Four explicit gate decisions

The starting workspace came from [SpecLink 18554fe](https://github.com/0al-spec/SpecLink/tree/18554fe26fb80d9ff2cc8e07a580036a505ccd75/.specgraph-workspace).
[Supervisor 13db85f5](https://github.com/0al-spec/SpecGraph/blob/13db85f5b6af7a7e9d4f07622473b97f4258a2c0/tools/supervisor.py)
ran on an isolated Git copy. Each candidate changed only the selected node's
evidence text. Each run stopped at `review_pending` without validation errors.
The operator applied the owner's decision with `--resolve-gate` and
`--decision approve` for each step. The portable YAML retains `gate_state: none`
and omits local runtime metadata. The criteria and scenarios stayed unchanged.

| Node | Transition | Supervisor run | Maturity | Portable YAML SHA-256 |
| --- | --- | --- | --- | --- |
| 0027 | `specified` → `linked` | `20261226T142405Z-SPECLINK-SPEC-0027-ac71c746` | 0.2 | `9ec534425c49f10f111c6d5a5c907e09b357dd4d0f6fc93f8fd89c40685874fb` |
| 0027 | `linked` → `reviewed` | `20261226T142414Z-SPECLINK-SPEC-0027-a28947fe` | 0.4 | `ee829b79c631f9be98936e5b35399cfd3478e39bc0a23ce9d6a3a7e5c745d716` |
| 0028 | `specified` → `linked` | `20261226T142421Z-SPECLINK-SPEC-0028-4465a64e` | 0.4 | `d76cc788da8e5402daf37cf75864e4fe13d5448e78ebc68c22c0da2e3c75949d` |
| 0028 | `linked` → `reviewed` | `20261226T142424Z-SPECLINK-SPEC-0028-16915357` | 0.6 | `711e550e9eac6832cf215458e5a9adfa3eba1468a965cc292d2eead716a4468a` |

## Limits of the review

All four runs recorded the optional ontology semantic gate as `unavailable`.
The isolated workspace had no saved semantic gate report. Supervisor continued
under its `soft_review_evidence` policy. These decisions record the owner's
review of the pilot criteria without any claim of ontology validation.

## Replay after the status change

The reviewed M4 node has a new byte digest. The previous pin rejected it.
After rechecking both criterion addresses and updating the pin in
[check-effects.py](../../../Tools/check-effects.py), the runner rejected the
old specified bytes and a trailing-newline mutation. The full run passed
90 tests without skips, including the saved Supervisor replay. The six M4
observations matched their witnesses by operation ID. The local effects report
had SHA-256 `c199f1f3f1ad5bdef8e0416e6178e9d75d99065bf01838ee0f6b13e42c70878a`.
The filtered run executed one test and produced no effects report.
