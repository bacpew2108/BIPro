import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T043 (specs/022, FR-011): "Lưu thành" cho chọn `.pbix` / `.pbit` / `.pbip`. Nguồn chép tạm, không ghi vào bản gốc.
@Suite("Phase P2 — Lưu thành theo kiểu tệp")
@MainActor
struct SaveAsFormatTests {
    private func nhom6Copy() throws -> URL {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let env = ProcessInfo.processInfo.environment["BIPRO_NHOM6"].map { URL(fileURLWithPath: $0) }
        let found = ([env].compactMap { $0 } + ["Downloads/Nhom6_Dashboard.pbix", "Downloads/bipro-golden/Nhom6_work.pbix"].map { home.appendingPathComponent($0) })
            .first { fm.fileExists(atPath: $0.path) }
        let source = try #require(found, "Thiếu Nhom6")
        let dir = fm.temporaryDirectory.appendingPathComponent("bipro-p2-saveas-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let copy = dir.appendingPathComponent("Nhom6.pbix")
        try fm.copyItem(at: source, to: copy)
        return copy
    }

    private func edited(_ url: URL) throws -> DocumentState {
        let state = DocumentState(workspace: try Workspace(data: Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        let page = try #require(state.layout.pages.first)
        _ = state.layout.renamePage(page.id, to: "Đổi tên P2")
        #expect(state.layout.isDirty)
        return state
    }

    @Test("Lưu thành .pbix → mở lại được, có tên trang mới; tệp nguồn không đổi")
    func savesPBIX() throws {
        let source = try nhom6Copy()
        let before = try Data(contentsOf: source)
        let state = try edited(source)
        let out = source.deletingLastPathComponent().appendingPathComponent("out.pbix")
        try state.write(as: .pbix, to: out)
        let reopened = try Workspace(data: Data(contentsOf: out))
        #expect(reopened.report.pages.contains { $0.displayName == "Đổi tên P2" })
        #expect(try Data(contentsOf: source) == before)
        // Review 2026-12-08 #10: tệp của tài liệu chưa được ghi nên tài liệu vẫn còn thay đổi chưa lưu.
        #expect(state.layout.isDirty)
    }

    @Test("Lưu thành .pbit → đọc được bằng PBITReader, không có DataModel; nguồn không đổi, tài liệu còn bẩn")
    func savesPBIT() throws {
        let source = try nhom6Copy()
        let before = try Data(contentsOf: source)
        let state = try edited(source)
        let out = source.deletingLastPathComponent().appendingPathComponent("out.pbit")
        try state.write(as: .pbit, to: out)
        let archive = try ZipArchive(data: Data(contentsOf: out))
        #expect(archive.entry("DataModel") == nil)
        #expect(archive.entry("DataModelSchema") != nil)
        _ = try PBITReader.read(data: Data(contentsOf: out))
        #expect(try Data(contentsOf: source) == before)
        #expect(state.layout.isDirty)
    }

    @Test("Lưu thành .pbip → PBIPReader đọc được, mở lại bằng PBIPOpener thấy tên trang mới; nguồn không đổi")
    func savesPBIP() async throws {
        let source = try nhom6Copy()
        let before = try Data(contentsOf: source)
        let state = try edited(source)
        let out = source.deletingLastPathComponent().appendingPathComponent("Proj/Nhom6.pbip")
        try state.write(as: .pbip, to: out)
        let project = try PBIPReader.read(pbipFileURL: out)
        #expect(project.cacheABF != nil)
        #expect(project.tmdlFiles.keys.contains("model.tmdl"))
        let opened = try await PBIPOpener.open(pbipURL: out)
        defer { PBIPOpener.discard(opened.workingURL) }
        #expect(opened.workspace.report.pages.contains { $0.displayName == "Đổi tên P2" })
        #expect(opened.workspace.metadata?.userTables.count == (try Workspace(data: before)).metadata?.userTables.count)
        #expect(try Data(contentsOf: source) == before)
    }

    /// Review 2026-12-08 #1: Lưu thành `.pbix` khi tài liệu không có thay đổi (dự án `.pbip` vừa mở hay vừa ⌘S) vẫn phải ghi tệp đích
    /// (chép nguyên bản đang mở); trước đây không ghi gì rồi mở tệp không tồn tại.
    @Test func luuThanhKhiKhongCoThayDoiVanGhiTepDich() throws {
        let source = try nhom6Copy()
        let state = DocumentState(workspace: try Workspace(data: Data(contentsOf: source)), fileName: source.lastPathComponent, fileURL: source)
        #expect(!state.layout.isDirty)
        let destination = source.deletingLastPathComponent().appendingPathComponent("BanSao.pbix")
        let outcome = try DocumentSaver.save(editor: state.layout, source: source, to: destination, expectedStamp: nil, readOnlyRoots: [])
        #expect(outcome.didWrite)
        #expect(try Data(contentsOf: destination) == Data(contentsOf: source))
        // Lưu vào chính tệp đang mở khi không có thay đổi: vẫn không ghi.
        #expect(try !DocumentSaver.save(editor: state.layout, source: source, to: source, expectedStamp: nil, readOnlyRoots: []).didWrite)
    }

    /// Review 2026-12-08 #2: báo cáo định dạng cũ (`Report/Layout`) lưu thành dự án: không mang `definition.pbir` của bộ chuyển đổi
    /// (trỏ `../SemanticModel`, đè bản đúng) và giữ các tệp `Report/` khác (chủ đề, ảnh).
    @Test func baoCaoDinhDangCuGiuTaiNguyenVaKhongMangDefinitionPbir() throws {
        let layout: [String: Any] = ["id": 0, "sections": [["name": "ReportSection1", "displayName": "Overview", "width": 1280,
                                                           "height": 720, "displayOption": 1, "visualContainers": []]]]
        var utf16 = Data([0xFF, 0xFE])
        utf16.append(String(decoding: try JSONSerialization.data(withJSONObject: layout), as: UTF8.self).data(using: .utf16LittleEndian)!)
        let theme = Data(#"{"name":"T"}"#.utf8)
        let zip = try ZipWriter.write([
            ("Report/Layout", .bytes(utf16, method: 8)),
            ("Report/StaticResources/SharedResources/BaseThemes/T.json", .bytes(theme, method: 8)),
        ])
        let files = try DocumentState.reportFiles(of: try ZipArchive(data: zip), format: .legacyLayout)
        #expect(files["definition.pbir"] == nil)
        #expect(files["Layout"] == nil)
        #expect(files["StaticResources/SharedResources/BaseThemes/T.json"] == theme)
        #expect(files["definition/version.json"] != nil)
    }
}

