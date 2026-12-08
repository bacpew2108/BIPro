import Foundation
import Testing
@testable import PBIXKit

/// T010 (specs/022, QUAN-SAT §1): đọc gói `.pbiviz` thật (`biproProbe.pbiviz`, đóng gói bằng powerbi-visuals-tools ngoài repo).
@Suite("Phase P2 — Đọc gói .pbiviz")
struct PBIVizPackageTests {
    static let guid = "biproProbe39C6EF64846D483990E134FAF1AE1D60"

    @Test("biproProbe: thông tin, vai trò dữ liệu, ánh xạ categorical, byte gốc của .pbiviz.json")
    func readsProbePackage() throws {
        let data = try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz)
        let pkg = try PBIVizReader.read(data: data)
        #expect(pkg.guid == Self.guid)
        #expect(pkg.displayName == "biproProbe")
        #expect(pkg.apiVersion == "5.11.0")
        #expect(pkg.author == "BI Pro Probe")
        #expect(!pkg.javascript.isEmpty)
        #expect(pkg.iconBase64?.isEmpty == false)

        #expect(pkg.capabilities.dataRoles.map(\.name) == ["category", "measure"])
        #expect(pkg.capabilities.dataRoles.map(\.displayName) == ["Category Data", "Measure Data"])
        #expect(pkg.capabilities.dataRoles.map(\.kind) == ["Grouping", "Measure"])
        let mapping = try #require(pkg.capabilities.mappings.first)
        #expect(mapping.kind == .categorical)
        #expect(mapping.categoryRoles == ["category"])
        #expect(mapping.valueRoles == ["measure"])

        let archive = try ZipArchive(data: data)
        let raw = try archive.read("resources/\(Self.guid).pbiviz.json")
        #expect(pkg.rawPbivizJSON == raw)
    }

    @Test("package.json ghi gọn như Desktop lưu trong cv_file.pbix (từng byte)")
    func packageJSONMatchesDesktop() throws {
        let pkg = try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz))
        let desktop = try ZipArchive(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.cvFilePBIX))
        let expected = try desktop.read("Report/CustomVisuals/\(Self.guid)/package.json")
        #expect(String(decoding: pkg.packageJSON, as: UTF8.self) == String(decoding: expected, as: UTF8.self))
    }

    @Test("Ánh xạ single, table, matrix và giới hạn max theo vai trò")
    func readsOtherMappings() throws {
        let caps = try PBIVizCapabilities(json: Data(#"""
        {"dataRoles":[{"name":"v","displayName":"Value","kind":"Measure"},{"name":"r","displayName":"Rows","kind":"Grouping"}],
         "dataViewMappings":[{"conditions":[{"v":{"max":1}}],"single":{"role":"v"}},
                             {"table":{"rows":{"select":[{"for":{"in":"r"}},{"bind":{"to":"v"}}]}}},
                             {"matrix":{"rows":{"for":{"in":"r"}},"values":{"select":[{"for":{"in":"v"}}]}}}]}
        """#.utf8))
        #expect(caps.mappings.map(\.kind) == [.single, .table, .matrix])
        #expect(caps.mappings[0].valueRoles == ["v"])
        #expect(caps.mappings[0].maxPerRole["v"] == 1)
        #expect(caps.mappings[1].valueRoles == ["r", "v"])
    }

    @Test("Gói hỏng: không phải ZIP, thiếu .pbiviz.json, guid sai, không có mã")
    func rejectsInvalidPackages() throws {
        #expect(throws: PBIVizError.notZip) { try PBIVizReader.read(data: Data("không phải zip".utf8)) }
        let noDescriptor = try ZipWriter.write([("package.json", .bytes(Data("{}".utf8), method: 8))])
        #expect(throws: PBIVizError.missingDescriptor) { try PBIVizReader.read(data: noDescriptor) }
        func zip(guid: String, js: String) throws -> Data {
            let json = #"{"visual":{"guid":"\#(guid)","name":"x"},"content":{"js":"\#(js)"}}"#
            return try ZipWriter.write([("resources/x.pbiviz.json", .bytes(Data(json.utf8), method: 8))])
        }
        #expect(throws: PBIVizError.invalidGUID) { try PBIVizReader.read(data: try zip(guid: "", js: "var a")) }
        #expect(throws: PBIVizError.invalidGUID) { try PBIVizReader.read(data: try zip(guid: "../evil", js: "var a")) }
        #expect(throws: PBIVizError.emptyScript) { try PBIVizReader.read(data: try zip(guid: "abc123", js: "")) }
    }
}
