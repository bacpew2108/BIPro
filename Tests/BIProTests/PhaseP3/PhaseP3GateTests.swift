import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Cổng SC-003 của specs/023: dự án Desktop sửa bằng BI Pro, để mở bằng Power BI Desktop 2.160 trên VM.
/// Chỉ chạy khi `BIPRO_P3_GATE=1`; ghi vào `build/p3-out/gate/`.
@Suite("Phase P3 — Cổng .pbip giữ TMDL")
@MainActor
struct PhaseP3GateTests {
    static let outputDir = PhaseP2Fixtures.repoRoot.appendingPathComponent("build/p3-out/gate", isDirectory: true)

    @Test("Sinh dự án cổng: thêm Test Measure, đổi formatString của Total Profit, lưu; kèm CHECKLIST.md")
    func generateGate() async throws {
        guard ProcessInfo.processInfo.environment["BIPRO_P3_GATE"] == "1" else { return }
        let fm = FileManager.default
        try? fm.removeItem(at: Self.outputDir.appendingPathComponent("pbip", isDirectory: true))
        try fm.createDirectory(at: Self.outputDir, withIntermediateDirectories: true)

        let pbip = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        defer { PBIPOpener.discard(opened.workingURL) }
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        let editor = try #require(state.modelEditor)
        #expect(editor.apply([
            .addMeasure(NewMeasure(table: "Financials", name: "Test Measure", expression: "[Total Sales] * 2")),
            .updateMeasure(table: "Financials", name: "Total Profit", patch: MeasurePatch(formatString: .set("$#,0.00"))),
        ]) == nil)
        try state.saveToPBIPProject()
        #expect(state.pbip.lastRewritten.isEmpty)

        let result = try await state.workspace.daxEngine().execute(#"EVALUATE ROW("Test Measure", [Test Measure], "Total Sales", [Total Sales])"#)
        let row = try #require(result.tables.first?.rows.first)
        let values = row.map { "\($0)" }

        let project = Self.outputDir.appendingPathComponent("pbip", isDirectory: true)
        try fm.copyItem(at: pbip.deletingLastPathComponent(), to: project)

        // Tệp đổi so với bản Desktop gốc (ngoài `.pbi/`), kèm các dòng khác nhau của tệp TMDL.
        let original = PhaseP2Fixtures.pbipDesktop.deletingLastPathComponent()
        var lines: [String] = []
        for rel in Set(PBIPReader.files(under: original)).union(PBIPReader.files(under: project)).sorted() where !rel.contains("/.pbi/") {
            let a = try? Data(contentsOf: original.appendingPathComponent(rel)), b = try? Data(contentsOf: project.appendingPathComponent(rel))
            guard a != b else { continue }
            lines.append("- `\(rel)`")
            guard rel.hasSuffix(".tmdl"), let a, let b else { continue }
            let old = TMDLDocumentTree.splitKeepingTerminators(String(decoding: a, as: UTF8.self))
            let new = TMDLDocumentTree.splitKeepingTerminators(String(decoding: b, as: UTF8.self))
            for line in new where !old.contains(line) {
                lines.append("  - thêm/đổi: `\(line.trimmingCharacters(in: .newlines).replacingOccurrences(of: "\t", with: "→"))`")
            }
            for line in old where !new.contains(line) {
                lines.append("  - bỏ: `\(line.trimmingCharacters(in: .newlines).replacingOccurrences(of: "\t", with: "→"))`")
            }
        }

        let checklist = """
        # Cổng SC-003 (specs/023): Desktop 2.160 mở dự án BI Pro đã sửa

        Dự án: `pbip/cvproj.pbip` (bản chép `docs/phase-p-evidence/vm/pbip-desktop`). BI Pro đã thêm measure
        `Test Measure = [Total Sales] * 2` và đổi `formatString` của `Total Profit` thành `$#,0.00`, rồi lưu.

        Số đo của BI Pro: `Test Measure` = \(values.first ?? "?"), `Total Sales` = \(values.dropFirst().first ?? "?").

        ## Tệp đổi so với bản Desktop gốc

        \(lines.joined(separator: "\n"))

        ## Kiểm trên Desktop 2.160

        - [ ] Mở `pbip/cvproj.pbip`: không hộp lỗi, không dải "cần làm mới" (calculated objects need to be refreshed).
        - [ ] Financials có dữ liệu (480 dòng); cột Date còn phân cấp ngày tự động.
        - [ ] DAX `EVALUATE ROW("v", [Test Measure])` cho cùng số với BI Pro ở trên.
        - [ ] `Total Profit` hiển thị định dạng `$#,0.00`.
        - [ ] Lưu trong Desktop (Ctrl+S), chép về, so với bản BI Pro: ghi các dòng Desktop viết khác.
        """
        try checklist.write(to: Self.outputDir.appendingPathComponent("CHECKLIST.md"), atomically: true, encoding: .utf8)
        print(checklist)
    }

    // MARK: specs/024 T028 — cổng SC-004: truy vấn, tham số trong TMDL

    static let paramsGolden = PhaseP2Fixtures.evidence.appendingPathComponent("vm/pbip-params-steps/03-query-add/cvproj.pbip")
    static let countriesSorted = "let\n    Source = Financials,\n    Countries = Table.Distinct(Table.SelectColumns(Source, {\"Country\"})),\n"
        + "    Sorted = Table.Sort(Countries, {{\"Country\", Order.Ascending}})\nin\n    Sorted"

    @Test("Sinh dự án cổng 024: đổi Threshold, thêm tham số Limit, sửa Countries trên pbip-params, lưu; kèm CHECKLIST-024.md")
    func generateParamsGate() async throws {
        guard ProcessInfo.processInfo.environment["BIPRO_P3_GATE"] == "1" else { return }
        let fm = FileManager.default
        let project = Self.outputDir.appendingPathComponent("pbip-params", isDirectory: true)
        try? fm.removeItem(at: project)
        try fm.createDirectory(at: Self.outputDir, withIntermediateDirectories: true)

        let pbip = try PhaseP2Fixtures.copyProject(Self.paramsGolden)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        defer { PBIPOpener.discard(opened.workingURL) }
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        let editor = try #require(state.modelEditor)
        #expect(editor.apply([
            .setQuery(name: "Threshold", expression: #"20 meta [IsParameterQuery=true, Type="Number", IsParameterQueryRequired=true]"#),
            .setQuery(name: "Limit", expression: #"100 meta [IsParameterQuery=true, Type="Number", IsParameterQueryRequired=true]"#,
                      description: "Row limit"),
            .setQuery(name: "Countries", expression: Self.countriesSorted),
        ]) == nil)
        try state.saveToPBIPProject()
        #expect(state.pbip.lastRewritten.isEmpty)
        try fm.copyItem(at: pbip.deletingLastPathComponent(), to: project)

        let definition = "cvproj.SemanticModel/definition/"
        let original = Self.paramsGolden.deletingLastPathComponent()
        var lines: [String] = []
        for rel in Set(PBIPReader.files(under: original)).union(PBIPReader.files(under: project)).sorted() where !rel.contains("/.pbi/") {
            let a = try? Data(contentsOf: original.appendingPathComponent(rel)), b = try? Data(contentsOf: project.appendingPathComponent(rel))
            guard a != b else { continue }
            lines.append("- `\(rel)`")
            guard rel.hasSuffix(".tmdl"), let a, let b else { continue }
            let old = TMDLDocumentTree.splitKeepingTerminators(String(decoding: a, as: UTF8.self))
            let new = TMDLDocumentTree.splitKeepingTerminators(String(decoding: b, as: UTF8.self))
            for line in new where !old.contains(line) {
                lines.append("  - thêm/đổi: `\(line.trimmingCharacters(in: .newlines).replacingOccurrences(of: "\t", with: "→"))`")
            }
            for line in old where !new.contains(line) {
                lines.append("  - bỏ: `\(line.trimmingCharacters(in: .newlines).replacingOccurrences(of: "\t", with: "→"))`")
            }
        }
        #expect(lines.contains("- `\(definition)expressions.tmdl`"))

        let checklist = """
        # Cổng SC-004 (specs/024): Desktop 2.160 mở dự án BI Pro có truy vấn, tham số đã sửa

        Dự án: `pbip-params/cvproj.pbip` (bản chép `docs/phase-p-evidence/vm/pbip-params-steps/03-query-add`). BI Pro đã đổi
        `Threshold` 10 → 20, thêm tham số `Limit` = 100 (Decimal Number, bắt buộc, mô tả "Row limit"), thêm bước `Sorted` vào
        `Countries`, rồi lưu.

        ## Tệp đổi so với bản Desktop gốc

        \(lines.joined(separator: "\n"))

        ## Kiểm trên Desktop 2.160

        - [ ] Mở `pbip-params/cvproj.pbip`: không hộp lỗi, không dải "cần làm mới".
        - [ ] Transform data ▸ Manage Parameters: `Threshold` = 20; `Limit` = 100, Decimal Number, bắt buộc, mô tả "Row limit";
              `Region` = North, danh sách North/South.
        - [ ] Power Query Editor: `Countries` trong thư mục `Helpers`, có bước `Sorted`; thứ tự truy vấn Financials, Threshold,
              Region, Countries, Limit.
        - [ ] Financials có dữ liệu (480 dòng).
        - [ ] Lưu trong Desktop (Ctrl+S), chép về, so với bản BI Pro: ghi các dòng Desktop viết khác.
        """
        try checklist.write(to: Self.outputDir.appendingPathComponent("CHECKLIST-024.md"), atomically: true, encoding: .utf8)
        print(checklist)
    }
}
