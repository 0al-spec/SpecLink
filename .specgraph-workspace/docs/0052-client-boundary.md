# Separate the client rule from the SDK comparison

On 2027-01-02 the product rule and the SDK comparison became separate requirements.

- Player defines [PLAYER-SPEC-0001](https://github.com/0al-spec/Player/blob/de5f9b3ae86dec1da7fc6cd1294e801280f0d125/.specgraph-workspace/specs/nodes/PLAYER-SPEC-0001.yaml), including
  the expected position, first displayed frame and tolerance.
- [SpecLink 0052](../specs/nodes/SPECLINK-SPEC-0052.yaml) stays `outlined`.
  It requires separate transfer and outcome checks across two builds, scoped
  observations, inventory, rollback and replay. The client supplies the criterion.

[Proposal 0012](proposals/0012-player-resume.md) and its adoption record refer to
[historical 0052](https://github.com/0al-spec/SpecLink/blob/3279a9a0637d50f0dbb1f3e3d24fe4b4ce3cfba8/.specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml).
Its node SHA-256 is `2368547b39286ebc76192e7eb1b3f82c74358ac145f50e72316cf6b8918033bb`.
The playback examples in [0057](../specs/nodes/SPECLINK-SPEC-0057.yaml),
[0059](../specs/nodes/SPECLINK-SPEC-0059.yaml),
[0060](../specs/nodes/SPECLINK-SPEC-0060.yaml) and
[0061](../specs/nodes/SPECLINK-SPEC-0061.yaml) use this historical revision.
In particular, “the adopted rule in 0052” in 0057 refers to its first-frame criterion.
Keep each historical claim at its recorded draft or adopted address.

For a new claim pin the owning repository, its own immutable revision, node ID,
node digest and criterion pointer together. Never combine the Player address with
the old SpecLink revision. Neither matching text nor a reused node ID transfers
evidence, scenario claims or admission to either current specification.
