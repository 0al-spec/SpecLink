import CatalogModel
import Foundation
import XCTest
@testable import ArchitectureBinding

final class BindingTests: XCTestCase {
    private let root = (ProcessInfo.processInfo.environment["SPECLINK_TEST_TMPDIR"]
        .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.temporaryDirectory)
        .appendingPathComponent(UUID().uuidString)
    let tree = "DepthRegion\n  PlaneGate#gate\n    Residual\n"
    let sheet = """
    PlaneGate:
      source: "Gate.swift"
      symbol: "let residual"
    Residual:
      source: "Gate.swift"
      symbol: "let residual"
    """
    let source = "func apply() {\n    let residual = 1\n    print(residual)\n}"

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func pin(_ path: String, _ content: String) throws -> Pin {
        let bytes = Data(content.utf8)
        try bytes.write(to: root.appendingPathComponent(path))
        return Pin(path: path, sha256: Catalog.sha256(bytes))
    }

    private func fixture(_ selector: String = "PlaneGate", hc: String? = nil,
                         hcs: String? = nil, swift: String? = nil) throws -> Binding {
        try Binding(selector: selector, hc: pin("map.hc", hc ?? tree),
                    hcs: pin("map.hcs", hcs ?? sheet), swift: pin("Gate.swift", swift ?? source))
    }

    private func refuse(_ binding: Binding, _ reason: String) {
        XCTAssertThrowsError(try binding.check(in: root)) { error in
            XCTAssertTrue(String(describing: error).contains(reason), "\(error), expected \(reason)")
        }
    }

    func testAddressAndStaticReport() throws {
        let bare = try fixture().check(in: root)
        let qualified = try fixture("DepthRegion > PlaneGate").check(in: root)
        let nested = try fixture("PlaneGate > Residual").check(in: root)
        XCTAssertEqual(bare.element, qualified.element)
        XCTAssertEqual(bare.declaration, qualified.declaration)
        XCTAssertNotEqual(bare.element, nested.element)
        XCTAssertEqual(bare.declaration, nested.declaration)
        XCTAssertEqual(bare.element.path.map(\.line), [1, 2])
        XCTAssertEqual(bare.declaration.line, 2)
        XCTAssertEqual(bare.declaration.column, 5)
        XCTAssertEqual(bare.admission, "not_evaluated")
        XCTAssertEqual(bare.kind, "static_binding")
        XCTAssertEqual(bare.context, [:])
        XCTAssertEqual(bare.address.selector, "PlaneGate")
        XCTAssertEqual(qualified.address.selector, "DepthRegion > PlaneGate")
        XCTAssertEqual(bare.address.hc, Pin(path: "map.hc", sha256: Catalog.sha256(Data(tree.utf8))))
        XCTAssertEqual(bare.address.hcs, Pin(path: "map.hcs", sha256: Catalog.sha256(Data(sheet.utf8))))
        XCTAssertEqual(bare.address.swift, Pin(path: "Gate.swift", sha256: Catalog.sha256(Data(source.utf8))))

        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let lock = try Data(contentsOf: packageRoot.appendingPathComponent("Package.resolved"))
        let package = try XCTUnwrap(JSONSerialization.jsonObject(with: lock) as? [String: Any])
        let dependencies = try XCTUnwrap(package["pins"] as? [[String: Any]])
        let library = try XCTUnwrap(dependencies.first { $0["identity"] as? String == "hypercode" })
        let state = try XCTUnwrap(library["state"] as? [String: String])
        XCTAssertEqual(bare.hypercodeRevision, try XCTUnwrap(state["revision"]))

        let bytes = try JSONEncoder().encode(bare)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? NSDictionary)
        let expected: NSDictionary = [
            "kind": "static_binding", "admission": "not_evaluated", "context": [:],
            "hypercodeRevision": bare.hypercodeRevision,
            "address": [
                "selector": "PlaneGate",
                "hc": ["path": "map.hc", "sha256": bare.address.hc.sha256],
                "hcs": ["path": "map.hcs", "sha256": bare.address.hcs.sha256],
                "swift": ["path": "Gate.swift", "sha256": bare.address.swift.sha256]
            ],
            "element": [
                "path": [["name": "DepthRegion", "line": 1], ["name": "PlaneGate", "line": 2, "id": "gate"]],
                "source": "Gate.swift", "symbol": "let residual"
            ],
            "declaration": ["path": "Gate.swift", "symbol": "let residual", "line": 2, "column": 5]
        ]
        XCTAssertEqual(json, expected)
    }

    func testUniquenessBeforeFollowingProperties() throws {
        let repeated = tree + "Other\n  PlaneGate\n"
        refuse(try fixture(hc: repeated), "ambiguous node")
        refuse(try fixture("Absent"), "missing node")
        refuse(try fixture("DepthRegion > Residual"), "missing node")
        let byID = try fixture("#gate", hc: repeated).check(in: root)
        let byParent = try fixture("DepthRegion > PlaneGate", hc: repeated).check(in: root)
        XCTAssertEqual(byID.element, byParent.element)
        XCTAssertEqual(byParent.element.path.map(\.name), ["DepthRegion", "PlaneGate"])
        refuse(try fixture("Residual", hc: tree + "Other#gate\n"), "HC3001")
    }

    func testEffectiveCascadeAndNoFallback() throws {
        let defaults = "PlaneGate:\n  source: \"Old.swift\"\n  symbol: \"let old\"\n"
        let override = "DepthRegion > PlaneGate:\n  source: \"Gate.swift\"\n  symbol: \"let residual\""
        let result = try fixture(hcs: override + "\n" + defaults, swift: "func f() { let old = 1; let residual = 2 }").check(in: root)
        XCTAssertEqual(result.declaration.symbol, "let residual")
        refuse(try fixture(hcs: sheet + "\n'#gate':\n  source: \"Other.swift\""), "source mismatch")
        refuse(try fixture(hcs: "PlaneGate:\n  symbol: \"let residual\""), "missing source")
        refuse(try fixture(hcs: "PlaneGate:\n  source: \"Gate.swift\""), "missing symbol")
        refuse(try fixture(hcs: sheet + "\n'#gate':\n  symbol: \"let missing\""), "missing declaration")
    }

    func testLocalBindingsOnly() throws {
        let noise = """
        // let residual = 2
        let residual = 0
        struct Value { let residual: Int }
        func demo() { print("let residual = 42") }
        #if DEBUG
        let residual = 1
        #endif
        """
        refuse(try fixture(swift: noise), "missing declaration")
        refuse(try fixture(swift: source + "\nfunc second() { let residual = 2 }"), "ambiguous declaration")
        let conditional = """
        func debugOnly() {
            #if DEBUG
            #if LOG
            let residual = 1
            #endif
            #endif
        }
        """
        refuse(try fixture(swift: source + "\n" + conditional), "ambiguous declaration")
        refuse(try fixture(swift: "func demo() { let residual = "), "invalid Swift syntax")
    }

    func testStaleInputs() throws {
        for suffix in ["hc", "hcs", "swift"] {
            let binding = try fixture()
            let file = ["hc": binding.hc, "hcs": binding.hcs, "swift": binding.swift][suffix]!
            let url = root.appendingPathComponent(file.path)
            try (Data(contentsOf: url) + Data([10])).write(to: url)
            refuse(binding, "stale " + suffix)
        }
    }

    func testPathEscape() throws {
        let binding = try fixture()
        let escaped = Pin(path: "../Gate.swift", sha256: binding.swift.sha256)
        refuse(Binding(selector: binding.selector, hc: binding.hc, hcs: binding.hcs, swift: escaped),
               "invalid swift path")
    }
}
