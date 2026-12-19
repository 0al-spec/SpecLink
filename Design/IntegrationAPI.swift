// Proposed adapter contracts, type-checked separately. No service implementation.
// The types form a Swift API for integration code, not a Feature Passport wire format.

public struct Digest<Subject>: Hashable, Sendable {
    public let sha256: String
    public init?(_ hex: String) {
        guard hex.utf8.count == 64, hex.utf8.allSatisfy({
            (48...57).contains($0) || (97...102).contains($0)
        }) else { return nil }
        sha256 = hex
    }
}

public enum SpecBytes {}
public enum PassportFile {}
public enum CatalogFile {}
public enum BinaryFile {}
public enum EvidenceFile {}

public struct Subject: Hashable, Sendable {
    public let workspace, node, criterion: String
    public let scenario: String?
    public let revision: Digest<SpecBytes>
    public init(workspace: String, node: String, criterion: String, scenario: String? = nil,
                revision: Digest<SpecBytes>) {
        self.workspace = workspace
        self.node = node
        self.criterion = criterion
        self.scenario = scenario
        self.revision = revision
    }
}

public struct BuildRef: Hashable, Sendable {
    public let id, repository, sourceRevision, target: String
    public let catalog: Digest<CatalogFile>
    public init(id: String, repository: String, sourceRevision: String, target: String,
                catalog: Digest<CatalogFile>) {
        self.id = id
        self.repository = repository
        self.sourceRevision = sourceRevision
        self.target = target
        self.catalog = catalog
    }
}

public enum Phase: String, Sendable {
    case binding, compilation, inclusion, test, release, releaseSeen, exposure
    case entry, ruleEvaluation, effect, outcome, receipt, claimDecision
}

public enum Origin: Sendable, Hashable {
    case local
    case ci(provider: String, run: String, attempt: Int)
    case client(session: String)
    case service(name: String, request: String)
}

public struct EvidenceRef: Hashable, Sendable {
    public let uri: String
    public let digest: Digest<EvidenceFile>
    public init(uri: String, digest: Digest<EvidenceFile>) {
        self.uri = uri
        self.digest = digest
    }
}

public struct IndexRecord: Sendable {
    public let eventID: String
    public let subject: Subject
    public let build: BuildRef
    public let phase: Phase
    public let origin: Origin
    public let targetEnvironment: String
    public let passport: Digest<PassportFile>
    public let artifact: Digest<BinaryFile>?
    public let evidence: EvidenceRef
    public init(eventID: String, subject: Subject, build: BuildRef, phase: Phase, origin: Origin,
                targetEnvironment: String, passport: Digest<PassportFile>,
                artifact: Digest<BinaryFile>? = nil, evidence: EvidenceRef) {
        self.eventID = eventID
        self.subject = subject
        self.build = build
        self.phase = phase
        self.origin = origin
        self.targetEnvironment = targetEnvironment
        self.passport = passport
        self.artifact = artifact
        self.evidence = evidence
    }
}

public struct Query: Sendable {
    public let subject: Subject
    public var phases: Set<Phase> = []
    public var build: BuildRef?
    public var artifact: Digest<BinaryFile>?
    public var environment: String?
    public var cursor: String?
    public init(_ subject: Subject) { self.subject = subject }
}

public struct Page: Sendable {
    public let items: [IndexRecord]
    public let nextCursor: String?
    public init(items: [IndexRecord], nextCursor: String? = nil) {
        self.items = items
        self.nextCursor = nextCursor
    }
}

public enum IngestResult: Sendable {
    case stored(EvidenceRef)
    case duplicate(EvidenceRef)
    case rejected(reasonCode: String)
}

// Only integration workers hold upload credentials. Retry transport failures
// with the same event ID and bytes. A different payload for that ID is a conflict.
public protocol EvidenceWriter: Sendable {
    func append(_ record: IndexRecord, bytes: [UInt8]) async throws -> IngestResult
}

public protocol EvidenceReader: Sendable {
    func search(_ query: Query) async throws -> Page
}

public struct CapturedEntry: Sendable {
    public let build: BuildRef
    public let operationID, invocationID, eventID: String
    public let site: UInt32
    public let sequence: UInt64
    public let occurredAtUnixMillis: Int64
    public init(build: BuildRef, operationID: String, invocationID: String, eventID: String,
                site: UInt32, sequence: UInt64, occurredAtUnixMillis: Int64) {
        self.build = build
        self.operationID = operationID
        self.invocationID = invocationID
        self.eventID = eventID
        self.site = site
        self.sequence = sequence
        self.occurredAtUnixMillis = occurredAtUnixMillis
    }
}

// The adapter is configured with a pinned catalog, passport, delivery metadata,
// and privacy allowlist. Return exact feature_observation bytes or a diagnostic.
public protocol PassportObservationEncoder: Sendable {
    func encodeEntry(_ entry: CapturedEntry) throws -> [UInt8]
}

// This service is separate from writer and reader. A public client cannot request
// publication of an accepted decision by setting a flag in an upload.
public protocol ClaimEvaluator: Sendable {
    func evaluate(request: EvidenceRef, inputs: [EvidenceRef]) async throws -> EvidenceRef
}
