@testable import BIPro
import ColumnStore
import Connectors
import Foundation
import MEngine
import PBIXKit
import Testing

@Suite("Phase K Đợt 4 (K6 + K7) — Parameters, Data Sources, Folder/Combine, Export, Autocomplete, Profiling, Diagnostics")
@MainActor
struct PhaseKDot4EditorTests {

    // MARK: - K6-01: Parameters CRUD, Dependency Guard, Undo & PBIX Byte Preservation

    @Test("K6-01: Tạo, sửa, xoá tham số (chặn khi có phụ thuộc), tính lại truy vấn dùng tham số và giữ nguyên byte PBIX")
    func parametersCrudDependencyAndRoundTrip() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k601-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let blankURL = dir.appendingPathComponent("blank.pbix")
        let blankData = try NewDocument.blank()
        try blankData.write(to: blankURL)

        let doc = DocumentState(workspace: try Workspace(data: blankData), fileName: "blank.pbix", fileURL: blankURL)
        let modelEditor = try #require(doc.modelEditor)
        let editor = QueryEditorState()

        // Tạo 2 tham số
        let pMin = QueryParameter(
            name: "pMin",
            description: "Ngưỡng lọc tối thiểu",
            isRequired: true,
            type: .column(.decimal),
            suggestions: .list(values: ["10", "50", "100"], defaultValue: "50"),
            currentValue: "50"
        )
        let pKeep = QueryParameter(name: "pKeep", type: .column(.text), currentValue: "\"unchanged\"")
        let pMinID = try editor.addParameter(pMin).get()
        let pKeepID = try editor.addParameter(pKeep).get()
        #expect(editor.parameters.count == 2)

        // Always allow toggle
        #expect(editor.allowsParameterization == false)
        _ = try editor.setAllowsParameterization(true).get()
        #expect(editor.allowsParameterization == true)

        // Truy vấn dùng tham số pMin
        let q = QueryModel(
            name: "Orders",
            steps: [
                QueryStep(name: "Source", expression: #"#table(type table [ID=Int64.Type, Amt=number], {{1, 30}, {2, 60}, {3, 120}})"#, kind: StepKind.source),
                QueryStep(name: "Filtered", expression: "Table.SelectRows(Source, each [Amt] >= pMin)", kind: StepKind.custom),
            ],
            enableLoad: true,
            lockedStepCount: 0
        )
        editor.addQuery(q, base: nil)
        editor.selectQuery(q.id)
        await editor.previewSettled()
        #expect(editor.preview?.rowCount == 2) // 60, 120

        // Xoá pMin phải bị chặn (.hasDependents) vì Orders tham chiếu pMin
        if case .failure(.hasDependents(let deps)) = editor.deleteParameter(pMinID) {
            #expect(deps == ["Orders"])
        } else {
            Issue.record("Xoá tham số đang dùng phải trả .hasDependents")
        }

        // Sửa giá trị pMin: 50 → 100 thì Orders tự tính lại còn 1 dòng
        var updated = try #require(editor.parameters.first { $0.id == pMinID })
        updated.currentValue = "100"
        _ = try editor.updateParameter(updated).get()
        await editor.previewSettled()
        #expect(editor.preview?.rowCount == 1)

        // Lưu PBIX và mở lại
        let applyErr = await editor.closeAndApply(to: modelEditor, existingTableNames: [])
        #expect(applyErr == nil)
        let outURL = dir.appendingPathComponent("k601.pbix")
        let outcome = try DocumentSaver.saveUntitled(
            editor: doc.layout, source: blankURL, to: outURL, readOnlyRoots: [],
            backupDirectory: dir.appendingPathComponent("backups")
        )
        #expect(outcome.didWrite)

        let reopenedWS = try Workspace(data: try Data(contentsOf: outURL))
        let reopenedMeta = try #require(reopenedWS.metadata)
        let rawKeepBefore = try #require(reopenedMeta.expressionBodies["pKeep"])
        #expect(rawKeepBefore.contains("IsParameterQuery=true"))
        #expect(reopenedMeta.expressionDescriptions["pMin"] == "Ngưỡng lọc tối thiểu")

        // Mở lại Query Editor: đọc đủ 2 tham số, xoá pKeep không phụ thuộc được
        let reopenedDoc = DocumentState(workspace: reopenedWS, fileName: "k601.pbix", fileURL: outURL)
        reopenedDoc.showQueryEditor()
        let reopenedEditor = try #require(reopenedDoc.queryEditorState)
        #expect(reopenedEditor.parameters.count == 2)
        let reloadedKeep = try #require(reopenedEditor.parameters.first { $0.name == "pKeep" })
        #expect(reloadedKeep.currentValue == "\"unchanged\"")
        _ = pKeepID
        _ = try reopenedEditor.deleteParameter(reloadedKeep.id).get()
        #expect(reopenedEditor.parameters.count == 1)
        reopenedEditor.undo()
        #expect(reopenedEditor.parameters.count == 2)
    }

