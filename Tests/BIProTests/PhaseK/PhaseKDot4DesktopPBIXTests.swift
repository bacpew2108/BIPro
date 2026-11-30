@testable import BIPro
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing

/// Sinh tệp `.pbix` kiểm chứng Phase K Đợt 4 (K6-01 Tham số + K6-03 Enter Data + K7-03 Bảng chẩn đoán)
/// và xuất bảng kỳ vọng `.tsv` (khớp định dạng `compare.py`) khi đặt biến môi trường `BIPRO_DOT4_DESKTOP_OUT`.
@Suite("Phase K Đợt 4 — Sinh PBIX đối chiếu Power BI Desktop")
@MainActor
struct PhaseKDot4DesktopPBIXTests {

    private func formatTSV(_ table: TableData) -> String {
        var lines: [String] = []
        lines.append(table.columns.map(\.name).joined(separator: "\t"))
        for row in 0..<table.rowCount {
            var cells: [String] = []
            for col in 0..<table.columns.count {
                switch table.value(row: row, column: col) {
                case .blank: cells.append("NULL")
                case .integer(let i): cells.append("n:\(i)")
                case .double(let d): cells.append("n:\(d)")
                case .currency(let raw): cells.append("n:\(Double(raw) / 10000.0)")
                case .boolean(let b): cells.append("b:\(b ? "True" : "False")")
                case .dateTime(let serial): cells.append("d:\(serial)")
                case .string(let s): cells.append("s:\(s)")
                }
            }
            lines.append(cells.joined(separator: "\t"))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    @Test("Sinh tệp dot4.pbix đầy đủ tham số K6-01, Enter Data K6-03 và xuất TSV đối chiếu Desktop")
    func generateDot4DesktopPBIX() async throws {
        let outEnv = ProcessInfo.processInfo.environment["BIPRO_DOT4_DESKTOP_OUT"]
        let dir: URL
        let cleanup: Bool
        if let outEnv, !outEnv.isEmpty {
            dir = URL(fileURLWithPath: outEnv, isDirectory: true)
            cleanup = false
        } else {
            dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-dot4-desktop-\(UUID().uuidString)", isDirectory: true)
            cleanup = true
        }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { if cleanup { try? FileManager.default.removeItem(at: dir) } }

        let blankURL = dir.appendingPathComponent("blank.pbix")
        let blankData = try NewDocument.blank()
        try blankData.write(to: blankURL)

        let docState = DocumentState(workspace: try Workspace(data: blankData), fileName: "blank.pbix", fileURL: blankURL)
        let modelEditor = try #require(docState.modelEditor)
        let editor = QueryEditorState()

        // 1. K6-01: Tham số số (danh sách gợi ý + mặc định) và tham số văn bản
        _ = try editor.addParameter(QueryParameter(
            name: "pMinAmount",
            description: "Minimum order threshold",
            isRequired: true,
            type: .column(.decimal),
            suggestions: .list(values: ["50", "100", "200"], defaultValue: "100"),
            currentValue: "100"
        )).get()
        _ = try editor.addParameter(QueryParameter(
            name: "pRegion",
            description: "Target region filter",
            isRequired: true,
            type: .column(.text),
            suggestions: .anyValue,
            currentValue: "\"North\""
        )).get()

        // 2. T_ParamFiltered: truy vấn lọc và tính toán phụ thuộc 2 tham số
        let paramFiltered = QueryModel(
            name: "T_ParamFiltered",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table(type table [ID = Int64.Type, Region = text, Amount = number], {{1, "North", 80}, {2, "North", 120}, {3, "South", 250}, {4, "North", 300}})"#,
                    kind: StepKind.source
                ),
                QueryStep(
                    name: "Filtered Rows",
                    expression: "Table.SelectRows(Source, each [Amount] >= pMinAmount and [Region] = pRegion)",
                    kind: StepKind.custom
                ),
                QueryStep(
                    name: "Added OverThreshold",
                    expression: #"Table.AddColumn(#"Filtered Rows", "OverThreshold", each [Amount] - pMinAmount, type number)"#,
                    kind: StepKind.custom
                ),
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(paramFiltered, base: nil)

        // 3. T_EnteredData: tạo qua Enter Data trong Power Query Editor (K6-03)
        _ = try editor.addEnteredData(
            name: "T_EnteredData",
            columns: ["Code", "Qty", "Note"],
            rows: [["A1", "15", "First"], ["B2", "42", "Second"]]
        ).get()

        // 4. T_ParamScaled: dùng tham số ở bước tính cột & kiểm phụ thuộc chéo
        let paramScaled = QueryModel(
            name: "T_ParamScaled",
            steps: [
                QueryStep(name: "Source", expression: "T_EnteredData", kind: StepKind.source),
                QueryStep(
                    name: "Added Scaled",
                    expression: #"Table.AddColumn(Source, "Target", each [Qty] + pMinAmount, type number)"#,
                    kind: StepKind.custom
                ),
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(paramScaled, base: nil)

        // Apply & lưu PBIX
        let applyErr = await editor.closeAndApply(to: modelEditor, existingTableNames: [])
        #expect(applyErr == nil, "closeAndApply thất bại: \(applyErr ?? "")")

        let pbixURL = dir.appendingPathComponent("dot4.pbix")
        let outcome = try DocumentSaver.saveUntitled(
            editor: docState.layout,
            source: blankURL,
            to: pbixURL,
            readOnlyRoots: [],
            backupDirectory: dir.appendingPathComponent("backups")
        )
        #expect(outcome.didWrite)

        // Kiểm chứng mở lại PBIX đọc đủ 2 tham số và mô tả
        let reopenedWS = try Workspace(data: try Data(contentsOf: pbixURL))
        let reopenedMeta = try #require(reopenedWS.metadata)
        #expect(reopenedMeta.expressionBodies["pMinAmount"]?.contains("IsParameterQuery=true") == true)
        #expect(reopenedMeta.expressionBodies["pRegion"]?.contains("IsParameterQuery=true") == true)
        #expect(reopenedMeta.expressionDescriptions["pMinAmount"] == "Minimum order threshold")

        // Xuất TSV kỳ vọng cho 3 bảng nạp
        let expectedDir = dir.appendingPathComponent("expected", isDirectory: true)
        try FileManager.default.createDirectory(at: expectedDir, withIntermediateDirectories: true)
        var loadedNames: [String] = []
        for q in editor.queries where q.enableLoad {
            editor.selectQuery(q.id)
            await editor.previewSettled()
            let preview = try #require(editor.preview, "Không có preview cho \(q.name)")
            let modelTable = TableLoader.modelData(preview)
            try formatTSV(modelTable).write(to: expectedDir.appendingPathComponent("\(q.name).tsv"), atomically: true, encoding: .utf8)
            loadedNames.append(q.name)
        }
        try loadedNames.joined(separator: ",").write(to: dir.appendingPathComponent("tables.txt"), atomically: true, encoding: .utf8)
        #expect(loadedNames.count == 3)
    }
}
