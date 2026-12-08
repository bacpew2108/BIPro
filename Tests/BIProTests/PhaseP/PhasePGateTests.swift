import AppKit
import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Cổng kiểm chứng Phase P: sinh tệp thật để mở bằng ứng dụng ngoài (PowerPoint, Power BI Desktop).
/// Chỉ chạy khi `BIPRO_P_GATE=1`; ghi vào `build/p-out/gate/`.
@Suite("Phase P — Cổng tệp thật")
@MainActor
struct PhasePGateTests {
    private static let outputDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("build/p-out/gate", isDirectory: true)

    @Test("Xuất .pptx tất cả trang hiển thị của Nhom6_work.pbix")
    func exportNhom6PPTX() async throws {
        guard ProcessInfo.processInfo.environment["BIPRO_P_GATE"] == "1" else { return }
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Downloads/bipro-golden/Nhom6_work.pbix")
        try #require(FileManager.default.fileExists(atPath: url.path))
        try FileManager.default.createDirectory(at: Self.outputDir, withIntermediateDirectories: true)

        let workspace = try Workspace(data: try Data(contentsOf: url))
        let interaction = ReportInteraction(workspace: workspace)
        var slides: [PPTXSlideSpec] = []
        for page in workspace.visiblePages {
            let preloaded = await ReportPageExporter.preload(page: page, interaction: interaction)
            let png = try ReportPageExporter.renderPNG(
                page: page, workspace: workspace, preloaded: preloaded, interaction: interaction, scale: .x2
            )
            slides.append(PPTXSlideSpec(title: page.displayName, notes: "Trang \(page.displayName)", pngData: png))
        }
        let data = try PPTXExporter.export(slides: slides, presentationTitle: "Nhom6_work")
        try data.write(to: Self.outputDir.appendingPathComponent("Nhom6_work.pptx"))
        #expect(slides.count == workspace.visiblePages.count)
    }

    // MARK: Đợt 022 (T056): bộ tệp cổng Desktop 2.160

    private static var gateOn: Bool { ProcessInfo.processInfo.environment["BIPRO_P_GATE"] == "1" }
    private static let guid = "biproProbe39C6EF64846D483990E134FAF1AE1D60"
    private static let pageID = "2b830d99f17c7f1c7d9b"

    private static func fresh(_ name: String) throws -> URL {
        let url = outputDir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        return url
    }

    /// Chép dự án Desktop vào `gate/<name>/`, trả đường dẫn `cvproj.pbip` trong đó.
    private static func gateProject(_ name: String) throws -> URL {
        let dir = try fresh(name)
        try FileManager.default.copyItem(at: PhaseP2Fixtures.pbipDesktop.deletingLastPathComponent(), to: dir)
        return dir.appendingPathComponent("cvproj.pbip")
    }