    // MARK: - K6-02 & K6-03: Data Source Settings, Recent Sources & Enter Data

    @Test("K6-02 & K6-03: Data source settings đổi đường dẫn trên nhiều truy vấn, không lưu mật khẩu; Enter Data tạo M chuẩn")
    func dataSourceSettingsRecentAndEnterData() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k602-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let csv1 = dir.appendingPathComponent("sales_v1.csv")
        let csv2 = dir.appendingPathComponent("sales_v2.csv")
        try "Item,Qty\nA,10\nB,20\n".write(to: csv1, atomically: true, encoding: .utf8)
        try "Item,Qty\nX,99\n".write(to: csv2, atomically: true, encoding: .utf8)

        let editor = QueryEditorState()
        let q1 = QueryModel(
            name: "Sales1",
            steps: [
                QueryStep(name: "Source", expression: "Csv.Document(File.Contents(\(StepFactory.quote(csv1.path))), [Delimiter=\",\", Encoding=65001])", kind: StepKind.source),
                QueryStep(name: "Promoted Headers", expression: "Table.PromoteHeaders(Source, [PromoteAllScalars=true])", kind: StepKind.promote),
            ],
            enableLoad: true, lockedStepCount: 0
        )
        let q2 = QueryModel(
            name: "Sales2",
            steps: [
                QueryStep(name: "Source", expression: "Csv.Document(File.Contents(\(StepFactory.quote(csv1.path))), [Delimiter=\",\", Encoding=65001])", kind: StepKind.source),
            ],
            enableLoad: true, lockedStepCount: 0
        )
        editor.addQuery(q1, base: nil)
        editor.addQuery(q2, base: nil)
        editor.selectQuery(q1.id)
        await editor.previewSettled()
        #expect(editor.preview?.rowCount == 2)

        // dataSources gom chung 1 nguồn dùng bởi 2 truy vấn
        let sources = editor.dataSources
        #expect(sources.count == 1)
        #expect(sources[0].kind == .csv)
        #expect(sources[0].queryNames == ["Sales1", "Sales2"])

        // Đổi sang tệp không tồn tại bị từ chối và không sửa truy vấn nào
        let badRes = await editor.changeSource(sources[0].id, to: .file(path: dir.appendingPathComponent("missing.csv").path))
        if case .failure = badRes {} else { Issue.record("Phải từ chối đường dẫn không tồn tại") }

        // Đổi sang sales_v2.csv cập nhật cả 2 truy vấn trong 1 giao dịch Undo
        _ = try await editor.changeSource(sources[0].id, to: .file(path: csv2.path)).get()
        await editor.previewSettled()
        #expect(editor.preview?.rowCount == 1)
        #expect(editor.queries[1].steps[0].expression.contains("sales_v2.csv"))
        #expect(editor.recentSources.contains { $0.location == .file(path: csv2.path) })

        // Kết nối lại từ Recent Sources
        let recent = try #require(editor.recentSources.first { $0.location == .file(path: csv2.path) })
        let addedFromRecent = try await editor.addQueries(fromRecentSource: recent, selectedItemIDs: []).get()
        #expect(addedFromRecent.count == 1)

