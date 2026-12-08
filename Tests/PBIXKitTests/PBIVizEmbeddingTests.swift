import Foundation
import Testing
@testable import PBIXKit

/// T011 (specs/022, QUAN-SAT §1.3): gói custom visual nhúng trong `.pbix`/`.pbip` như Desktop 2.160 (`cv_file.pbix`).
@Suite("Phase P2 — Nhúng gói custom visual")
struct PBIVizEmbeddingTests {
    static let guid = PBIVizPackageTests.guid

    private func probe() throws -> PBIVizPackage { try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz)) }

    private func resourcePackages(_ reportJSON: Data) throws -> [[String: Any]] {
        let root = try #require(try JSONSerialization.jsonObject(with: reportJSON) as? [String: Any])
        return root["resourcePackages"] as? [[String: Any]] ?? []
    }

    @Test("Hai phần CustomVisuals/<guid>/ với byte gói gốc")
    func partsUseOriginalBytes() throws {
        let pkg = try probe()
        let parts = PBIVizEmbedding.parts(for: pkg)
        #expect(Set(parts.keys) == ["Report/CustomVisuals/\(Self.guid)/package.json",
                                    "Report/CustomVisuals/\(Self.guid)/resources/\(Self.guid).pbiviz.json"])
        #expect(parts["Report/CustomVisuals/\(Self.guid)/resources/\(Self.guid).pbiviz.json"] == pkg.rawPbivizJSON)
        #expect(parts["Report/CustomVisuals/\(Self.guid)/package.json"] == pkg.packageJSON)
    }

    @Test("Vá report.json: thêm gói CustomVisual như cv_file.pbix, giữ phần còn lại, gọi lại không nhân đôi")
    func patchesResourcePackages() throws {
        let desktop = try ZipArchive(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.cvFilePBIX))
        let desktopReport = try desktop.read("Report/definition/report.json")
        let expected = try #require(try resourcePackages(desktopReport).first { $0["type"] as? String == "CustomVisual" })

        let blank = Data(#"{"themeCollection":{"baseTheme":{"name":"T"}},"resourcePackages":[{"name":"SharedResources","type":"SharedResources","items":[]}],"settings":{"a":1}}"#.utf8)
        let patched = try PBIVizEmbedding.addingResourcePackage(guid: Self.guid, to: blank)
        let packages = try resourcePackages(patched)
        #expect(packages.count == 2)
        let added = try #require(packages.last)
        #expect(NSDictionary(dictionary: added).isEqual(to: expected))
        #expect(String(decoding: patched, as: UTF8.self).hasPrefix(#"{"themeCollection":{"baseTheme":{"name":"T"}},"resourcePackages":[{"name":"SharedResources""#))
        #expect(String(decoding: patched, as: UTF8.self).hasSuffix(#""settings":{"a":1}}"#))

        let twice = try PBIVizEmbedding.addingResourcePackage(guid: Self.guid, to: patched)
        #expect(try resourcePackages(twice).count == 2)

        let noPackages = try PBIVizEmbedding.addingResourcePackage(guid: Self.guid, to: Data(#"{"settings":{}}"#.utf8))
        #expect(try resourcePackages(noPackages).count == 1)
    }

    @Test("Đọc lại gói nhúng từ cv_file.pbix; danh sách AppSource")
    func readsEmbeddedPackages() throws {
        let archive = try ZipArchive(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.cvFilePBIX))
        var files: [String: Data] = [:]
        for entry in archive.entries where entry.path.hasPrefix("Report/") { files[entry.path] = try archive.read(entry) }
        let packages = PBIVizEmbedding.packages(in: files)
        #expect(packages.map(\.guid) == [Self.guid])
        #expect(packages.first?.rawPbivizJSON == (try probe()).rawPbivizJSON)

        let report = Data(#"{"publicCustomVisuals":["chicletSlicer1234","sankey02"]}"#.utf8)
        #expect(PBIVizEmbedding.publicCustomVisuals(in: report) == ["chicletSlicer1234", "sankey02"])
    }
}
