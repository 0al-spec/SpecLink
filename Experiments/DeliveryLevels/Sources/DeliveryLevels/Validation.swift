import Foundation

private func require(_ condition: Bool, _ reason: String) throws {
    guard condition else { throw DeliveryError(reason) }
}

private func gitRevision(_ text: String) -> Bool {
    text.utf8.count == 40 && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
}

private func artifact(_ text: String) -> Bool {
    let bytes = text.dropFirst("sha256:".count).utf8
    return text.hasPrefix("sha256:") && bytes.count == 64 &&
        bytes.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
}

extension Projection {
    /// History is oldest first. Check scope before computing any findings, even
    /// for a disabled feature or an exposure excluded by the selected policy.
    func validatedActivations() throws -> [(Activation, Build)] {
        guard let initial = activations.first?.scope, UUID(uuidString: initial.rollout) != nil else {
            throw DeliveryError("expected a selected rollout")
        }
        let flags = ["A": ["-c", "release"], "B": ["-c", "release", "-Xswiftc", "-DREGRESS_START"]]
        var artifacts = Set<String>(), configurations = Set<String>()
        for entry in builds {
            try require(flags[entry.configuration] == entry.flags, "build \(entry.configuration): wrong compiler flags")
            try require(entry.source == initial.source && gitRevision(entry.source) && artifact(entry.build) &&
                        artifacts.insert(entry.build).inserted && configurations.insert(entry.configuration).inserted,
                        "expected distinct pinned builds and configurations")
        }
        var ids = Set<UUID>()
        return try activations.enumerated().map { index, row in
            let target = row.scope
            let address = "activation[\(index)]"
            try require(target.environment == "isolated" && target.channel == "pilot" &&
                        target.feature == "feature.player.resume" && target.version == "0.1.1" &&
                        target.audience == "local" && target.flag == "resume" && target.rollout == initial.rollout,
                        "\(address): foreign pilot target")
            guard let build = builds.first(where: { $0.build == target.build && $0.source == target.source &&
                $0.configuration == target.configuration }) else {
                throw DeliveryError("\(address): unlinked build, source or configuration")
            }
            try require(row.start > 0 && row.release.at == row.start && row.release.scope == target &&
                        row.release.transformation == "none" && row.release.installed == target.build,
                        "\(address): expected installed bytes with no transformation")
            if index > 0 {
                try require(activations[index - 1].end == row.start && activations[index - 1].start < row.start,
                            "\(address): close the previous rollout before switching")
            }
            try require((row.end == nil) == (index + 1 == activations.count), "\(address): expected one current activation")
            try require(row.attempt.scope == target && ["clip-a", "clip-b"].contains(row.attempt.media) &&
                        (0...60_000).contains(row.attempt.apiMS) && row.attempt.mode == "normal",
                        "\(address): invalid target or attempt")
            try claim(target.activation, in: &ids, address: address)
            if let run = row.run {
                try claim(run.session, in: &ids, address: "\(address).session")
                try claim(run.operation, in: &ids, address: "\(address).operation")
                try require(run.scope == target, "\(address): run scope mismatch")
                try row.validate(run)
            }
            return (row, build)
        }
    }

    private func claim(_ value: String, in ids: inout Set<UUID>, address: String) throws {
        guard let uuid = UUID(uuidString: value), ids.insert(uuid).inserted else {
            throw DeliveryError("\(address): missing or repeated identity")
        }
    }
}

extension Projection.Activation {
    func validate(_ run: Run) throws {
        var previous = start
        var seen = Set<Observation.Kind>()
        var presentation: Double = 0
        var previousStage = -1
        for event in run.observations {
            let address = "\(scope.activation)/\(run.operation)/\(event.kind.rawValue)"
            try require(event.scope == scope && event.operation == run.operation, "\(address): crossed evidence")
            try require(previous <= event.at && event.at < (end ?? Int64.max), "\(address): stale or unordered evidence")
            // Several callbacks can share a millisecond. The array preserves
            // capture order; do not sort it to make a mixed journal fit.
            let stage = Observation.Kind.allCases.firstIndex(of: event.kind) ?? -1
            try require(stage > previousStage, "\(address): duplicate or out-of-order witness")
            previousStage = stage
            previous = event.at
            seen.insert(event.kind)
            if !scope.enabled {
                try require(event.kind == .launch || event.kind == .flag, "\(address): disabled operation contains playback")
            }
            switch event.kind {
            case .first, .later:
                if let time = event.presentedTime {
                    try require(time > presentation && time.isFinite, "\(address): presentation order")
                    presentation = time
                } else { throw DeliveryError("\(address): missing presentation time") }
                try event.checkFrame(address)
            case .execution, .command:
                try require(event.media == attempt.media && (0...60_000).contains(event.positionMS ?? -1) &&
                            event.presentedTime == nil && event.marker == nil, "\(address): invalid selection or command")
            default:
                try require(event.media == nil && event.positionMS == nil && event.presentedTime == nil &&
                            event.marker == nil, "\(address): unexpected payload")
            }
        }
        try require(seen.contains(.flag) || seen.isSubset(of: [.launch]),
                    "\(run.operation): runtime witnesses lack the active flag read")
        try require(!seen.isSuperset(of: [.enginePlaying, .engineFailed]), "\(run.operation): conflicting engine observations")
    }
}

private extension Observation {
    func checkFrame(_ address: String) throws {
        let tag = ["clip-a": 42, "clip-b": 21]
        guard let media, let clip = tag[media], let marker, marker.utf8.count == 16,
              marker.allSatisfy({ $0 == "0" || $0 == "1" }), let value = Int(marker, radix: 2),
              value >> 10 == clip, value & 1023 <= 600, positionMS == (value & 1023) * 100 else {
            throw DeliveryError("\(address): inconsistent readback marker, video or position")
        }
    }
}