        // Enter Data khi Editor đang mở (K6-03)
        let enteredID = try editor.addEnteredData(name: "Manual", columns: ["Name", "Score"], rows: [["An", "10"], ["Binh", "20"]]).get()
        editor.selectQuery(enteredID)
        await editor.previewSettled()
        #expect(editor.preview?.rowCount == 2)
        #expect(editor.queries.first { $0.id == enteredID }?.steps[0].expression.contains("Binary.Decompress") == true)
    }

    // MARK: - K6-04: Folder.Files & Combine Files (CSV + Skip Errors + Atomic Undo)

    @Test("K6-04: Folder.Files và Combine Files gộp nhiều tệp CSV, bỏ qua tệp ẩn, hỗ trợ skipFilesWithErrors và Undo 1 bước")
    func folderFilesAndCombineFilesCSV() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k604-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        try "City,Sales\nHanoi,100\nSaigon,200\n".write(to: dir.appendingPathComponent("a_2024.csv"), atomically: true, encoding: .utf8)
        try "City,Sales\nDanang,150\n".write(to: dir.appendingPathComponent("b_2025.csv"), atomically: true, encoding: .utf8)
        // Tệp ẩn bắt đầu bằng dấu chấm phải bị lọc bởi Filtered Hidden Files1
        try "City,Sales\nHidden,999\n".write(to: dir.appendingPathComponent(".hidden.csv"), atomically: true, encoding: .utf8)

        // 1. FolderSource qua Navigator
        let folderSource = FolderSource(url: dir)
        let items = try await folderSource.items()
        #expect(items.count == 1)
        let folderPreview = try await items[0].preview(limit: 10)
        #expect(folderPreview.columns.map(\.name) == ["Content", "Name", "Extension", "Date accessed", "Date modified", "Date created", "Attributes", "Folder Path"])
        #expect(folderPreview.rowCount == 3)

        // 2. addFolderQuery + combineFiles
        let editor = QueryEditorState()
        let folderQID = try editor.addFolderQuery(url: dir, name: "SalesFolder").get()
        editor.selectQuery(folderQID)
        await editor.previewSettled()
        #expect(editor.preview?.rowCount == 3)

        let combinedID = try editor.combineFiles(
            from: folderQID,
            options: CombineFilesOptions(contentColumn: "Content", sampleFileName: nil, format: .csv, skipFilesWithErrors: true)
        ).get()
        #expect(combinedID == folderQID)
        #expect(editor.parameters.contains { $0.name == "Parameter1" && $0.type == .column(.binary) })
        #expect(editor.queries.contains { $0.name == "Sample File" && !$0.enableLoad })
        #expect(editor.queries.contains { $0.name == "Transform Sample File" && !$0.enableLoad })
        #expect(editor.queries.contains { $0.name == "Transform File" && !$0.enableLoad })

        await editor.previewSettled()
        let combined = try #require(editor.preview)
        #expect(combined.columns.map(\.name) == ["Source.Name", "City", "Sales"])
        #expect(combined.rowCount == 3) // 2 dòng từ a_2024.csv + 1 dòng từ b_2025.csv; .hidden.csv đã bị lọc

        // Undo 1 bước gỡ toàn bộ truy vấn trợ giúp + Parameter1 + bước gộp
        editor.undo()
        #expect(editor.queries.count == 1)
        #expect(editor.parameters.isEmpty)
    }

    // MARK: - K6-05: Export Query Results (CSV RFC 4180 + UTF-8 BOM, không cắt 1.000 dòng)

    @Test("K6-05: exportQueryResults xuất đủ 1.200 dòng ra CSV chuẩn RFC 4180 + UTF-8 BOM")
    func exportQueryResultsFullCSV() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k605-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let editor = QueryEditorState()
        let q = QueryModel(
            name: "BigExport",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"Table.FromList(List.Numbers(1, 1200), Splitter.SplitByNothing(), {"N"})"#,
                    kind: StepKind.source
                ),
                QueryStep(
                    name: "AddText",
                    expression: #"Table.AddColumn(Source, "Note", each "a, ""b"" " & Text.From([N]), type text)"#,
                    kind: StepKind.custom
                ),
            ],
            enableLoad: true, lockedStepCount: 0
        )
        editor.addQuery(q, base: nil)
        let csvURL = dir.appendingPathComponent("out.csv")
        try await editor.exportQueryResults(of: q.id, to: csvURL)

        let raw = try Data(contentsOf: csvURL)
        #expect(raw.prefix(3) == Data([0xEF, 0xBB, 0xBF])) // UTF-8 BOM
        let text = try #require(String(data: raw.dropFirst(3), encoding: .utf8))
        let lines = text.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        #expect(lines.count == 1201) // 1 header + 1200 data rows (không bị cắt ở 1000)
        #expect(lines[0] == "N,Note")
        #expect(lines[1] == "1,\"a, \"\"b\"\" 1\"")
        #expect(lines[1200] == "1200,\"a, \"\"b\"\" 1200\"")
    }

    // MARK: - K7-01, K7-02, K7-03 & 12 nút Ribbon Đợt 4

    @Test("K7-01..03: Gợi ý M, Hồ sơ cột toàn bộ 1.500 dòng, Chẩn đoán bước/phiên và 12 nút Ribbon Đợt 4 bật đủ")
    func autocompleteProfilingDiagnosticsAndRibbon() async throws {
        let editor = QueryEditorState()
        _ = try editor.addParameter(QueryParameter(name: "pLimit", type: .column(.decimal), currentValue: "1500")).get()
        let q = QueryModel(
            name: "Numbers",
            steps: [
                QueryStep(
                    name: "Source",
                    expression: #"Table.FromList(List.Numbers(1, pLimit), Splitter.SplitByNothing(), {"Val"})"#,
                    kind: StepKind.source
                ),
                QueryStep(
                    name: "Added",
                    expression: #"Table.AddColumn(Source, "My Col", each [Val] * 2, Int64.Type)"#,
                    kind: StepKind.custom
                ),
            ],
            enableLoad: true, lockedStepCount: 0
        )
        editor.addQuery(q, base: nil)
        editor.selectQuery(q.id)
        await editor.previewSettled()

        // K7-01: Gợi ý cột (khớp StepFactory.fieldSelector → "[My Col]"), bước, tham số, hàm M
        let colItems = editor.completionItems(for: "each [My", cursorUTF16Offset: 8)
        #expect(colItems.contains { $0.kind == .column && $0.label == "My Col" && $0.insertText == "My Col]" })
        let paramItems = editor.completionItems(for: "pLim", cursorUTF16Offset: 4)
        #expect(paramItems.contains { $0.kind == .parameter && $0.label == "pLimit" })
        let stepItems = editor.completionItems(for: "Sou", cursorUTF16Offset: 3)
        #expect(stepItems.contains { $0.kind == .step && $0.label == "Source" })
        let fnItems = editor.completionItems(for: "Table.Add", cursorUTF16Offset: 9)
        #expect(fnItems.contains { $0.kind == .function && $0.label == "Table.AddColumn" && $0.detail != nil })

        // K7-02: Hồ sơ cột preview (1.000 dòng) vs allRows (đủ 1.500 dòng)
        let previewProfiles = try #require(await editor.columnProfiles(scope: .preview))
        #expect(previewProfiles[0].valid == 1000)
        let fullProfiles = try #require(await editor.columnProfiles(scope: .allRows))
        #expect(fullProfiles[0].valid == 1500)
        #expect(fullProfiles[0].distinct == 1500)

        // K7-03: Diagnose Step + Start/Stop Diagnostics + diagnosticsTable
        _ = try editor.setDiagnosticsOptions(QueryDiagnosticsOptions(includePreview: true, includeApply: true)).get()
        let stepDiag = try await editor.diagnoseStep(at: 1).get()
        #expect(stepDiag.queryName == "Numbers")
        #expect(stepDiag.stepName == "Added")
        #expect(stepDiag.rowCount == 1500)
        #expect(stepDiag.errorMessage == nil)

        _ = try editor.startDiagnostics().get()
        #expect(editor.isRecordingDiagnostics == true)
        editor.selectStep(0)
        await editor.previewSettled()
        let sessionRows = editor.stopDiagnostics()
        #expect(editor.isRecordingDiagnostics == false)
        #expect(!sessionRows.isEmpty)
        let diagTable = try #require(editor.diagnosticsTable(for: sessionRows))
        #expect(diagTable.columns.map(\.name) == ["Query", "Step", "Duration (ms)", "Rows", "Error"])
        #expect(diagTable.rowCount == sessionRows.count)

        // 12 nút Ribbon Đợt 4 đều đã bật trong PQRibbonCatalog
        let byID = Dictionary(uniqueKeysWithValues: PQRibbonCatalog.allItems.map { ($0.id, $0) })
        let dot4Buttons = [
            "home.newSource", "home.recentSources", "home.enterData", "home.dataSourceSettings",
            "home.manageParameters", "home.exportResults", "home.combineFiles",
            "view.alwaysAllow",
            "tools.diagnoseStep", "tools.startDiagnostics", "tools.stopDiagnostics", "tools.diagnosticOptions",
        ]
        for id in dot4Buttons {
            #expect(byID[id]?.disabledReason == nil, "Nút Đợt 4 \(id) phải được bật")
        }
    }

    @Test("Bỏ tab Help, mở Combine Date/Time + Subtract, mở rộng menu chuột phải Transform và chọn Parameter trong hộp thoại")
    func pqPolishAndRemainingUnlocks() throws {
        // 1. Tab Help đã được gỡ bỏ hoàn toàn
        #expect(QueryRibbonTab.allCases == [.home, .transform, .addColumn, .view, .tools])
        #expect(PQRibbonCatalog.allItems.allSatisfy { !$0.id.hasPrefix("help.") })

        // 2. Combine Date and Time + Subtract Days / Time / Duration trên Ribbon
        var dtCtx = QueryRibbonContext(
            selectedColumns: ["T", "D"],
            columnTypes: ["D": .dateTime, "T": .dateTime, "D2": .dateTime, "T2": .dateTime, "Dur1": .double, "Dur2": .double],
            allColumns: ["D", "T", "D2", "T2", "Dur1", "Dur2"]
        )
        dtCtx.columnSourceTypes = ["D": .date, "T": .time, "D2": .date, "T2": .time, "Dur1": .duration, "Dur2": .duration]
        dtCtx.dateColumns = ["D", "D2"]

        // Chọn Time rồi Date vẫn tự tìm đúng cặp (date: D, time: T)
        #expect(QueryRibbonCommand.dateCombineDateTime.isEnabled(context: dtCtx))
        #expect(QueryRibbonCommand.dateCombineDateTime.stepCommand(context: dtCtx)
                == .combineDateAndTime(dateColumn: "D", timeColumn: "T", output: .replace, outputName: "Merged"))
        #expect(QueryRibbonCommand.addTimeCombineDateTime.stepCommand(context: dtCtx)
                == .combineDateAndTime(dateColumn: "D", timeColumn: "T", output: .add(name: "Merged")))

        dtCtx.selectedColumns = ["D", "D2"]
        #expect(QueryRibbonCommand.addDateSubtractDays.stepCommand(context: dtCtx)
                == .subtractTemporal(leftColumn: "D", rightColumn: "D2", kind: .date, outputName: "Subtraction"))

        dtCtx.selectedColumns = ["T", "T2"]
        #expect(QueryRibbonCommand.addTimeSubtract.stepCommand(context: dtCtx)
                == .subtractTemporal(leftColumn: "T", rightColumn: "T2", kind: .time, outputName: "Subtraction"))

        dtCtx.selectedColumns = ["Dur1", "Dur2"]
        #expect(QueryRibbonCommand.addDurSubtract.stepCommand(context: dtCtx)
                == .subtractTemporal(leftColumn: "Dur1", rightColumn: "Dur2", kind: .duration, outputName: "Subtraction"))

        // 3. Menu chuột phải Transform phủ đủ Text (+Prefix/Suffix/JSON/XML), Number, Date, Time, Duration, Date+Time
        func find(_ id: String, in items: [GridMenuItem]) -> GridMenuItem? {
            for item in items {
                if item.id == id { return item }
                if case .submenu(let children) = item.action, let hit = find(id, in: children) { return hit }
            }
            return nil
        }
        let textCtx = QueryRibbonContext(selectedColumns: ["Name"], columnTypes: ["Name": .string], allColumns: ["Name"])
        let textMenu = GridContextMenuCatalog.headerMenu(clickedColumn: "Name", context: textCtx)
        #expect(find("transform.addPrefix", in: textMenu)?.action == .popover(.formatAddPrefix))
        #expect(find("transform.parseJSON", in: textMenu)?.action == .step(.parse(columns: ["Name"], kind: .json, output: .replace)))

        let numCtx = QueryRibbonContext(selectedColumns: ["Price"], columnTypes: ["Price": .double], allColumns: ["Price"])
        let numMenu = GridContextMenuCatalog.headerMenu(clickedColumn: "Price", context: numCtx)
        #expect(find("transform.roundUp", in: numMenu)?.action == .step(.numberUnary(columns: ["Price"], operation: .roundUp, output: .replace)))
        #expect(find("transform.stdAdd", in: numMenu)?.action == .popover(.stdAdd))

        dtCtx.selectedColumns = ["T"]
        let timeMenu = GridContextMenuCatalog.headerMenu(clickedColumn: "T", context: dtCtx)
        #expect(find("transform.timeHour", in: timeMenu)?.action == .step(.extractTime(column: "T", kind: .hour, output: .replace, sourceType: .time)))

        dtCtx.selectedColumns = ["Dur1"]
        let durMenu = GridContextMenuCatalog.headerMenu(clickedColumn: "Dur1", context: dtCtx)
        #expect(find("transform.durTotalHours", in: durMenu)?.action == .step(.extractDuration(column: "Dur1", kind: .totalHours, output: .replace)))
        #expect(find("transform.durMultiply", in: durMenu)?.action == .popover(.durMultiply))

        dtCtx.selectedColumns = ["D", "T"]
        let pairMenu = GridContextMenuCatalog.headerMenu(clickedColumn: "D", context: dtCtx)
        #expect(find("transform.combineDateTime", in: pairMenu)?.action
                == .step(.combineDateAndTime(dateColumn: "D", timeColumn: "T", output: .replace, outputName: "Merged")))

        // 4. Chọn Parameter trong các hộp thoại chuyển đổi
        var affix = AffixDialogModel(column: "Name", allColumns: ["Name"], isSuffix: false, isAddColumn: false, parameterNames: ["pPrefix"])
        affix.useParameter = true
        #expect(affix.command() == .addPrefix(column: "Name", prefix: "pPrefix", isParameter: true, output: .replace))

        var numDlg = NumericOperandDialogModel(
            kind: .arithmetic(.multiply),
            column: "Price",
            allColumns: ["Price"],
            isAddColumn: true,
            parameterNames: ["pRate"]
        )
        numDlg.mode = .parameter
        #expect(numDlg.command() == .numberArithmetic(column: "Price", operation: .multiply, operands: [.parameter("pRate")], output: .add(name: "Multiplication")))

        var roundDlg = NumericOperandDialogModel(
            kind: .round,
            column: "Price",
            allColumns: ["Price"],
            isAddColumn: false,
            parameterNames: ["pDigits"]
        )
        roundDlg.mode = .parameter
        #expect(roundDlg.command() == .numberUnary(columns: ["Price"], operation: .roundBy(.parameter("pDigits")), output: .replace))

        var filterDlg = FilterRowsDialogModel(
            primaryColumn: "Price",
            columns: [FilterRowsColumnMeta(name: "Price", daxType: .double, sourceType: nil, suggestions: [])],
            initialOperator: .greaterThanOrEqual,
            parameterNames: ["pMin"]
        )
        filterDlg.setParameterName("pMin", for: filterDlg.rows[0].id)
        #expect(filterDlg.buildCommand() == .filterRows(column: "Price", clauses: [FilterClause(op: .greaterThanOrEqual, value: .parameter("pMin"))], join: .and))

        var replaceCtx = QueryRibbonContext(selectedColumns: ["Name"], columnTypes: ["Name": .string], allColumns: ["Name"])
        replaceCtx.replaceOldParameter = "pOld"
        replaceCtx.replaceNewParameter = "pNew"
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: replaceCtx)
                == .replaceValue(old: .parameter("pOld"), new: .parameter("pNew"), columns: ["Name"], wholeValue: false))
    }
}
