# Adding the developer package to an existing client

[Draft 0011, criterion 2](../../drafts/SPECLINK-SPEC-0011.yaml) · [Runtime installation](core-5.md) · [Install and replay](../../../../Developer/README.md) · [Driver](../../../../Tools/check-developer-install.py)

Can the author of a small rule add a local check later without having to
install the SpecLink development repository? Use the `SPECLINK-MVP-LOCAL`
scenario with the [Lane policy](../../../../Examples/Lane/Sources/LaneKit/Policy.swift).
Keep that file, the executable source and the application's Git runtime
dependency in place. Add the generated binding, developer package and tests.

## Observation on Apple Swift 6.4, arm64 macOS 27

| Step | Result |
| --- | --- |
| Resolve from a new app directory with its runtime lock | One Git dependency at `172e014b939be4cc33b0e90d8e147ce049f556af` and no transitive packages |
| Build and run `Visit` | Pass 7 leads to `priority`. The choice, consumer argument and return are linked |
| Adopt the source kit inside the client and resolve with its expanded lock | Eight Git pins including the original runtime. Both edges in the app resolve to the same checkout. The CLI has its own scratch directory |
| Run through the generated `pass.read` port | `lane=priority linked=3`, identical to the first execution |
| Verify `queue-choice` after both tests | `validPass` passed and `expiredPass` has no binding |
| Select `anotherTest` only | `validPass` has no result and `expiredPass` still has no binding |

The Lane anchors select files under `Examples/Lane` at
`88dd8a12f1e29ee9a29958a8a781ce0966618f81`. The regenerated catalog
SHA-256 is `bc4caf08399d5291da952f3b2f01306e760edc7da18fd139b184c3deafa9247e`.
Each run has its own source snapshot and xUnit digest. Compare the binding,
test identities and findings across runs. A fresh run need not produce
byte-identical XML. Every report leaves admission at `not_evaluated`.

A clean remote fetch and a repeat with local Git objects gave the same
findings. Git transports were disabled after the final resolution. On macOS
the application and the two CLI tools ran with network access denied.
As an additional local control, the already built suite ran again under
an outer network-denying sandbox with `swift test --skip-build`. The
reviewer ingested that new XML under the same restriction. This checks
execution after installation. A cold build still needs the pinned sources.

Separate mutations of the captured SwiftPM graph or expected pin changed
the runtime revision, added a direct dependency, substituted a second path,
duplicated the runtime edge, replaced FeaturePassport and attached a runtime
dependency. The graph check refused all six.

## Packaging decision

An unconditional extra product pulled dependencies into a minimal
resolution. A trait experiment still left the normal SDK build unable to
resolve `SwiftCompilerPlugin`. Mixing a local root and a remote runtime
also produced a conflicting package identity. The source kit therefore
keeps developer targets in a separate package with the same remote
runtime pin as the application. Preserve the two relative symbolic links.
The kit and its compiler plugin require a trusted source revision.

The client directory contains no repository metadata, prepared Host,
patched SpecificationCore, sibling checkout or SpecGraph workspace.
The driver stages a synthetic client for repeatability. A developer can
instead follow the manifest and CLI instructions. This trial does not
establish adoption by an external team or distribute a public SDK.
