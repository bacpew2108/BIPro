@testable import BIPro
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing

/// Sinh tệp `.pbix` tổng hợp mọi tính năng Phase K Đợt 2 (K3-01..K3-07, K4-01..K4-06)
/// và xuất bảng kỳ vọng `.tsv` (khớp định dạng `compare.py`) khi đặt biến môi trường `BIPRO_DOT2_DESKTOP_OUT`.
@Suite("Phase K Đợt 2 — Sinh PBIX đối chiếu Power BI Desktop")
@MainActor
struct PhaseKDot2DesktopPBIXTests {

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

    @Test("Sinh tệp dot2.pbix đầy đủ K3 + K4 (gồm K4-01 Time/Duration/DateTimeZone) và xuất TSV đối chiếu Desktop")
    func generateDot2DesktopPBIX() async throws {
        let outEnv = ProcessInfo.processInfo.environment["BIPRO_DOT2_DESKTOP_OUT"]
        let dir: URL
        let cleanup: Bool
        if let outEnv, !outEnv.isEmpty {
            dir = URL(fileURLWithPath: outEnv, isDirectory: true)
            cleanup = false
        } else {
            dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-dot2-desktop-\(UUID().uuidString)", isDirectory: true)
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

        // 1. K4-01: T_Temporal — Time, Duration, DateTimeZone round-trip với Tabular model
        let temporal = QueryModel(
            name: "T_Temporal",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: """
                    #table(
                        type table [ID = Int64.Type, T = nullable time, Span = nullable duration, Z = nullable datetimezone],
                        {
                            {1, #time(13, 0, 0), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)},
                            {2, #time(0, 0, 0), #duration(0, -12, 0, 0), #datetimezone(2025, 6, 7, 8, 9, 10, 0, 0)},
                            {3, #time(23, 59, 59), #duration(0, 0, 0, 0.5), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)},
                            {4, null, null, null}
                        }
                    )
                    """,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(temporal, base: nil)

        // 2. K3-01..K3-07: T_K3_Text — Prefix, Suffix, Add Format, Merge Columns (Add), Split Columns, Index Custom
        let k3Text = QueryModel(
            name: "T_K3_Text",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table(type table [First = text, Last = nullable text, Code = text, Pair = text], {{"An", "Nguyen", "01", "x-y"}, {"Binh", "Tran", "02", "p-q"}, {"Chau", null, "03", "m-n"}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(k3Text, base: nil)
        editor.selectQuery(k3Text.id)
        #expect(editor.perform(.addPrefix(column: "Code", prefix: "VN-", output: .add(name: "Prefixed"))) == .applied)
        #expect(editor.perform(.addSuffix(column: "Code", suffix: "-OK", output: .add(name: "Suffixed"))) == .applied)
        #expect(editor.perform(.format(.uppercase, columns: ["First"], output: .add(name: "FirstUpper"))) == .applied)
        #expect(editor.perform(.mergeColumns(columns: ["First", "Last"], separator: " ", outputName: "FullName", nonTextColumns: [], keepSourceColumns: true)) == .applied)
        #expect(editor.perform(.splitByDelimiter(column: "Pair", delimiter: "-", into: ["Pair.1", "Pair.2"], position: .everyOccurrence, quoteStyle: .csv, target: .columns)) == .applied)
        #expect(editor.perform(.addIndexColumn(start: 10, step: 5)) == .applied)

        // 3. K3-07: T_K3_SplitRows — Split by Delimiter into Rows
        let k3SplitRows = QueryModel(
            name: "T_K3_SplitRows",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table(type table [ID = Int64.Type, Tags = text], {{1, "red,blue"}, {2, "green"}, {3, "a,b,c"}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(k3SplitRows, base: nil)
        editor.selectQuery(k3SplitRows.id)
        #expect(editor.perform(.splitByDelimiter(column: "Tags", delimiter: ",", into: ["Tags"], position: .everyOccurrence, quoteStyle: .csv, target: .rows)) == .applied)

        // 4. K3-02: T_K3_GroupAllRows — Group By All Rows + Expand
        let k3Group = QueryModel(
            name: "T_K3_GroupAllRows",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table(type table [Dept = text, Emp = text, Sal = Int64.Type], {{"Sales", "An", 100}, {"Sales", "Binh", 150}, {"Eng", "Chau", 200}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(k3Group, base: nil)
        editor.selectQuery(k3Group.id)
        #expect(editor.perform(.groupBy(
            keys: ["Dept"],
            aggregates: [
                GroupAggregate(name: "RowCount", operation: .countRows),
                GroupAggregate(
                    name: "AllData",
                    operation: .allRows(sourceColumns: [
                        MTypeFieldExpr(name: "Dept", type: .nullable(.primitive("text"))),
                        MTypeFieldExpr(name: "Emp", type: .nullable(.primitive("text"))),
                        MTypeFieldExpr(name: "Sal", type: .nullable(.primitive("number"))),
                    ])
                ),
            ]
        )) == .applied)
        #expect(editor.perform(.expandColumn(column: "AllData", names: ["Emp", "Sal"], prefixed: false)) == .applied)

        // 5. K3-01: T_K3_Transpose — Transpose + Promote Headers
        let k3Transpose = QueryModel(
            name: "T_K3_Transpose",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table({"Col1", "Col2", "Col3"}, {{"Key", "K1", "K2"}, {"Val", "V1", "V2"}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(k3Transpose, base: nil)
        editor.selectQuery(k3Transpose.id)
        #expect(editor.perform(.transpose) == .applied)
        #expect(editor.perform(.promoteHeaders) == .applied)

        // 6. K3-06: T_K3_Parse — Parse JSON + Parse XML (lá đơn và thẻ lặp) rồi trích trường scalar
        let k3Parse = QueryModel(
            name: "T_K3_Parse",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table(type table [ID = Int64.Type, J = text, X = text, XM = text], {{1, "{""v"":10}", "<r><a>hello</a></r>", "<r><a>1</a><a>2</a></r>"}, {2, "{""v"":25}", "<r><a>world</a></r>", "<r><a>3</a><a>4</a></r>"}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(k3Parse, base: nil)
        editor.selectQuery(k3Parse.id)
        #expect(editor.perform(.parse(columns: ["J"], kind: .json, output: .add(name: "JParsed"))) == .applied)
        #expect(editor.perform(.parse(columns: ["X"], kind: .xml, output: .add(name: "XParsed"))) == .applied)
        #expect(editor.perform(.parse(columns: ["XM"], kind: .xml, output: .add(name: "XMParsed"))) == .applied)
        #expect(editor.perform(.addCustomColumn(name: "JsonVal", formula: "[JParsed][v]")) == .applied)
        #expect(editor.perform(.addCustomColumn(name: "XmlLeaf", formula: "[XParsed]{0}[a]")) == .applied)
        #expect(editor.perform(.addCustomColumn(name: "XmlMulti", formula: #"[XMParsed]{0}[Table]{0}[#"Element:Text"]"#)) == .applied)
        #expect(editor.perform(.removeColumns(["JParsed", "XParsed", "XMParsed"])) == .applied)
        #expect(editor.perform(.changeType([
            ColumnTypeChange(column: "JsonVal", type: .wholeNumber),
            ColumnTypeChange(column: "XmlLeaf", type: .text),
            ColumnTypeChange(column: "XmlMulti", type: .text),
        ])) == .applied)

        // 7. K4-02 & K4-03: T_K4_Numbers — Statistics (multi-col), Standard, Scientific, Trig, Rounding, Information
        let k4Num = QueryModel(
            name: "T_K4_Numbers",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"#table(type table [ID = Int64.Type, A = number, B = number, N = Int64.Type, R = number], {{1, 10.25, 4, 4, 0.5}, {2, -3.75, 2, 5, 0.0}, {3, 8.5, 5, 3, -0.5}})"#,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(k4Num, base: nil)
        editor.selectQuery(k4Num.id)
        #expect(editor.perform(.numberArithmetic(column: "A", operation: .add, operands: [.constant(2.5)], output: .add(name: "Add25"))) == .applied)
        #expect(editor.perform(.numberArithmetic(column: "A", operation: .multiply, operands: [.column("B")], output: .add(name: "ProdAB"))) == .applied)
        #expect(editor.perform(.numberArithmetic(column: "N", operation: .integerDivide, operands: [.constant(2)], output: .add(name: "IntDiv2"))) == .applied)
        #expect(editor.perform(.numberArithmetic(column: "N", operation: .modulo, operands: [.constant(3)], output: .add(name: "Mod3"))) == .applied)
        #expect(editor.perform(.numberArithmetic(column: "A", operation: .percentage, operands: [.constant(20)], output: .add(name: "Pct20"))) == .applied)
        #expect(editor.perform(.numberArithmetic(column: "B", operation: .percentOf, operands: [.constant(20)], output: .add(name: "PctOf20"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["A"], operation: .absolute, output: .add(name: "AbsA"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["B"], operation: .power(.constant(2)), output: .add(name: "Pow2"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["B"], operation: .squareRoot, output: .add(name: "SqrtB"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["N"], operation: .factorial, output: .add(name: "FactN"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["R"], operation: .sine, output: .add(name: "SinR"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["R"], operation: .cosine, output: .add(name: "CosR"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["R"], operation: .arcSine, output: .add(name: "AsinR"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["A"], operation: .roundUp, output: .add(name: "RoundUpA"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["A"], operation: .roundDown, output: .add(name: "RoundDownA"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["A"], operation: .round(digits: 1), output: .add(name: "Round1A"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["N"], operation: .isEven, output: .add(name: "EvenN"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["N"], operation: .isOdd, output: .add(name: "OddN"))) == .applied)
        #expect(editor.perform(.numberUnary(columns: ["A"], operation: .sign, output: .add(name: "SignA"))) == .applied)
        #expect(editor.perform(.numberStatistic(columns: ["A", "B"], statistic: .sum, output: .add(name: "SumAB"))) == .applied)
        #expect(editor.perform(.numberStatistic(columns: ["A", "B"], statistic: .average, output: .add(name: "AvgAB"))) == .applied)
        #expect(editor.perform(.numberStatistic(columns: ["A", "B"], statistic: .standardDeviation, output: .add(name: "StdAB"))) == .applied)

        // 8. K4-04, K4-05, K4-06: T_K4_TemporalOps — Date, Time, Duration extracts & scale (deterministic)
        let k4Temp = QueryModel(
            name: "T_K4_TemporalOps",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: """
                    #table(
                        type table [ID = Int64.Type, D = date, T = time, Span = duration],
                        {
                            {1, #date(2024, 2, 15), #time(9, 30, 45), #duration(2, 6, 30, 0)},
                            {2, #date(2025, 11, 5), #time(18, 5, 12), #duration(0, 12, 0, 30)}
                        }
                    )
                    """,
                    kind: StepKind.source
                )
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(k4Temp, base: nil)
        editor.selectQuery(k4Temp.id)
        #expect(editor.perform(.extractDate(column: "D", kind: .daysInMonth, newColumnName: "DaysInM")) == .applied)
        #expect(editor.perform(.extractDate(column: "D", kind: .startOfYear, newColumnName: "StartY")) == .applied)
        #expect(editor.perform(.extractDate(column: "D", kind: .endOfQuarter, newColumnName: "EndQ")) == .applied)
        #expect(editor.perform(.extractDate(column: "D", kind: .weekOfYear, newColumnName: "WeekY")) == .applied)
        #expect(editor.perform(.extractDate(column: "D", kind: .dayOfYear, newColumnName: "DayY")) == .applied)
        #expect(editor.perform(.extractDate(column: "D", kind: .dayOfWeek, newColumnName: "DayW")) == .applied)
        #expect(editor.perform(.extractTime(column: "T", kind: .hour, output: .add(name: "Hr"))) == .applied)
        #expect(editor.perform(.extractTime(column: "T", kind: .minute, output: .add(name: "Min"))) == .applied)
        #expect(editor.perform(.extractTime(column: "T", kind: .second, output: .add(name: "Sec"))) == .applied)
        #expect(editor.perform(.extractTime(column: "T", kind: .startOfHour, output: .add(name: "StartHr"))) == .applied)
        #expect(editor.perform(.extractDuration(column: "Span", kind: .days, output: .add(name: "DurDays"))) == .applied)
        #expect(editor.perform(.extractDuration(column: "Span", kind: .totalHours, output: .add(name: "TotalHr"))) == .applied)
        #expect(editor.perform(.scaleDuration(column: "Span", operation: .multiply, factor: 2, output: .add(name: "SpanX2"))) == .applied)

        // Apply & lưu PBIX
        let applyErr = await editor.closeAndApply(to: modelEditor, existingTableNames: [])
        #expect(applyErr == nil, "closeAndApply thất bại: \(applyErr ?? "")")

        let pbixURL = dir.appendingPathComponent("dot2.pbix")
        let outcome = try DocumentSaver.saveUntitled(
            editor: docState.layout,
            source: blankURL,
            to: pbixURL,
            readOnlyRoots: [],
            backupDirectory: dir.appendingPathComponent("backups")
        )
        #expect(outcome.didWrite)

        // K4-01 Kiểm chứng mở lại PBIX: metadata chuẩn Desktop (T=DateTime/Long Time, Span=Double/nil, Z=DateTime/General Date)
        let reopenedData = try Data(contentsOf: pbixURL)
        let reopenedWorkspace = try Workspace(data: reopenedData)
        let reopenedMeta = try #require(reopenedWorkspace.metadata)
        let tMeta = reopenedMeta.columns.first { $0.tableName == "T_Temporal" && $0.name == "T" }
        let spanMeta = reopenedMeta.columns.first { $0.tableName == "T_Temporal" && $0.name == "Span" }
        let zMeta = reopenedMeta.columns.first { $0.tableName == "T_Temporal" && $0.name == "Z" }
        #expect(tMeta?.dataType == .dateTime && tMeta?.formatString == "Long Time")
        #expect(spanMeta?.dataType == .double && spanMeta?.formatString == nil)
        #expect(zMeta?.dataType == .dateTime && zMeta?.formatString == "General Date")

        let reopenedDoc = DocumentState(workspace: reopenedWorkspace, fileName: "dot2.pbix", fileURL: pbixURL)
        reopenedDoc.showQueryEditor()
        let reopenedEditor = try #require(reopenedDoc.queryEditorState)
        let temporalQ = try #require(reopenedEditor.queries.first { $0.name == "T_Temporal" })
        reopenedEditor.selectQuery(temporalQ.id)
        await reopenedEditor.previewSettled()
        let reopenedPreview = try #require(reopenedEditor.preview)
        #expect(reopenedPreview.columns.first { $0.name == "T" }?.sourceType == .time)
        #expect(reopenedPreview.columns.first { $0.name == "Span" }?.sourceType == .duration)
        #expect(reopenedPreview.columns.first { $0.name == "Z" }?.data.type == .dateTime)

        // Xuất bảng kỳ vọng TSV từ chính TableData đã chuyển đổi sang mô hình Tabular (K4-01)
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
        #expect(loadedNames.count == 8)
    }
}