    @Test("cv-bipro.pbix: Nhom6 + biproProbe gán trường")
    func customVisualPBIX() throws {
        guard Self.gateOn else { return }
        let source = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/bipro-golden/Nhom6_work.pbix")
        try #require(FileManager.default.fileExists(atPath: source.path))
        let state = DocumentState(workspace: try Workspace(data: Data(contentsOf: source)), fileName: source.lastPathComponent, fileURL: source)
        let editor = state.layout
        if let first = state.workspace.report.pages.first { editor.showPage(first.id) }
        editor.importCustomVisual(try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz)))
        let id = try #require(editor.insertCustomVisual(guid: Self.guid, visibleRect: nil))
        #expect(editor.addField(FieldRef(kind: .column, entity: "Dim_District", property: "region", family: .text), to: "category", visual: id) == nil)
        #expect(editor.addField(FieldRef(kind: .measure, entity: "Fact_Transaction", property: "Total_Credit_Inflow"), to: "measure", visual: id) == nil)
        try state.write(as: .pbix, to: try Self.fresh("cv-bipro.pbix"))
    }

    @Test("pbip/: dự án Desktop mở, đổi tên trang, lưu bằng BI Pro")
    func pbipProject() async throws {
        guard Self.gateOn else { return }
        let pbip = try Self.gateProject("pbip")
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        defer { PBIPOpener.discard(opened.workingURL) }
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false)
        _ = state.layout.renamePage(Self.pageID, to: "BI Pro đã lưu")
        try state.saveToPBIPProject()
    }

    @Test("pbip-nocache/: bỏ .pbi/, mở (dựng lại từ TMDL) và lưu")
    func pbipWithoutCache() async throws {
        guard Self.gateOn else { return }
        let pbip = try Self.gateProject("pbip-nocache")
        let root = pbip.deletingLastPathComponent()
        try FileManager.default.removeItem(at: root.appendingPathComponent("cvproj.SemanticModel/.pbi"))
        // Truy vấn Financials của Desktop là bảng rỗng; BI Pro chưa lưu được bảng 0 dòng nên thêm một dòng (ghi trong CHECKLIST).
        let table = root.appendingPathComponent("cvproj.SemanticModel/definition/tables/Financials.tmdl")
        let row = #"{{"Government", "Canada", "Carretera", "None", 1618.5, 3, 20, 32370, 0, 32370, 16185, 16185, #date(2014, 1, 1), 1, "January", 2014}})"#
        try (try String(contentsOf: table, encoding: .utf8)).replacingOccurrences(of: "], {})", with: "], " + row).write(to: table, atomically: true, encoding: .utf8)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        defer { PBIPOpener.discard(opened.workingURL) }
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false)
        _ = state.layout.renamePage(Self.pageID, to: "BI Pro không cache")
        try state.saveToPBIPProject()
    }

    @Test("dot4-loaded.pbix và dot4-bipro.pbit: Load 200/North, lưu, xuất lại mẫu; CHECKLIST.md")
    func dot4TemplateAndChecklist() async throws {
        guard Self.gateOn else { return }
        let pkg = try PBITReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.dot4PBIT))
        let loaded = try await PBITTemplateLoader.load(pkg, values: ["pMinAmount": "200", "pRegion": "North"], progress: nil)
        defer { UntitledDocuments.discard(loaded.url) }
        let out = try Self.fresh("dot4-loaded.pbix")
        try FileManager.default.copyItem(at: loaded.url, to: out)
        let state = DocumentState(workspace: try Workspace(data: Data(contentsOf: out)), fileName: out.lastPathComponent, fileURL: out)
        try state.write(as: .pbit, to: try Self.fresh("dot4-bipro.pbit"))
        try Self.checklist.write(to: try Self.fresh("CHECKLIST.md"), atomically: true, encoding: .utf8)
    }

    static let checklist = """
    # Cổng đợt 022 — Power BI Desktop 2.160 và PowerPoint

    Mỗi mục: mở trong ứng dụng ghi bên dưới, kiểm điều cần thấy, đánh dấu Đạt/Lỗi. Ảnh cắt che tên tài khoản lưu vào `docs/phase-p-evidence/gate/`.

    | Tệp | Mở bằng | Điều cần thấy | Kết quả |
    |---|---|---|---|
    | `cv-bipro.pbix` | Desktop: File ▸ Open | Không lỗi; trang đầu có visual biproProbe vẽ dữ liệu region × Total_Credit_Inflow; Visualizations có biểu tượng biproProbe; File ▸ Save không hỏi gì lạ | ☐ Đạt ☐ Lỗi |
    | `pbip/cvproj.pbip` | Desktop: File ▸ Open | Mở không lỗi; trang tên "BI Pro đã lưu"; custom visual còn; dữ liệu Financials có (từ `cache.abf` BI Pro ghi); Git diff chỉ `page.json` + `.pbi/cache.abf` nếu mô hình đổi | ☐ Đạt ☐ Lỗi |
    | `pbip-nocache/cvproj.pbip` | Desktop: File ▸ Open | Mở không lỗi; trang "BI Pro không cache"; Financials có 1 dòng (đã thêm vào truy vấn vì BI Pro chưa lưu được bảng rỗng); kiểm Desktop đọc `cache.abf` do BI Pro ghi | ☐ Đạt ☐ Lỗi |
    | `dot4-loaded.pbix` | Desktop: File ▸ Open | Mở không lỗi; 3 bảng T_ParamFiltered/T_EnteredData/T_ParamScaled có dữ liệu như khi Desktop Load 200/North; Transform data ▸ Edit parameters thấy 200 và North | ☐ Đạt ☐ Lỗi |
    | `dot4-bipro.pbit` | Desktop: File ▸ Open | Hộp tham số hiện (pMinAmount danh sách, pRegion trống); Load 200/North ra cùng dữ liệu | ☐ Đạt ☐ Lỗi |
    | `Nhom6_work.pptx` | PowerPoint Mac | Không hộp Repair; mỗi trang báo cáo là một slide; có ghi chú | ☐ Đạt ☐ Lỗi |

    Điểm `[SUY ĐOÁN]` cần kiểm thêm trong Desktop: nhập lại cùng guid (không nhân đôi gói), gỡ gói khi xoá visual cuối, tiêu đề cửa sổ dự án, Desktop có đọc `cache.abf` do BI Pro ghi.
    """
}

