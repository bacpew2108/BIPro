@testable import BIPro
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing

/// Sinh tệp `.pbix` tổng hợp mọi tính năng Phase K Đợt 3 (K1-01..K1-04, K5-01..K5-04)
/// và xuất bảng kỳ vọng `.tsv` (khớp định dạng `compare.py`) khi đặt biến môi trường `BIPRO_DOT3_DESKTOP_OUT`.
@Suite("Phase K Đợt 3 — Sinh PBIX đối chiếu Power BI Desktop")
@MainActor
struct PhaseKDot3DesktopPBIXTests {

    private func formatTSV(_ table: TableData) -> String {
        var lines: [String] = []
        lines.append(table.columns.map(\.name).joined(separator: "\t"))
        for row in 0..<table.rowCount {
            var cells: [String] = []
            for col in 0..<table.columns.count {
                switch table.value(row: row, column: col) {
                case .blank:
                    cells.append("NULL")
                case .integer(let i):
                    cells.append("n:\(i)")
                case .double(let d):
                    cells.append("n:\(d)")
                case .currency(let raw):
                    cells.append("n:\(Double(raw) / 10000.0)")
                case .boolean(let b):
                    cells.append("b:\(b ? "True" : "False")")
                case .dateTime(let serial):
                    cells.append("d:\(serial)")
                case .string(let s):
                    cells.append("s:\(s)")
                }
            }
            lines.append(cells.joined(separator: "\t"))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    @Test("Sinh tệp dot3.pbix đầy đủ K1 + K5 và xuất TSV đối chiếu Desktop")
    func generateDot3DesktopPBIX() async throws {
        let outEnv = ProcessInfo.processInfo.environment["BIPRO_DOT3_DESKTOP_OUT"]
        let dir: URL
        let cleanup: Bool
        if let outEnv, !outEnv.isEmpty {
            dir = URL(fileURLWithPath: outEnv, isDirectory: true)
            cleanup = false
        } else {
            dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-dot3-desktop-\(UUID().uuidString)", isDirectory: true)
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

        // 1. Nhóm thư mục lồng (K1-02)
        let stagingID = try editor.createQueryGroup(name: "Staging").get()
        let rawID = try editor.createQueryGroup(name: "Raw", parentID: stagingID).get()
        let funcGroupID = try editor.createQueryGroup(name: "Functions").get()
        _ = try editor.setQueryGroupProperties(stagingID, name: "Staging", description: "Main staging folder").get()

        // 2. Bảng Orders: Conditional Column (K5-01) + chú thích bước (K1-03) + thuộc tính (K1-02)
        let orders = QueryModel(
            name: "Orders",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table({"ID", "Vendor", "Amount", "Target"}, {{1, "Power BI", 150, 100}, {2, "Microsft", 80, 100}, {3, "Apple", 30, 50}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(orders, base: nil)
        editor.selectQuery(orders.id)
        #expect(editor.perform(.changeType([ColumnTypeChange(column: "Vendor", type: .text)])) == .applied)
        let condCmd = StepCommand.conditionalColumn(
            name: "Tier",
            clauses: [
                ConditionalClause(column: "Amount", op: .greaterThanOrEqual, compareTo: .column("Target"), result: .literal(.text("Hit"))),
                ConditionalClause(column: "Amount", op: .greaterThanOrEqual, compareTo: .literal(.number(50)), result: .literal(.text("Mid")))
            ],
            otherwise: .literal(.text("Low"))
        )
        #expect(editor.perform(condCmd) == .applied)
        #expect(editor.setStepDescription(at: 2, to: "Phân hạng theo mục tiêu") == nil)
        _ = try editor.moveQuery(orders.id, toGroup: rawID).get()
        _ = try editor.setQueryProperties(
            QueryProperties(description: "Bảng đơn hàng chính", enableLoad: true, includeInRefresh: false),
            for: orders.id
        ).get()

        // 3. Bảng Lookup (Staging) cho Fuzzy Merge (K5-03)
        let lookup = QueryModel(
            name: "Lookup",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table({"Vendor", "Code"}, {{"powerbi", 10}, {"Microsoft", 20}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(lookup, base: nil)
        editor.selectQuery(lookup.id)
        #expect(editor.perform(.changeType([ColumnTypeChange(column: "Vendor", type: .text)])) == .applied)
        _ = try editor.moveQuery(lookup.id, toGroup: stagingID).get()

        // 4. Reference + Duplicate (K1-01)
        let refID = try editor.referenceQuery(orders.id).get()
        #expect(editor.renameQuery(refID, to: "RefOrders") == nil)
        editor.selectQuery(refID)
        #expect(editor.perform(.keepTopRows(2)) == .applied)

        // 5. Custom Function (K5-02) + Invoke Custom Function
        let fnHelper = QueryModel(
            name: "HelperCalc",
            steps: [QueryStep(name: "Source", expression: "x * 2 + 10", kind: StepKind.source)],
            enableLoad: false,
            lockedStepCount: 0
        )
        editor.addQuery(fnHelper, base: nil)
        let fnID = try editor.createFunction(
            from: fnHelper.id,
            name: "fnBonus",
            parameters: [QueryFunctionParameter(name: "x", sourceQuery: "")]
        ).get()
        _ = try editor.moveQuery(fnID, toGroup: funcGroupID).get()
        // Xoá truy vấn trung gian không dùng nữa (không có phụ thuộc)
        _ = try editor.deleteQuery(fnHelper.id).get()

        let invokeSrc = QueryModel(
            name: "T_InvokeFn",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table({"Item", "Qty"}, {{"A", 10}, {"B", 25}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(invokeSrc, base: nil)
        editor.selectQuery(invokeSrc.id)
        #expect(editor.invokeFunction(
            name: "Bonus",
            function: "fnBonus",
            arguments: [FunctionArgument(parameter: "x", value: .column("Qty"))]
        ) == .applied)

        // 6. Merge as New với Fuzzy Matching (K5-03) + Expand
        let fuzzyID = try editor.mergeAsNew(
            name: "T_FuzzyMerge",
            leftQuery: orders.id,
            rightQuery: lookup.id,
            leftKeys: ["Vendor"],
            rightKeys: ["Vendor"],
            kind: .leftOuter,
            newColumn: "Lookup",
            fuzzy: FuzzyMergeOptions(threshold: 0.8, ignoreCase: true, matchByCombiningTextParts: true)
        ).get()
        editor.selectQuery(fuzzyID)
        #expect(editor.perform(.expandColumn(column: "Lookup", names: ["Code"], prefixed: false)) == .applied)

        // 7. Append as New (K5-03)
        let partA = QueryModel(
            name: "PartA",
            steps: [QueryStep(name: "Source", expression: #"#table({"Name", "Val"}, {{"X", 1}, {"Y", 2}})"#, kind: StepKind.source)],
            enableLoad: false,
            lockedStepCount: 0
        )
        let partB = QueryModel(
            name: "PartB",
            steps: [QueryStep(name: "Source", expression: #"#table({"Name", "Val"}, {{"Z", 3}})"#, kind: StepKind.source)],
            enableLoad: false,
            lockedStepCount: 0
        )
        editor.addQuery(partA, base: nil)
        editor.addQuery(partB, base: nil)
        let appID = try editor.appendAsNew(name: "T_AppendNew", queries: [partA.id, partB.id]).get()
        _ = appID

        // 8. Column From Examples (K5-04)
        let exQuery = QueryModel(
            name: "T_Examples",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table({"First", "Last"}, {{"An", "Nguyen"}, {"Binh", "Tran"}, {"Chau", "Le"}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(exQuery, base: nil)
        editor.selectQuery(exQuery.id)
        await editor.previewSettled()
        let suggestedFormula = try #require(await editor.suggestFromExamples(
            columns: ["First", "Last"],
            examples: [ColumnExample(row: 0, result: .text("An Nguyen")), ColumnExample(row: 1, result: .text("Binh Tran"))]
        ))
        #expect(editor.perform(.addCustomColumn(name: "FullName", formula: suggestedFormula)) == .applied)

        // Apply & lưu PBIX
        let applyErr = await editor.closeAndApply(to: modelEditor, existingTableNames: [])
        #expect(applyErr == nil, "closeAndApply thất bại: \(applyErr ?? "")")

        let pbixURL = dir.appendingPathComponent("dot3.pbix")
        let outcome = try DocumentSaver.saveUntitled(
            editor: docState.layout,
            source: blankURL,
            to: pbixURL,
            readOnlyRoots: [],
            backupDirectory: dir.appendingPathComponent("backups")
        )
        #expect(outcome.didWrite)

        // Xuất bảng kỳ vọng TSV từ chính preview của các bảng bật Enable load
        let expectedDir = dir.appendingPathComponent("expected", isDirectory: true)
        try FileManager.default.createDirectory(at: expectedDir, withIntermediateDirectories: true)
        var loadedNames: [String] = []
        for q in editor.queries where q.enableLoad {
            editor.selectQuery(q.id)
            await editor.previewSettled()
            let table = try #require(editor.preview, "Không có preview cho \(q.name)")
            try formatTSV(table).write(to: expectedDir.appendingPathComponent("\(q.name).tsv"), atomically: true, encoding: .utf8)
            loadedNames.append(q.name)
        }
        try loadedNames.joined(separator: ",").write(to: dir.appendingPathComponent("tables.txt"), atomically: true, encoding: .utf8)
        #expect(loadedNames.count == 7)
    }
}
