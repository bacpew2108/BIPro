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

    // MARK: specs/025 T029 — cổng SC-002: nhóm tính toán thật

    static let calcGroupSteps = PhaseP2Fixtures.evidence.appendingPathComponent("vm/calcgroup-steps")

    /// Dòng tệp đổi so với bản gốc (ngoài `.pbi/`), như hai cổng trên.
    static func changedLines(original: URL, project: URL) -> [String] {
        var lines: [String] = []
        for rel in Set(PBIPReader.files(under: original)).union(PBIPReader.files(under: project)).sorted()
            where !rel.contains("/.pbi/") && !rel.hasSuffix(".pbix") {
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
        return lines
    }

    /// Bảng kết quả DAX thành các dòng `a | b | c`.
    static func rows(_ state: DocumentState, _ query: String) async throws -> [String] {
        let result = try await state.workspace.daxEngine().execute(query)
        return (result.tables.first?.rows ?? []).map { "| " + $0.map { "\($0)" }.joined(separator: " | ") + " |" }
    }

    @Test("Sinh cổng 025: .pbip và .pbix có nhóm như 07-group2, tệp dạng cũ đã chuyển; kèm CHECKLIST-025.md")
    func generateCalcGroupGate() async throws {
        guard ProcessInfo.processInfo.environment["BIPRO_P3_GATE"] == "1" else { return }
        let fm = FileManager.default
        let project = Self.outputDir.appendingPathComponent("pbip-calcgroup", isDirectory: true)
        let pbixOut = Self.outputDir.appendingPathComponent("calcgroup.pbix")
        let legacyOut = Self.outputDir.appendingPathComponent("legacy-converted.pbix")
        for url in [project, pbixOut, legacyOut] { try? fm.removeItem(at: url) }
        try fm.createDirectory(at: Self.outputDir, withIntermediateDirectories: true)

        // 1. Dự án Desktop 02-items, rồi các thao tác của bước 05–07 (đổi tên, sửa mục, precedence, nhóm thứ hai) qua DocumentState.
        let start = Self.calcGroupSteps.appendingPathComponent("02-items/cvproj.pbip")
        let pbip = try PhaseP2Fixtures.copyProject(start)
        try? fm.removeItem(at: pbip.deletingLastPathComponent().appendingPathComponent("cvproj.pbix"))
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        defer { PBIPOpener.discard(opened.workingURL) }
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        typealias Item = ModelMetadata.CalculationItemDefinition
        let share = "DIVIDE(SELECTEDMEASURE(), CALCULATE(SELECTEDMEASURE(), ALL(Financials)))"
        #expect(state.upsertCalculationGroup(previousName: "Calculation group", group: ModelMetadata.CalculationGroupDefinition(
            tableName: "Scenario", columnName: "Scenario", precedence: 10, items: [
                Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
                Item(name: "Share", expression: share, ordinal: 1, formatStringExpression: "\"0.00%\""),
                Item(name: "Double", expression: "SELECTEDMEASURE() * 3", ordinal: 2),
            ])) == nil)
        #expect(state.upsertCalculationGroup(previousName: nil, group: ModelMetadata.CalculationGroupDefinition(
            tableName: "Scale", columnName: "Scale", precedence: 11,
            items: [Item(name: "Thousands", expression: "SELECTEDMEASURE() / 1000", ordinal: 0)])) == nil)
        try state.saveToPBIPProject()
        #expect(state.pbip.lastRewritten.isEmpty)
        try fm.copyItem(at: pbip.deletingLastPathComponent(), to: project)
        try state.currentPBIXBytes().write(to: pbixOut)
        let lines = Self.changedLines(original: Self.calcGroupSteps.appendingPathComponent("07-group2"), project: project)
        let scenario = try await Self.rows(state, "EVALUATE SUMMARIZECOLUMNS('Scenario'[Scenario], 'Scale'[Scale], \"v\", [Total Sales]) ORDER BY 'Scenario'[Scenario]")
        let plain = try await Self.rows(state, "EVALUATE SUMMARIZECOLUMNS('Scenario'[Scenario], \"v\", [Total Sales]) ORDER BY 'Scenario'[Scenario]")

        // 2. Tệp dạng cũ (bảng nạp + chú thích BIPro_CalculationGroups như 0.5.3) trên Financials của pbip-desktop, mở rồi Lưu thành.
        let desktop = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
        let base = try await PBIPOpener.open(pbipURL: desktop)
        defer { PBIPOpener.discard(base.workingURL) }
        let group = ModelMetadata.CalculationGroupDefinition(tableName: "Time Calc", columnName: "Calculation", precedence: 5, items: [
            Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
            Item(name: "Double", expression: "SELECTEDMEASURE() * 2", ordinal: 1, formatStringExpression: "\"#,##0\""),
        ])
        var add = PBIXChanges()
        add.modelEdits.append(.addTable(NewTable(name: group.tableName, columns: [
            NewTableColumn(name: group.columnName, values: .string(group.items.map(\.name))),
            NewTableColumn(name: "Ordinal", values: .int64(group.items.map { Int64($0.ordinal) })),
        ])))
        add.modelEdits.append(.setModelAnnotation(name: ModelMetadata.CalculationGroupDefinition.annotationKey,
                                                  value: String(decoding: try JSONEncoder().encode([group]), as: UTF8.self)))
        let legacyURL = Self.outputDir.appendingPathComponent("legacy-source.pbix")
        try PBIXWriter.build(source: base.workingURL, changes: add).data.write(to: legacyURL)
        defer { try? fm.removeItem(at: legacyURL) }
        let legacyState = DocumentState(workspace: try Workspace(data: try Data(contentsOf: legacyURL)), fileName: "legacy-source.pbix", fileURL: legacyURL)
        #expect(legacyState.layout.hasLegacyCalculationGroups)
        try DocumentSaver.save(editor: legacyState.layout, source: legacyURL, to: legacyOut, expectedStamp: nil, readOnlyRoots: [],
                               backupDirectory: Self.outputDir)
        let converted = try Workspace(data: try Data(contentsOf: legacyOut))
        #expect(converted.metadata?.legacyCalculationGroupTables.isEmpty == true)
        let legacyRows = try await Self.rows(legacyState, "EVALUATE SUMMARIZECOLUMNS('Time Calc'[Calculation], \"v\", [Total Sales]) ORDER BY 'Time Calc'[Calculation]")

        let checklist = """
        # Cổng SC-002 (specs/025): Desktop 2.160 mở nhóm tính toán do BI Pro ghi

        ## 1. `pbip-calcgroup/cvproj.pbip` và `calcgroup.pbix`

        Bản chép `docs/phase-p-evidence/vm/calcgroup-steps/02-items`. BI Pro đổi tên nhóm thành `Scenario` (cột `Scenario`), sửa
        `Double` thành `SELECTEDMEASURE() * 3`, precedence 10, thêm nhóm `Scale` (precedence 11, mục `Thousands` =
        `SELECTEDMEASURE() / 1000`), rồi lưu dự án. `calcgroup.pbix` là cùng nội dung lưu thành `.pbix`.

        Tệp dự án khác bản Desktop `07-group2` (ngoài `.pbi/`; rỗng là trùng byte):

        \(lines.isEmpty ? "- (không có)" : lines.joined(separator: "\n"))

        Số BI Pro, `SUMMARIZECOLUMNS('Scenario'[Scenario], "v", [Total Sales])`:

        \(plain.joined(separator: "\n"))

        Theo `Scenario` × `Scale`:

        \(scenario.joined(separator: "\n"))

        - [ ] Mở `pbip-calcgroup/cvproj.pbip`: không hộp lỗi, không dải "cần làm mới".
        - [ ] Model view: `Scenario` và `Scale` là nhóm tính toán; mục `Current`, `Share`, `Double` đúng thứ tự, biểu thức, chuỗi
              định dạng `"0.00%"` của `Share`; precedence 10 và 11.
        - [ ] Matrix: hàng `Scenario[Scenario]`, giá trị `Total Sales`: cùng số như trên. Thêm `Scale` vào cột: cùng số.
        - [ ] Mở `calcgroup.pbix`: như hai ý trên.
        - [ ] Lưu trong Desktop (Ctrl+S), chép về, so với bản BI Pro: ghi các dòng Desktop viết khác.

        ## 2. `legacy-converted.pbix`

        Tệp có nhóm dạng cũ của BI Pro 0.5.3 (bảng nạp `Time Calc` + chú thích `BIPro_CalculationGroups`) trên Financials của
        `pbip-desktop`, mở bằng BI Pro rồi Lưu thành, không sửa gì.

        Số BI Pro trước khi chuyển, `SUMMARIZECOLUMNS('Time Calc'[Calculation], "v", [Total Sales])`:

        \(legacyRows.joined(separator: "\n"))

        - [ ] Mở `legacy-converted.pbix`: không hộp lỗi; Model view thấy `Time Calc` là nhóm tính toán (mục `Current`, `Double`).
        - [ ] Matrix theo `'Time Calc'[Calculation]` cho cùng số như trên; `Double` hiện định dạng `#,##0`.
        """
        try checklist.write(to: Self.outputDir.appendingPathComponent("CHECKLIST-025.md"), atomically: true, encoding: .utf8)
        print(checklist)
    }
}

