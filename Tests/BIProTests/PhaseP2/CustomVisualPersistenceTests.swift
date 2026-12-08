import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T015 (specs/022, QUAN-SAT §1.3, SC-004, FR-009): nhập gói, chèn visual, gán trường, lưu rồi mở lại như Desktop 2.160.
@Suite("Phase P2 — Lưu/mở custom visual")
@MainActor
struct CustomVisualPersistenceTests {
    static let guid = "biproProbe39C6EF64846D483990E134FAF1AE1D60"

    private var nhom6: URL? {
        let fm = FileManager.default
        if let env = ProcessInfo.processInfo.environment["BIPRO_NHOM6"], fm.fileExists(atPath: env) { return URL(fileURLWithPath: env) }
        let home = fm.homeDirectoryForCurrentUser
        return ["Downloads/Nhom6_Dashboard.pbix", "Downloads/bipro-golden/Nhom6_work.pbix"]
            .map { home.appendingPathComponent($0) }.first { fm.fileExists(atPath: $0.path) }
    }

    private func open(_ url: URL) throws -> (LayoutEditor, Workspace) {
        let workspace = try Workspace(data: Data(contentsOf: url))
        let editor = LayoutEditor.reading(archive: workspace.pbix.archive, report: workspace.report)
        editor.modelBase = workspace.metadata
        editor.modelColumns = workspace.metadata?.columns ?? []
        editor.knownCustomVisuals = workspace.customVisuals
        if let first = workspace.report.pages.first { editor.showPage(first.id) }
        return (editor, workspace)
    }

