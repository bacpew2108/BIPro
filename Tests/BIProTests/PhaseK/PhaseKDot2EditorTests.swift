@testable import BIPro
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing

@Suite("Phase K Đợt 2 (K3 + K4) — QueryEditorState, Dialogs, Ribbon & K4-01 PBIX")
@MainActor
struct PhaseKDot2EditorTests {
    @Test("K3-01: detectedColumnTypes dò đúng các kiểu từ bảng xem trước, cột toàn null → .any")
    func detectDataTypes() async throws {
        let editor = QueryEditorState()
        let q = QueryModel(
            name: "DetectFixture",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table({"Digits", "DecimalText", "DateText", "BoolText", "Mixed", "Empty"}, {{"001", "1.5", "2024-02-29", "true", "a", null}, {"002", "2.0", "2025-01-01", "false", "123", null}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(q, base: nil)
        editor.selectQuery(q.id)
        await editor.previewSettled()

        let cols = ["Digits", "DecimalText", "DateText", "BoolText", "Mixed", "Empty"]
        let detected = try #require(await editor.detectedColumnTypes(columns: cols))
        #expect(detected == [
            ColumnTypeChange(column: "Digits", type: .wholeNumber),
            ColumnTypeChange(column: "DecimalText", type: .decimal),
            ColumnTypeChange(column: "DateText", type: .date),
            ColumnTypeChange(column: "BoolText", type: .logical),
            ColumnTypeChange(column: "Mixed", type: .text),
            ColumnTypeChange(column: "Empty", type: .any),
        ])

        #expect(editor.perform(.detectType(detected)) == .applied)
        #expect(editor.selectedQuery?.steps.last?.expression.contains("{\"Empty\", type any}") == true)
    }

    @Test("K3-02: MergeColumnsDialogModel trùng tên không phân biệt hoa thường (q vs Q → q.1) và coercion non-text")
    func mergeColumnsDialogModel() {
        var model = MergeColumnsDialogModel(
            columns: ["B", "N"],
            allColumns: ["A", "B", "N", "Q"],
            columnTypes: ["A": .string, "B": .string, "N": .double, "Q": .integer],
            keepSourceColumns: false
        )
        model.preset = .custom
        model.customSeparator = "x"
        model.newColumnName = "q"
        let cmd = model.command()
        #expect(cmd == .mergeColumns(columns: ["B", "N"], separator: "x", outputName: "q.1", nonTextColumns: ["N"], keepSourceColumns: false))

        model.keepSourceColumns = true
        model.preset = .none
        model.newColumnName = "Merged"
        let addCmd = model.command()
        #expect(addCmd == .mergeColumns(columns: ["B", "N"], separator: "", outputName: "Merged", nonTextColumns: ["N"], keepSourceColumns: true))
    }

    @Test("K3-05: SplitByDelimiterDialogModel dò số cột (mẫu sạch vs có lỗi → 2), Rows, ký tự đặc biệt và Undo 1 lần")
    func splitByDelimiterDialogAndSingleUndo() async throws {
        // Mẫu sạch 3 phần → dò 3 cột; mẫu có ô lỗi → rơi về 2 cột (REA SplitColumnByDelimiterFormula)
        let cleanModel = SplitByDelimiterDialogModel(
            column: "A", allColumns: ["A", "B"], sampleValues: ["a,b,c", "x,y"], sampleHasErrors: false
        )
        #expect(cleanModel.inferredColumnCount == 3)
        let errModel = SplitByDelimiterDialogModel(
            column: "A", allColumns: ["A", "B"], sampleValues: ["a,b,c", nil], sampleHasErrors: true
        )
        #expect(errModel.inferredColumnCount == 2)

        var specialModel = SplitByDelimiterDialogModel(column: "A", allColumns: ["A"], sampleValues: ["a{b{c"])
        specialModel.preset = .custom
        specialModel.customDelimiter = "{"
        specialModel.insertSpecialCharacter(.tab)
        specialModel.quoteStyle = .none
        #expect(specialModel.resolvedDelimiter == "{\t")

        // Undo 1 lần gỡ cả 2 bước (Split + Changed Type)
        let editor = QueryEditorState()
        let q = QueryModel(
            name: "SplitQ",
            steps: [QueryStep(name: "Source", expression: #"#table(type table [A=text], {{"a,b,c"}, {"d,e"}})"#, kind: StepKind.source)],
            enableLoad: true, lockedStepCount: 0
        )
        editor.addQuery(q, base: nil)
        editor.selectQuery(q.id)
        var rowModel = SplitByDelimiterDialogModel(column: "A", allColumns: ["A"], sampleValues: ["a,b,c"])
        rowModel.target = .rows
        let cmd = try #require(rowModel.command())
        #expect(editor.perform(cmd) == .applied)
        #expect(editor.selectedQuery?.steps.count == 3)
        editor.undo()
        #expect(editor.selectedQuery?.steps.count == 1)
    }

    @Test("K3-07 & K4-02/03/06: IndexCustom, NumericOperandDialogModel validation và Group By All Rows")
    func indexNumericAndGroupByModels() {
        var idx = IndexCustomDialogModel(startingIndexText: "1.5", incrementText: "1")
        #expect(!idx.isValid)
        idx = IndexCustomDialogModel(startingIndexText: "1", incrementText: "0")
        #expect(idx.isValid && idx.command() == .addIndexColumn(start: 1, step: 0))

        // Add Column Standard với chế độ Use values in a column
        var std = NumericOperandDialogModel(
            kind: .arithmetic(.add), column: "N", allColumns: ["N", "Q"], numericColumns: ["N", "Q"], isAddColumn: true
        )
        #expect(!std.isValid)
        std.mode = .column
        std.selectedOperandColumn = "Q"
        #expect(std.command() == .numberArithmetic(column: "N", operation: .add, operands: [.column("Q")], output: .add(name: "Addition")))

        // Round nhận số âm (-1), từ chối số lẻ
        var rnd = NumericOperandDialogModel(kind: .round, column: "N", allColumns: ["N"], isAddColumn: true)
        rnd.valueText = "1.5"
        #expect(!rnd.isValid)
        rnd.valueText = "-1"
        #expect(rnd.command() == .numberUnary(columns: ["N"], operation: .round(digits: -1), output: .add(name: "Round")))

        // Group By All Rows
        var grp = GroupByDialogModel(
            allColumns: [QueryColumnInfo(name: "B", type: .string), QueryColumnInfo(name: "N", type: .double)],
            initialSelectedColumns: ["B"]
        )
        grp.basicOperation = .allRows(sourceColumns: [])
        let gCmd = grp.command()
        if case .groupBy(let keys, let aggs)? = gCmd, case .allRows(let schema) = aggs.first?.operation {
            #expect(keys == ["B"])
            #expect(schema.map(\.name) == ["B", "N"])
        } else {
            Issue.record("GroupByDialogModel phải sinh .allRows mang schema nguồn")
        }
    }

    @Test("26 nút Ribbon Đợt 2 đều được bật trong PQRibbonCatalog và menu nhiều cột có Merge Columns trước Sum/Product")
    func ribbon26ButtonsAndContextMenuOrder() {
        let dot2IDs = [
            "transform.transpose", "transform.countRows", "transform.detectType", "transform.rename", "transform.convertToList",
            "transform.mergeColumns", "transform.parse",
            "transform.statistics", "transform.standard", "transform.scientific", "transform.trigonometry", "transform.rounding", "transform.information",
            "transform.time", "transform.duration",
            "add.format", "add.mergeColumns", "add.parse",
            "add.statistics", "add.standard", "add.scientific", "add.trigonometry", "add.rounding", "add.information",
            "add.time", "add.duration",
        ]
        let byID = Dictionary(uniqueKeysWithValues: PQRibbonCatalog.allItems.map { ($0.id, $0) })
        for id in dot2IDs {
            let item = try! #require(byID[id], "Thiếu nút Ribbon \(id)")
            #expect(item.disabledReason == nil, "Nút \(id) vẫn đang unsupported")
        }

        // Quy tắc bật/mờ Statistics & Standard theo số cột số
        let oneNum = QueryRibbonContext(selectedColumns: ["N"], columnTypes: ["N": .double, "Q": .integer], allColumns: ["N", "Q"])
        #expect(QueryRibbonCommand.statSum.isEnabled(context: oneNum))
        #expect(!QueryRibbonCommand.addStatSum.isEnabled(context: oneNum))
        let twoNum = QueryRibbonContext(selectedColumns: ["N", "Q"], columnTypes: ["N": .double, "Q": .integer], allColumns: ["N", "Q"])
        #expect(!QueryRibbonCommand.statSum.isEnabled(context: twoNum))
        #expect(QueryRibbonCommand.addStatSum.isEnabled(context: twoNum))
        #expect(QueryRibbonCommand.addStdSubtract.isEnabled(context: twoNum))
        #expect(!QueryRibbonCommand.addStdPercentage.isEnabled(context: twoNum))
        #expect(QueryRibbonCommand.addSciPower.isEnabled(context: twoNum))
        #expect(!QueryRibbonCommand.addSciAbs.isEnabled(context: twoNum))

        // Menu nhiều cột: mergeColumns đứng trước sum và product
        let menu = GridContextMenuCatalog.headerMenu(clickedColumn: "N", context: twoNum)
        let ids = menu.map(\.id)
        let mergeIdx = try! #require(ids.firstIndex(of: "mergeColumns"))
        let sumIdx = try! #require(ids.firstIndex(of: "sum"))
        let prodIdx = try! #require(ids.firstIndex(of: "product"))
        #expect(mergeIdx < sumIdx && sumIdx < prodIdx)
    }

    @Test("K4-01: Time, Duration, DateTimeZone nạp vào mô hình, lưu PBIX và mở lại giữ đúng kiểu và định dạng Desktop")
    func temporalTypesModelAndPBIXRoundTrip() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k401-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let blankData = try NewDocument.blank()
        let blankURL = dir.appendingPathComponent("blank.pbix")
        try blankData.write(to: blankURL)

        let doc = DocumentState(workspace: try Workspace(data: blankData), fileName: "blank.pbix", fileURL: blankURL)
        let modelEditor = try #require(doc.modelEditor)
        let editor = QueryEditorState()

        let q = QueryModel(
            name: "Temporal",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table(type table [ID=Int64.Type, T=nullable time, Span=nullable duration, Z=nullable datetimezone], {{1, #time(13, 0, 0), #duration(1, 2, 3, 4.5), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, #time(0, 0, 0), -#duration(0, 12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, null, null, null}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(q, base: nil)
        editor.selectQuery(q.id)
        let applyErr = await editor.closeAndApply(to: modelEditor, existingTableNames: doc.existingTableNames)
        #expect(applyErr == nil)

        let outURL = dir.appendingPathComponent("k401.pbix")
        let outcome = try DocumentSaver.saveUntitled(
            editor: doc.layout,
            source: blankURL,
            to: outURL,
            readOnlyRoots: [],
            backupDirectory: dir.appendingPathComponent("backups")
        )
        #expect(outcome.didWrite)
        let saved = try Data(contentsOf: outURL)
        let reopened = try Workspace(data: saved)
        let meta = try #require(reopened.metadata)

        let tMeta = meta.columns.first { $0.tableName == "Temporal" && $0.name == "T" }
        let spanMeta = meta.columns.first { $0.tableName == "Temporal" && $0.name == "Span" }
        let zMeta = meta.columns.first { $0.tableName == "Temporal" && $0.name == "Z" }
        #expect(tMeta?.dataType == .dateTime)
        #expect(tMeta?.formatString == "Long Time")
        #expect(spanMeta?.dataType == .double)
        #expect(spanMeta?.formatString == nil)
        #expect(zMeta?.dataType == .dateTime)
        #expect(zMeta?.formatString == "General Date")

        // Giá trị DateTimeZone ở mô hình là ngày giờ cục bộ ghi trong giá trị (+07:00 và +00:00 cùng ngày giờ 2025-01-02 03:04:05)
        let decoded = try reopened.table("Temporal")
        let zCol = try #require(decoded.first { $0.name == "Z" })
        #expect(zCol[0] == zCol[1])
        if case .dateTime(let serial) = zCol[0] {
            let expected = try #require(MTemporalModelConverter.dateTimeZoneLocalSerial("2025-01-02 03:04:05 +00:00"))
            #expect(abs(serial - expected) < 1e-9)
        } else {
            Issue.record("Cột Z trong mô hình phải là .dateTime")
        }
        let spanCol = try #require(decoded.first { $0.name == "Span" })
        if case .double(let d0) = spanCol[0], case .double(let d1) = spanCol[1] {
            #expect(abs(d0 - 1.08546875) < 1e-9)
            #expect(abs(d1 - (-0.5)) < 1e-9)
        } else {
            Issue.record("Cột Span trong mô hình phải là .double")
        }
    }
}
