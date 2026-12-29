import Foundation

extension Catalog {
    /// Only the host can resolve a mapping against its original passport and plan.
    public struct ClientBinding: Codable, Equatable, Sendable {
        public struct Role: Codable, Equatable, Sendable {
            public let element, probe, field: String
            public let anchor: Anchor

            public init(element: String, probe: String, field: String, anchor: Anchor) {
                self.element = element
                self.probe = probe
                self.field = field
                self.anchor = anchor
            }
        }
        /// Local dependency owner. It is not another observed decision or an outcome probe.
        package struct Owner: Codable, Equatable, Sendable {
            package let name, element: String
            package let code: UInt32
            package let anchor: Anchor
            package let port: Port
            package let inputMember: String

            package init(name: String, element: String, code: UInt32, anchor: Anchor, port: Port, inputMember: String) {
                self.name = name
                self.element = element
                self.code = code
                self.anchor = anchor
                self.port = port
                self.inputMember = inputMember
            }

            package var typeName: String { String(anchor.symbol.dropLast(".callAsFunction".count)) }
            var stem: String { name.prefix(1).uppercased() + name.dropFirst() }
        }

        package let owner: Owner?
        public let profile, planDigest, mappingDigest, testModule: String
        public let decision, consumer, output: Role

        public init(profile: String, planDigest: String, mappingDigest: String, testModule: String,
                    decision: Role, consumer: Role, output: Role) {
            self.init(profile: profile, planDigest: planDigest, mappingDigest: mappingDigest, testModule: testModule,
                      decision: decision, consumer: consumer, output: output, owner: nil)
        }

        package init(profile: String, planDigest: String, mappingDigest: String, testModule: String,
                     decision: Role, consumer: Role, output: Role, owner: Owner?) {
            self.owner = owner
            self.profile = profile
            self.planDigest = planDigest
            self.mappingDigest = mappingDigest
            self.testModule = testModule
            self.decision = decision
            self.consumer = consumer
            self.output = output
        }

        public var roles: [Role] { [decision, consumer, output] }

        func validate(site: Site, names: Set<String>) throws {
            guard Catalog.isSHA256(planDigest), Catalog.isSHA256(mappingDigest),
                  profile.range(of: #"^[a-z][a-z0-9_]*_v[1-9][0-9]*$"#, options: .regularExpression) != nil,
                  !["first_available_v1", "supervisor_prompt_v1"].contains(profile),
                  !testModule.isEmpty, testModule != site.anchor.module,
                  decision.element == site.element, decision.probe == site.probe, decision.anchor == site.anchor,
                  Set(roles.map(\.element)).count == 3, Set(roles.map(\.probe)).count == 3,
                  Set(roles.map(\.anchor.symbol)).count == 3,
                  names.isDisjoint(with: ["decisionRole", "consumerRole", "outputRole"]) else {
                throw Problem("Invalid local profile or role assignment")
            }
            for role in roles {
                let anchor = role.anchor
                guard !role.element.isEmpty, !role.probe.isEmpty, !role.field.isEmpty,
                      anchor.language == "swift", anchor.repository == site.anchor.repository,
                      anchor.module == site.anchor.module, anchor.revision == site.anchor.revision,
                      !anchor.symbol.isEmpty, RepositoryPath.isCanonical(anchor.path) else {
                    throw Problem("Expected complete client Swift anchors in one implementation module")
                }
            }
        }

        func declarations(digest: String) -> [String] {
            func declaration(_ name: String, _ type: String, _ role: Role) -> String {
                "    public static let \(name) = SpecRole<DecisionPoint.\(type)>(" +
                "elementID: \(String(reflecting: role.element)), probeID: \(String(reflecting: role.probe)), " +
                "field: \(String(reflecting: role.field)), catalogDigest: \"\(digest)\")"
            }
            return [declaration("decisionRole", "Choice", decision),
                    declaration("consumerRole", "Argument", consumer),
                    declaration("outputRole", "Result", output)]
        }
    }
}