    private func save(_ editor: LayoutEditor, from source: URL) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-p2-cv-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let output = dir.appendingPathComponent("out.pbix")
        let outcome = try DocumentSaver.save(editor: editor, source: source, to: output, expectedStamp: try FileStamp.of(source), backupDirectory: dir)
        #expect(outcome.didWrite)
        return output
    }

    @Test("Nhập gói mà chưa chèn (hoặc chèn rồi hoàn tác) vẫn là thay đổi chưa lưu; lưu xong thì sạch")
    func importAloneMakesDocumentDirty() throws {
        let editor = LayoutEditor(report: ReportDefinition(pages: []))
        let pkg = try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz))
        #expect(!editor.isDirty)
        editor.importCustomVisual(pkg)
        #expect(editor.isDirty)
        editor.markSaved()
        #expect(!editor.isDirty)
        editor.importCustomVisual(pkg)   // nhập lại cùng byte: không có gì mới để lưu
        #expect(!editor.isDirty)
    }

    /// Desktop 2.160 (T067, 2026-12-08): nhập lại gói cùng guid thì hỏi "Visual already exists … version 1.0.0.0. Do you want to
    /// update this visual to version 1.0.0.0?" (Update/Cancel) trước khi thay; gói nhúng sẵn trong tệp cũng tính.
    @Test("Gói cùng guid đã có (nhập trong phiên hoặc nhúng trong tệp): biết phiên bản để hỏi cập nhật như Desktop")
    func reimportKnowsExistingVersion() throws {
        let pkg = try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz))
        let editor = LayoutEditor(report: ReportDefinition(pages: []))
        #expect(editor.existingCustomVisualVersion(guid: pkg.guid) == nil)
        editor.importCustomVisual(pkg)
        #expect(editor.existingCustomVisualVersion(guid: pkg.guid) == "1.0.0.0")
        let (opened, _) = try open(PhaseP2Fixtures.cvFilePBIX)
        #expect(opened.existingCustomVisualVersion(guid: pkg.guid) == "1.0.0.0")
        #expect(opened.existingCustomVisualVersion(guid: "khongCo") == nil)
    }

    @Test("Nhom6: nhập biproProbe, chèn, gán trường, lưu → 2 phần gói đúng byte, resourcePackages, visualType = guid; mở lại nhận gói")
    func importInsertSaveReopen() throws {
        let source = try #require(nhom6, "Nhom6 không có trên máy")
        let (editor, _) = try open(source)
        let pkg = try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz))
        editor.importCustomVisual(pkg)
        let id = try #require(editor.insertCustomVisual(guid: Self.guid, visibleRect: nil))
        let pageID = try #require(editor.currentPageID)
        let visual = try #require(editor.visuals(of: pageID).first { $0.id == id })
        #expect(visual.type == Self.guid)
        #expect((visual.width, visual.height) == (300, 300))
        #expect(VisualCatalog.wells(for: visual).map(\.role) == ["category", "measure"])
        #expect(VisualCatalog.wells(for: visual).map(\.label) == ["Category Data", "Measure Data"])

        let region = FieldRef(kind: .column, entity: "Dim_District", property: "region", family: .text)
        let inflow = FieldRef(kind: .measure, entity: "Fact_Transaction", property: "Total_Credit_Inflow")
        #expect(editor.addField(region, to: "category", visual: id) == nil)
        #expect(editor.addField(inflow, to: "measure", visual: id) == nil)
        #expect(editor.addField(inflow, to: "category", visual: id) != nil)   // vai trò Grouping không nhận measure

        let output = try save(editor, from: source)
        let archive = try ZipArchive(url: output)
        #expect(try archive.read("Report/CustomVisuals/\(Self.guid)/resources/\(Self.guid).pbiviz.json") == pkg.rawPbivizJSON)
        #expect(try archive.read("Report/CustomVisuals/\(Self.guid)/package.json") == pkg.packageJSON)
        let report = try archive.read("Report/definition/report.json")
        #expect(String(decoding: report, as: UTF8.self).contains(#"{"name":"\#(Self.guid)","type":"CustomVisual""#))

        let reopened = try Workspace(data: Data(contentsOf: output))
        #expect(reopened.customVisuals[Self.guid]?.rawPbivizJSON == pkg.rawPbivizJSON)
        let saved = try #require(reopened.report.pages.flatMap(\.visuals).first { $0.id == id })
        #expect(saved.type == Self.guid)
        #expect(Set(saved.fields.map(\.role)) == ["category", "measure"])

        // Lưu lần hai (có sửa đổi khác, gói nhập lại cùng guid) không nhân đôi gói.
        let (again, _) = try open(output)
        again.importCustomVisual(pkg)
        let againPage = try #require(again.currentPageID)
        #expect(again.renamePage(againPage, to: "Đổi tên") == nil)
        let second = try save(again, from: output)
        let report2 = try ZipArchive(url: second).read("Report/definition/report.json")
        #expect(String(decoding: report2, as: UTF8.self).components(separatedBy: #""type":"CustomVisual""#).count == 2)
    }

    @Test("cv_file.pbix: nhận gói Desktop; visual AppSource chỉ có tên giữ nguyên khi lưu (FR-009)")
    func desktopFileAndPublicVisuals() throws {
        let source = try PhaseP2Fixtures.copy(PhaseP2Fixtures.cvFilePBIX)
        let workspace = try Workspace(data: Data(contentsOf: source))
        #expect(workspace.customVisuals.keys.sorted() == [Self.guid])
        #expect(workspace.report.pages.flatMap(\.visuals).contains { $0.type == Self.guid })

        // Thêm `publicCustomVisuals` như tệp có visual AppSource, lưu một sửa đổi khác, mục đó còn nguyên.
        let archive = try ZipArchive(url: source)
        var report = String(decoding: try archive.read("Report/definition/report.json"), as: UTF8.self)
        report = report.replacingOccurrences(of: #""resourcePackages":"#, with: #""publicCustomVisuals":["sankey02A1B2"],"resourcePackages":"#)
        var parts: [(String, ZipWriter.Source)] = []
        for entry in archive.entries {
            let data = entry.path == "Report/definition/report.json" ? Data(report.utf8) : try archive.read(entry)
            parts.append((entry.path, .bytes(data, method: 8)))
        }
        try ZipWriter.write(parts).write(to: source)
        let (editor, opened) = try open(source)
        #expect(opened.publicCustomVisualGUIDs == ["sankey02A1B2"])
        let page = try #require(editor.currentPageID)
        #expect(editor.renamePage(page, to: "Đổi tên") == nil)
        let output = try save(editor, from: source)
        let saved = String(decoding: try ZipArchive(url: output).read("Report/definition/report.json"), as: UTF8.self)
        #expect(saved.contains(#""publicCustomVisuals":["sankey02A1B2"]"#))
        #expect(try Workspace(data: Data(contentsOf: output)).customVisuals.keys.sorted() == [Self.guid])
    }
}
