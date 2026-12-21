# Core 5 · Install a runtime by Git revision

[Draft 0014](../../drafts/SPECLINK-SPEC-0014.yaml) · [Client](../../../../Examples/RuntimeClient/Run.swift) · [Installer check](../../../../Tools/check-runtime-install.py) · [Initial failed control](replay.md#try-an-independent-swiftpm-client)

## Reproduce

The development revision below is the first tested split. Use a full Git
revision when selecting the dependency. The example below has no local path
dependency or preparation step.

```swift
// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "RuntimeClient",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/0al-spec/SpecLink.git",
                 revision: "bf648a219b33dbe89167cfb8aa6008531cfc94bc")
    ],
    targets: [
        .executableTarget(name: "RuntimeClient", dependencies: [
            .product(name: "SpecLinkRuntime", package: "SpecLink")
        ])
    ]
)
```

Import `SpecLinkRuntime` in the application. From a checkout of this change,
the following command creates two clients and checks the dependency graph.
The destination must be new. A trusted Git revision selects executable code.

```sh
pin=bf648a219b33dbe89167cfb8aa6008531cfc94bc
python3 Tools/check-runtime-install.py "$pin" "$work/github"
```

Use `--swift /path/to/swift` to select the toolchain. CI uses `--local`
with its own checked-out revision and an independent bare Git repository.
It runs this before preparing the host. This mode exercises Git resolution
without requiring the proposed revision to be available on the public remote.

## Results on Apple Swift 6.4, arm64 macOS 27.0

Each client started with independent empty SwiftPM, Clang and module cache
directories, scratch space and home. Each fetched the revision from GitHub
over HTTPS. The root manifest had one library, one target and no dependencies.
The client's resolved graph had exactly one dependency, `speclink`, with
no transitive packages. Neither client ran a patch, plugin or setup script.

| Run in each client | Recording off | Recording on | Recorded path |
| --- | --- | --- | --- |
| Initial build and execution | 42 | 42 | Decision 20 → argument 21 → return 42 |
| Recompile client with Git transports disabled, run with network denied | 42 | 42 | Same three linked points |

The check retains the actual resolution graph, lock file, manifest dump,
toolchain string and logs under `one` and `two`. It writes `report.json` only
after both attempts agree. On macOS the executable replay uses a network
sandbox. Recompilation uses locked versions with Git transports disabled.
The script reports the sandbox status separately on other platforms.

## Development and release boundary

The [host](../../../../Host/Package.swift) resolves the same runtime from
the repository root and re-exports its types to existing macro clients.
Its optional SwiftSyntax, SpecificationCore, FeaturePassport, schema,
generator and test tooling still require a prepared checkout. Run
`sh Tools/prepare.sh` from the root and use `--package-path Host` for
development commands. Keep the repository's relative symbolic links intact.
Source and catalog coordinates are still relative to the repository root.
The client profile continues to reject a package description from a sibling
directory or a substituted source tree.

A Git clone still includes the development sources. The package split limits
resolution and compilation. It makes no claim about binary distribution,
sealed source, app size, iOS device behavior or WASI compatibility. The
repository carries an [Apache 2.0 license](../../../../LICENSE). Review the
[host dependency notices](../../../../THIRD-PARTY-NOTICES.md), the
toolchain-specific macro re-export and the platform support matrix before
a release. No tag or public SDK name was chosen.
