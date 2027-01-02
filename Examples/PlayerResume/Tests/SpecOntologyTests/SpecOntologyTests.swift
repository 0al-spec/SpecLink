import Foundation
import ScenarioProjection
import Testing
@testable import SpecOntology

struct SpecOntologyTests {
    // Keep the real 0052 inputs. The gate also checks ontologyc's freshly compiled IR.
    private struct Fixture {
        let root: URL
        let ir: URL
        let adapter: String
        // Stable edit anchors, independent of refactoring the production adapter.
        let source = """
        import Admission
        enum PlaybackBridge {
            typealias VideoRef = OntologySDK.Ref<OntologySDK.Video, String>
            @MainActor
            static func resume(_ video: VideoRef) throws -> (Admission.PlaybackReport, OntologySDK.VideoResumption<String>) {
                let player = Admission.Player(apiMS: 0, media: video.id)
                let subject = OntologySDK.Ref<OntologySDK.Player, String>("player")
                let report = try player.resume()
                let session = OntologySDK.Ref<OntologySDK.Session, String>(report.session)
                let request = OntologySDK.VideoResumption<String>(
                    subject: subject, action: .init(session: session), object: video
                )
                return (report, request)
            }

            enum Frame {
                case unobserved
                case observed(OntologySDK.FramePresentation<String>)
            }

            static func first(_ report: Admission.PlaybackReport) -> Frame {
                switch report.first {
                case .unobserved:
                    return .unobserved
                case let .observed(media, ms):
                    return .observed(OntologySDK.FramePresentation<String>(
                        subject: .init("local-renderer"),
                        action: .init(positionMS: ms, video: .init(media)),
                        object: .init(report.attempt)
                    ))
                }
            }
        }
        """
        let model: String

        init() throws {
            let repo = URL(fileURLWithPath: #filePath).standardizedFileURL
                .deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let fm = FileManager.default
            root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
            ir = root.appendingPathComponent("ontology.normalized.json")
            let inputs = try Projection.inputs(configuration: repo.appendingPathComponent("\(PlayerCheck.example)/SpecScenarios.json"))
            let package = repo.appendingPathComponent("\(PlayerCheck.example)/Ontology/package.yaml")
            let bridge = repo.appendingPathComponent(PlayerCheck.source)
            let current = repo.appendingPathComponent("\(PlayerCheck.example)/Current.swift")
            for input in inputs + [package, bridge, current, repo.appendingPathComponent(".specgraph-workspace/specgraph.project.yaml")] {
                let copy = root.appendingPathComponent(String(input.path.dropFirst(repo.path.count)))
                try fm.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: input, to: copy)
            }
            adapter = try String(contentsOf: bridge, encoding: .utf8)
            model = """
            {"id":"org.example.playback","namespace":"playback","version":"0.1.0","diagnostics":[],
             "sourceDigest":"\(try digest(readFile(package)))",
             "classes":[
               {"id":"Player","fqid":"playback:Player","kind":"DomainEntity","extends":"ont:DomainEntity"},
               {"id":"Session","fqid":"playback:Session","kind":"DomainEntity","extends":"ont:DomainEntity"},
               {"id":"Video","fqid":"playback:Video","kind":"DomainEntity","extends":"ont:DomainEntity"},
               {"id":"Renderer","fqid":"playback:Renderer","kind":"DomainEntity","extends":"ont:DomainEntity"},
               {"id":"Frame","fqid":"playback:Frame","kind":"DomainEntity","extends":"ont:DomainEntity"},
               {"id":"ResumeVideo","fqid":"playback:ResumeVideo","kind":"Action","extends":"ont:Action","fields":[
                 {"id":"session","type":"ref","target":"playback:Session","required":true}]},
               {"id":"PresentFrame","fqid":"playback:PresentFrame","kind":"Action","extends":"ont:Action","fields":[
                 {"id":"positionMS","type":"integer","required":true},
                 {"id":"video","type":"ref","target":"playback:Video","required":true}]}],
             "relations":[
               {"id":"VideoResumption","fqid":"playback:VideoResumption","domain":"playback:Player",
                "action":"playback:ResumeVideo","range":"playback:Video"},
               {"id":"FramePresentation","fqid":"playback:FramePresentation","domain":"playback:Renderer",
                "action":"playback:PresentFrame","range":"playback:Frame"}]}
            """
        }

