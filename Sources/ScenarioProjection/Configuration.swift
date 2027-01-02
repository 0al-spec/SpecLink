import CatalogModel
import Foundation

/// All paths are relative to the package unless the client explicitly selects a containing workspace.
struct Configuration: Decodable {
    struct Node: Decodable { let path, digest, id, status, gate: String }
    struct Passport: Decodable { let path, digest, id, binding, criterion, element: String }
    struct Row: Decodable { let id, member, acceptance: String }
    struct Outcome: Decodable {
        let map, mapDigest, plan, bindings, contracts, profile, criterionPointer, keyPrefix: String
        let host, member, shape, owner, device, probe: String
        let command: String?
    }
    let schemaVersion: Int
    let namespace: String
    let module: String?
    let declaration: Declaration
    let node: Node
    let passport: Passport
    let scenarios: [Row]?
    let outcome: Outcome?
    let workspaceDepth: Int?

    var files: [String] {
        var list = [node.path, passport.path, declaration.path]
        if let outcome { list += [outcome.map, outcome.plan, outcome.bindings, outcome.contracts] }
        return list
    }

    static func load(_ data: Data) throws -> Self {
        let config = try checkedDecode(Self.self, from: data)
        try require(config.schemaVersion == 1 && (config.scenarios == nil) != (config.outcome == nil),
                    "expected one scenario source for schema version 1")
        try require(swiftType(config.namespace) && config.module.map(swiftType) != false,
                    "invalid Swift namespace or module")
        try require((0...8).contains(config.workspaceDepth ?? 0), "invalid workspace depth")
        try require(Set(config.files).count == config.files.count, "repeated scenario source path")
        return config
    }
}

public extension Projection {
    /// Resolve the same files as the build tool. A client can inspect the resulting provenance.
    static func inputs(configuration: URL) throws -> [URL] {
        try urls(for: Configuration.load(readFile(configuration)), at: configuration)
    }

    private static func urls(for config: Configuration, at configuration: URL) throws -> [URL] {
        var root = configuration.standardizedFileURL.deletingLastPathComponent()
        if let depth = config.workspaceDepth {
            try require(config.outcome != nil && depth > 0, "workspace traversal requires an external outcome adapter")
            for _ in 0..<depth {
                try require(!FileManager.default.fileExists(atPath: root.appendingPathComponent(".git").path),
                            "cannot leave the repository")
                root.deleteLastPathComponent()
            }
            try validatePath(root.appendingPathComponent(".specgraph-workspace/specgraph.project.yaml"))
        }
        let files = try config.files.map { path in
            try require(!path.contains("\\") && !path.contains("\0") &&
                        !path.split(separator: "/", omittingEmptySubsequences: false).contains {
                            $0.isEmpty || $0 == "." || $0 == ".."
                        }, "invalid relative scenario input: \(path)")
            let url = root.appendingPathComponent(path)
            try validatePath(url)
            return url
        }
        try require(Set(files).count == files.count && !files.contains(configuration.standardizedFileURL),
                    "duplicate path or self-referencing scenario input")
        return [configuration] + files
    }

    static func read(configuration: URL) throws -> Projection {
        try snapshot(configuration: configuration).projection
    }

    static func snapshot(configuration: URL) throws -> (projection: Projection, inputs: [URL: String]) {
        let raw = try readFile(configuration)
        if let planned = ProcessInfo.processInfo.environment["SPECLINK_SCENARIO_INPUT"] {
            try require(planned == raw.base64EncodedString(), "scenario inputs changed after planning")
        }
        let config = try Configuration.load(raw)
        let files = try urls(for: config, at: configuration)
        let contents = try files.dropFirst().map(readFile)
        let catalog = try build(config: config, data: contents)
        let pins = Dictionary(uniqueKeysWithValues: zip(files, ([raw] + contents).map(digest)))
        return (catalog, pins)
    }

    /// Compatibility entry for a consumer which supplies explicit, possibly mutated inputs.
    static func explicit(configuration: URL, inputs: [Data], declaration: Data) throws -> Projection {
        let config = try Configuration.load(readFile(configuration))
        try require(config.outcome != nil && inputs.count == 6, "expected six scenario inputs")
        return try build(config: config, data: [inputs[1], inputs[2], declaration, inputs[0], inputs[3], inputs[4], inputs[5]])
    }
}

func validatePath(_ url: URL) throws {
    let file = url.standardizedFileURL
    try require(file.resolvingSymlinksInPath().path == file.path, "unexpected symbolic link: \(file.path)")
    try require(try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
                "not a regular scenario input: \(file.path)")
}

/// Decode a projection input only after rejecting duplicate JSON members at every depth.
public func checkedDecode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    try CheckedJSON.decode(type, from: data)
}

public func readFile(_ url: URL) throws -> Data {
    try validatePath(url)
    return try Data(contentsOf: url)
}
