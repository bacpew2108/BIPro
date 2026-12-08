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
}
