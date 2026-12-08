import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T034 (specs/022, research R1, SC-003): mở dự án `.pbip` thành workspace. Có `cache.abf` thì dữ liệu lấy từ cache, mô hình theo
/// TMDL (như Desktop); không có cache thì dựng lại từ TMDL bằng `ModelBuilder`.
@Suite("Phase P2 — Mở dự án .pbip")
@MainActor
struct PBIPOpenerTests {
    static let guid = "biproProbe39C6EF64846D483990E134FAF1AE1D60"

    private func project() throws -> URL { try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop) }

    private func expectDesktopModel(_ workspace: Workspace) throws {
        let model = try #require(workspace.metadata)
        let tmdl = try TMDLParser.parse(documents: try PBIPReader.read(pbipFileURL: try project()).tmdlFiles.map { (path: $0.key, text: $0.value) })
        let expected = try ModelDefinition(tmdl: tmdl)
        let user = expected.tables.filter { !$0.isAutoDateTable }
        #expect(Set(model.userTables.map(\.name)) == Set(user.map(\.name)))
        for table in user {
            let columns = Set(model.columns.filter { $0.tableName == table.name && $0.kind != .rowNumber }.map(\.name))
            #expect(columns.isSuperset(of: table.columns.map(\.name)), "cột của \(table.name)")
            #expect(Set(model.measures.filter { $0.tableName == table.name }.map(\.name)) == Set(table.measures.map(\.name)), "measure của \(table.name)")
        }
        #expect(model.relationships.count >= expected.relationships.filter { !ModelDefinition.isAutoDateTableName($0.toTable) }.count)
        #expect(workspace.customVisuals[Self.guid] != nil)
    }

    @Test("(a) có cache.abf: mô hình khớp TMDL, có dữ liệu, nhận custom visual; mở < 3 s")
    func opensWithCache() async throws {
        let start = ContinuousClock.now
        let opened = try await PBIPOpener.open(pbipURL: try project())
        let elapsed = ContinuousClock.now - start
        defer { PBIPOpener.discard(opened.workingURL) }
        try expectDesktopModel(opened.workspace)
        let rows = try await opened.workspace.daxEngine().execute("EVALUATE ROW(\"n\", COUNTROWS('Financials'))")
        #expect(rows.tables.first?.rows.first?.first.map { if case .integer(let n) = $0 { n > 0 } else { false } } == true)
        #expect(elapsed < .seconds(3))
    }

    @Test("(b) không có .pbi/: dựng lại từ TMDL vẫn đủ mô hình")
    func opensWithoutCache() async throws {
        let pbip = try project()
        let root = pbip.deletingLastPathComponent()
        try FileManager.default.removeItem(at: root.appendingPathComponent("cvproj.SemanticModel/.pbi"))
        // Truy vấn của Financials trong dự án Desktop là bảng rỗng (dữ liệu chỉ có trong cache): dựng lại thành bảng 0 dòng (T066).
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        defer { PBIPOpener.discard(opened.workingURL) }
        #expect(opened.project.cacheABF == nil)
        try expectDesktopModel(opened.workspace)
        let rows = try await opened.workspace.daxEngine().execute("EVALUATE ROW(\"n\", COUNTROWS('Financials'))")
        #expect(rows.tables.first?.rows.first?.first.map { if case .integer(let n) = $0 { n == 0 } else { $0 == .blank } } == true)
        // Cổng T065: bảng ngày tự động và quan hệ của chúng giữ đúng tên trong TMDL (không sinh guid mới), để Desktop nhận
        // `cache.abf` BI Pro ghi (tên lệch thì Desktop coi là bảng mới, báo "calculated objects need to be manually refreshed").
        let names = Set(opened.workspace.metadata?.tables.map(\.name) ?? [])
        #expect(names.contains("LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454"))
        #expect(names.contains("DateTableTemplate_016ee607-02fa-40e0-af78-17d05f1fb4c1"))
        let relationships = (opened.workspace.metadata?.relationships ?? []) + (opened.workspace.metadata?.dateTableRelationships ?? [])
        #expect(relationships.contains { $0.name == "e8e99fc4-eb78-4dfc-a2f3-bbe19f94fe8f" })
    }

    @Test("(c) measure sửa trong TMDL (có cache) → biểu thức mới được dùng")
    func appliesEditedTMDLOverCache() async throws {
        let pbip = try project()
        let file = pbip.deletingLastPathComponent().appendingPathComponent("cvproj.SemanticModel/definition/tables/Financials.tmdl")
        let text = try String(contentsOf: file, encoding: .utf8)
        let measure = try #require(try PBIPReader.read(pbipFileURL: pbip).tmdlFiles["tables/Financials.tmdl"]
            .flatMap { try TMDLParser.parse(documents: [(path: "tables/Financials.tmdl", text: $0)]).tables.first?.measures.first })
        let edited = text.replacingOccurrences(of: "measure \(measure.name) = \(measure.expression)", with: "measure \(measure.name) = 12345")
            .replacingOccurrences(of: "measure '\(measure.name)' = \(measure.expression)", with: "measure '\(measure.name)' = 12345")
        try #require(edited != text, "không tìm thấy dòng measure để sửa")
        try edited.write(to: file, atomically: true, encoding: .utf8)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        defer { PBIPOpener.discard(opened.workingURL) }
        #expect(opened.workspace.metadata?.measures.first { $0.name == measure.name }?.expression == "12345")
    }

    @Test("(d) thiếu thư mục mô hình → lỗi có tên đường dẫn, không trả workspace")
    func missingModelFolderThrows() async throws {
        let pbip = try project()
        try FileManager.default.removeItem(at: pbip.deletingLastPathComponent().appendingPathComponent("cvproj.SemanticModel"))
        await #expect { _ = try await PBIPOpener.open(pbipURL: pbip) } throws: { "\($0)".contains("cvproj.SemanticModel") }
    }
}