        func run(code: String? = nil, json: String? = nil) throws -> Report {
            try (code ?? source).write(to: root.appendingPathComponent(PlayerCheck.source), atomically: true, encoding: .utf8)
            try (json ?? model).write(to: ir, atomically: true, encoding: .utf8)
            return PlayerCheck.check(root: root, ir: ir)
        }
    }

    private func mutate(_ input: String, _ edits: (String, String)...) throws -> String {
        try edits.reduce(input) { text, edit in
            let changed = text.replacingOccurrences(of: edit.0, with: edit.1)
            try #require(changed != text, "mutation did not apply: \(edit.0) → \(edit.1)")
            return changed
        }
    }

    @Test func declarations() throws {
        let f = try Fixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let integration = try f.run(code: f.adapter)
        #expect(integration.matched == 2, "\(integration)")
        let report = try f.run()
        #expect(report.status == "matched", "\(report)")
        #expect(report.matched == 2)
        for (from, to) in [
            ("VideoResumption", "NoSuchRelation"),
            ("VideoResumption", "FramePresentation"),
            ("OntologySDK.Player", "OntologySDK.Missing"),
            ("OntologySDK.Ref<OntologySDK.Session", "Other.Ref<OntologySDK.Session"),
            ("OntologySDK.Session, String>", "OntologySDK.Session, UUID>"),
            ("let session = OntologySDK.Ref<OntologySDK.Session, String>(", "let session = Bogus.init("),
            ("action: .init(session:", "action: Other.ResumeVideo<String>.init(session:"),
            ("action: .init(session:", "action: OntologySDK.ResumeVideo<Int>(session:"),
            ("action: .init(session:", "action: Bogus.init(session:"),
            ("action: .init(session:", "action: Bogus(session:"),
            ("_ video: VideoRef", "_ video: OntologySDK.Ref<OntologySDK.Session, String>"),
            ("subject: .init(\"local-renderer\")", "subject: Bogus.init(\"local-renderer\")"),
            ("session: session", "session: Other.Ref<OntologySDK.Session, String>.init(report.session)"),
            ("session: session", "session: OntologySDK.Ref<OntologySDK.Video, String>.init(report.session)"),
            ("OntologySDK.Ref<OntologySDK.Session", "OntologySDK.Ref<OntologySDK.Video"),
            ("action: .init(session:", "action: OntologySDK.PresentFrame<String>(session:"),
            ("OntologySDK.Video, String", "OntologySDK.Session, String"),
            ("session: session", "session: OntologySDK.Ref<OntologySDK.Video, String>(report.session)")
        ] {
            let result = try f.run(code: mutate(f.source, (from, to)))
            #expect(result.invalid == 1 && result.matched == 1, "\(from): \(result)")
            #expect(result.status == "needs_rework")
            let row = try #require(result.bindings.first { $0.state == .invalid })
            #expect(row.line != nil && row.diagnostic != nil)
            if to == "FramePresentation" { #expect(row.observed?.subject == "playback:Renderer") }
            if to == "NoSuchRelation" { #expect(row.observed == nil && row.marker == to) }
        }
        let constructor = "let session = OntologySDK.Ref<OntologySDK.Session, String>(report.session)"
        let typed = "let handle: OntologySDK.Ref<OntologySDK.Session, String> = .init(report.session)\nlet session = handle"
        let wrongKind = try mutate(f.source, (constructor, typed), ("OntologySDK.Session, String>", "OntologySDK.Video, String>"))
        let wrong = try f.run(code: wrongKind)
        #expect(wrong.invalid == 1 && wrong.matched == 1)
        #expect(wrong.bindings.first?.diagnostic?.contains("action.session") == true)
        #expect(try f.run(code: mutate(f.source, (constructor, typed))).matched == 2)
        let untyped = try f.run(code: mutate(f.source, (constructor, "let session = .init(report.session)")))
        #expect(untyped.unresolved == 1 && untyped.matched == 1)
        let relaxed = try mutate(f.source,
            ("subject = ", "rendererHandle = "),
            ("subject: subject", "subject: rendererHandle"),
            ("request", "mapping"),
            ("let report =", "print(\"resume\")\nlet report ="),
            ("case .unobserved:\n            return .unobserved", ""),
            ("))\n        }", "))\n        case .unobserved: return .unobserved\n        }"))
        #expect(try f.run(code: relaxed).matched == 2)
        let explicit = try mutate(f.source,
            ("action: .init(session:", "action: OntologySDK.ResumeVideo<String>.init(session:"),
            ("session: session", "session: OntologySDK.Ref<OntologySDK.Session, String>.init(report.session)"))
        #expect(try f.run(code: explicit).matched == 2)
        for (before, after) in [("try player.resume()", "try other.resume() // try player.resume()"),
                                ("switch report.first", "switch report.last"),
                                ("session: session", "session: lookup(report.session)")] {
            let result = try f.run(code: mutate(f.source, (before, after)))
            #expect(result.unresolved == 1 && result.matched == 1)
        }
        let early = try f.run(code: mutate(f.source, ("let report =", "if true { return other }\nlet report =")))
        #expect(early.unresolved == 1 && early.matched == 1)
        let missing = try f.run(code: mutate(f.source, ("return .unobserved", "fatalError()")))
        #expect(missing.gaps == 1 && missing.matched == 1)
        let dead = try f.run(code: mutate(f.source, ("return (report, request)", "return (report, other)")))
        #expect(dead.gaps == 1 && dead.matched == 1)
        let none = try f.run(code: "enum PlaybackBridge { /* OntologySDK.VideoResumption<String>() */ }")
        #expect(none.required == 2 && none.gaps == 2 && none.matched == 0)
        let repeated = try f.run(code: mutate(f.source, ("func first(", "func resume(")))
        #expect(repeated.invalid == 1 && repeated.gaps == 1 && repeated.matched == 0)
    }

    @Test func compilableForeignRelation() throws {
        let f = try Fixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("ForeignRelation.swift")
        let result = try f.run(code: String(contentsOf: file, encoding: .utf8))
        #expect(result.status == "needs_rework")
        #expect(result.invalid == 1 && result.matched == 1 && result.required == 2)
        let request = try #require(result.bindings.first { $0.state == .invalid })
        #expect(request.address.hasSuffix("/resume"))
        #expect(request.expected == Role.resume.expected)
        #expect(request.observed == Role.first.expected)
        #expect(request.diagnostic?.contains("foreign relation") == true)
    }

    @Test func normalizedModelAndInputs() throws {
        let f = try Fixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        for (from, to) in [
            ("\"domain\":\"playback:Player\"", "\"domain\":\"playback:Renderer\""),
            ("\"action\":\"playback:ResumeVideo\"", "\"action\":\"playback:PresentFrame\""),
            ("\"range\":\"playback:Video\"", "\"range\":\"playback:Frame\""),
            ("\"target\":\"playback:Session\"", "\"target\":\"playback:Video\""),
            ("\"id\":\"session\"", "\"id\":\"unknown\""),
            ("\"id\":\"Session\"", "\"id\":\"Other\""),
            ("\"relations\":[", "\"relations\":[{\"id\":\"Other\",\"fqid\":\"playback:VideoResumption\",\"domain\":\"x\",\"action\":\"y\",\"range\":\"z\"},")
        ] {
            let result = try f.run(json: mutate(f.model, (from, to)))
            #expect(result.invalid == 1 && result.matched == 1, "\(from): \(result)")
            #expect(result.bindings.first?.state == .invalid)
        }
        for json in ["{}", try mutate(f.model, ("sha256:", "stale:")),
                     try mutate(f.model, ("\"version\":", "\"version\":\"0.1.0\",\"version\":"))] {
            let result = try f.run(json: json)
            #expect(result.unresolved == 2 && result.matched == 0 && result.bindings.count == 2)
        }
        let passport = f.root.appendingPathComponent("Experiments/PlayerResume/passport.json")
        try (readFile(passport) + Data([10])).write(to: passport)
        let stale = try f.run()
        #expect(stale.unresolved == 2 && stale.diagnostic?.contains("passport") == true)
    }
}
