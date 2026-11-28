// Các ca hồi quy của A từ probe cổng ghép Đợt 1.
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
@Suite struct PhaseKReviewTests {
    private func state(_ source: String, name: String = "Q") async -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: name, steps: [QueryStep(name: "Source", expression: source)]), base: nil)
        await state.refresh()
        return state
    }

    @Test func p1ApplyWithOneCellErrorStillLoadsTheTable() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-lead-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let document = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)),
                                     fileName: untitled.lastPathComponent, fileURL: untitled)
        let state = await state(#"#table(type table [ID = Int64.Type], {{1}, {error "bad"}, {3}})"#, name: "Dirty")
        let reason = await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames)
        #expect(reason == nil, "Apply bị từ chối: \(reason ?? "")")
        let loaded = try #require(TableDataEncoding.tableData(from: document.workspace.table("Dirty")))
        #expect((0..<loaded.rowCount).map { loaded.value(row: $0, column: 0) } == [.integer(1), .blank, .integer(3)])
    }

    // Phần sinh literal của p3. B-F4 dùng API này khi tạo lệnh từ checkbox.
    @Test func p3ExcludingATimeLiteralRemovesThatRow() async throws {
        let state = await state(#"#table(type table [T = time], {{#time(13,0,0)}, {#time(14,0,0)}, {#time(15,0,0)}})"#)
        let table = try #require(state.preview)
        let literal = try #require(MLiteral(table.value(row: 0, column: 0), sourceType: table.columns[0].sourceType))
        #expect(state.perform(.excludeValues(column: "T", values: [literal])) == .applied)
        await state.refresh()
        let expression = try #require(state.selectedQuery?.steps.last?.expression)
        #expect(expression.contains("#time(13, 0, 0)"))
        #expect(state.preview?.rowCount == 2, "rows: \(state.preview?.rowCount ?? -1), M: \(expression)")
    }

    @Test(arguments: [
        ("time", "#time(23,59,59.125)", "#time("),
        ("duration", "#duration(-1,-2,-3,-4.25)", "#duration("),
        ("datetimezone", "#datetimezone(2025,1,2,3,4,5.625,0,-30)", "#datetimezone("),
    ])
    func typedLiteralMatchesItsStoredColumnValue(type: String, value: String, constructor: String) async throws {
        let state = await state("#table(type table [V = nullable \(type)], {{\(value)}, {null}})")
        let table = try #require(state.preview)
        let literal = try #require(MLiteral(table.value(row: 0, column: 0), sourceType: table.columns[0].sourceType))
        #expect(state.perform(.excludeValues(column: "V", values: [literal])) == .applied)
        await state.refresh()
        let expression = try #require(state.selectedQuery?.steps.last?.expression)
        #expect(expression.contains(constructor))
        let result = try #require(state.preview)
        #expect(result.rowCount == 1)
        #expect(result.value(row: 0, column: 0) == .blank)
    }

    @Test func typedLiteralsMatchFractionsInSourceStorage() async throws {
        let data = try TableData(columns: [
            TableColumn(name: "Clock", data: ColumnBuilder.dateTimes([15.0 / 8_640_000, nil]), sourceType: .time),
            TableColumn(name: "Span", data: ColumnBuilder.doubles([-15.0 / 10_000_000, nil]), sourceType: .duration),
        ])
        for (index, column) in data.columns.enumerated() {
            let state = QueryEditorState()
            state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: "#table({}, {})")],
                                      lockedStepCount: 1), base: data)
            await state.refresh()
            let literal = try #require(MLiteral(data.value(row: 0, column: index), sourceType: column.sourceType))
            #expect(state.perform(.excludeValues(column: column.name, values: [literal])) == .applied)
            await state.refresh()
            #expect(state.preview?.rowCount == 1, "\(column.name)")
        }
    }

    @Test func p4FilterOnColumnWithSpaceMatchesDesktopFieldAndEnablesClearFilter() async throws {
        let state = await state(#"#table({"Order Id"}, {{1}, {2}})"#)
        #expect(state.perform(.excludeValues(column: "Order Id", values: [.number(1)])) == .applied)
        let expression = try #require(state.selectedQuery?.steps.last?.expression)
        #expect(expression.contains("[Order Id]"), "M: \(expression)")
        #expect(ColumnFilterModel.detectStepState(stepExpression: expression, columnName: "Order Id").hasFilter, "M: \(expression)")
    }

    @Test(arguments: [
        ("Order Id", "[Order Id]"),
        ("2025.Kỳ_1 and Qty", "[2025.Kỳ_1 and Qty]"),
        ("Order-Id", ##"[#"Order-Id"]"##),
        (" Order Id", ##"[#" Order Id"]"##),
        ("A]#(lf)", ##"[#"A]#(#)(lf)"]"##),
    ])
    func tableCommandsUseValidFieldSelectors(column: String, selector: String) async throws {
        let source = "#table({\(StepFactory.quote(column))}, {{1}, {2}})"
        let commands: [(StepCommand, [MValue])] = [
            (.filterEquals(column: column, values: [.number(1)]), [.number(1)]),
            (.filterRows(column: column, clauses: [FilterClause(op: .equals, value: .number(1))], join: .and), [.number(1)]),
            (.excludeValues(column: column, values: [.number(1)]), [.number(2)]),
            (.removeEmpty(column: column), [.number(1), .number(2)]),
            (.drillDown(column: column, row: nil), [.number(1), .number(2)]),
        ]
        for (command, values) in commands {
            let state = await state(source)
            #expect(state.perform(command) == .applied)
            await state.refresh()
            let expression = try #require(state.selectedQuery?.steps.last?.expression)
            #expect(expression.contains(selector), "\(expression)")
            let table = try #require(state.preview, "\(state.errorMessage ?? "")")
            #expect((0..<table.rowCount).map { MTables.cell(table, row: $0, column: 0) } == values)
        }
    }

    @Test func p7FillDownWorksOnTimeDurationZoneAndBinaryColumns() async throws {
        for (type, literal) in [("time", "#time(13,0,0)"), ("duration", "#duration(1,2,3,4)"),
                                ("datetimezone", "#datetimezone(2025,1,2,3,4,5,7,0)"), ("binary", "#binary({65,66})")] {
            let state = await state("#table(type table [V = nullable \(type)], {{\(literal)}, {null}})")
            #expect(state.errorMessage == nil, "\(type) nguồn: \(state.errorMessage ?? "")")
            #expect(state.perform(.fillDown(["V"])) == .applied)
            await state.refresh()
            #expect(state.errorMessage == nil, "\(type): \(state.errorMessage ?? "")")
            #expect(state.preview?.rowCount == 2, "\(type)")
        }
    }


    @Test(arguments: [
        ("time", "#time(13,0,0)", MSourceType.time),
        ("duration", "#duration(1,2,3,4)", MSourceType.duration),
        ("datetimezone", "#datetimezone(2025,1,2,3,4,5,7,0)", MSourceType.dateTimeZone),
        ("binary", "#binary({65,66})", MSourceType.binary),
    ])
    func tableTransformsPreserveMTypes(type: String, literal: String, sourceType: MSourceType) async throws {
        let evaluator = MEvaluator(environment: MEnvironment())
        let expected = try await evaluator.evaluate(source: literal)
        let cases = [
            (#"Table.FillDown(T, {"V"})"#, "V", 1),
            (#"Table.FillUp(Table.SelectColumns(U, {"V"}), {"V"})"#, "V", 0),
            (#"Table.ReplaceValue(T, null, V, Replacer.ReplaceValue, {"V"})"#, "V", 1),
            (#"Table.ReplaceErrorValues(E, {{"V", V}})"#, "V", 0),
            (#"Table.Combine({T, T})"#, "V", 2),
            (#"Table.Join(T, "ID", Table.RenameColumns(Table.SelectColumns(U, {"ID", "W"}), {{"ID", "RightID"}}), "RightID")"#, "V", 0),
            (#"Table.NestedJoin(T, "ID", U, "ID", "Matches")"#, "V", 0),
            (#"Table.ExpandTableColumn(Table.NestedJoin(T, "ID", U, "ID", "Matches"), "Matches", {"W"}, {"Expanded"})"#, "Expanded", 0),
            (#"Table.ExpandRecordColumn(R, "Nested", {"A"})"#, "V", 0),
            (#"Table.ExpandListColumn(L, "Nested")"#, "V", 1),
            (#"Table.Group(T, {"V"}, {{"Rows", each Table.RowCount(_)}})"#, "V", 0),
            (#"Table.Pivot(T, {"x", "y"}, "Attribute", "V")"#, "x", 0),
        ]
        for (operation, columnName, row) in cases {
            let source = """
            let
                V = \(literal),
                T = #table(type table [ID = Int64.Type, Attribute = text, V = nullable \(type)], {{1, "x", V}, {1, "y", null}}),
                U = #table(type table [ID = Int64.Type, W = nullable \(type), V = nullable \(type)], {{1, V, null}, {2, null, V}}),
                E = #table(type table [V = nullable \(type)], {{error "bad"}}),
                R = #table(type table [V = \(type), Nested = any], {{V, [A = 1]}}),
                L = #table(type table [V = \(type), Nested = any], {{V, {1, 2}}}),
                Result = \(operation)
            in Result
            """
            do {
                guard case .table(let table) = try await evaluator.evaluate(source: source),
                      let index = table.index(ofColumn: columnName), row < table.rowCount else {
                    Issue.record("Thiếu ô kết quả \(columnName) dòng \(row) của \(operation)")
                    continue
                }
                #expect(table.columns[index].sourceType == sourceType, "\(operation)")
                #expect(MTables.cell(table, row: row, column: index) == expected, "\(operation)")
            } catch {
                Issue.record("\(operation), \(type): \(error)")
            }
        }
    }

    @Test func timeAndDurationConvertFromTypedColumns() async throws {
        let evaluator = MEvaluator(environment: MEnvironment())
        let result = try await evaluator.evaluate(source: """
        let
            T = #table(type table [Clock = nullable time, Span = nullable duration],
                {{#time(12,0,0), #duration(-1,-12,0,0)}, {null, null}, {error "bad", error "bad"}})
        in Table.TransformColumnTypes(T, {{"Clock", type datetime}, {"Span", type number}})
        """)
        guard case .table(let table) = result else { Issue.record("Thiếu bảng đổi kiểu"); return }
        #expect(MTables.cell(table, row: 0, column: 0) == .dateTime(0.5))
        #expect(MTables.cell(table, row: 0, column: 1) == .number(-1.5))
        #expect(table.error(row: 0, column: 0) == nil)
        #expect(table.error(row: 0, column: 1) == nil)
        #expect(table.value(row: 1, column: 0) == .blank)
        #expect(table.value(row: 1, column: 1) == .blank)
        #expect(table.error(row: 2, column: 0) == "bad")
        #expect(table.error(row: 2, column: 1) == "bad")
    }

    @Test func p8LoadedQueryTurnedIntoListCanBeUnloaded() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-lead-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let document = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)),
                                     fileName: untitled.lastPathComponent, fileURL: untitled)
        let state = await state(#"#table(type table [ID = Int64.Type], {{1}, {2}})"#, name: "Loaded")
        try #require(await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
        try #require(state.perform(.drillDown(column: "ID", row: nil)) == .applied)
        state.setEnableLoad(try #require(state.selectedQuery).id, false)
        let reason = await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames)
        #expect(reason == nil, "Không tắt nạp được: \(reason ?? "")")
    }

    @Test(arguments: ["42", #"error "bad source""#])
    func unloadingNonTableQueryDoesNotBlockAnotherQuery(expression: String) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-unload-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let document = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)),
                                     fileName: untitled.lastPathComponent, fileURL: untitled)
        let state = await state(#"#table({"ID"}, {{1}})"#, name: "Loaded")
        try #require(await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
        let id = try #require(state.selectedQueryID)
        try #require(state.setExpression(at: 0, expression) == nil)
        state.setEnableLoad(id, false)
        state.addQuery(QueryModel(name: "Other", steps: [QueryStep(name: "Source", expression: #"#table({"N"}, {{7}})"#)]), base: nil)

        #expect(await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
        #expect(!document.existingTableNames.contains("Loaded"))
        #expect(document.workspace.metadata?.expressionBodies["Loaded"]?.contains(expression) == true)
        #expect(document.workspace.rowCount("Other") == 1)
    }

    @Test(arguments: ["hidden", "edited", "earlySource"])
    func previewAndDistinctReuseSourceSteps(mode: String) async throws {
        let csv = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-cache-\(UUID()).csv")
        defer { try? FileManager.default.removeItem(at: csv) }
        try "ID\n1\n2\n3\n".write(to: csv, atomically: true, encoding: .utf8)
        let read = "Csv.Document(File.Contents(\(StepFactory.quote(csv.path))))"
        let saved = mode != "hidden"
        let query = QueryModel(name: "Q", steps: [
            QueryStep(name: "Source", expression: mode == "edited" ? "#table({}, {})" : read),
            QueryStep(name: "Headers", expression: "Table.PromoteHeaders(Source)"),
            QueryStep(name: "Result", expression: "Table.FirstN(Headers, 2)"),
        ], enableLoad: saved, lockedStepCount: saved ? 3 : 0)
        let base = try TableData(columns: [TableColumn(name: "ID", data: ColumnBuilder.strings(["old"]))])
        let editor = QueryEditorState()
        editor.addQuery(query, base: saved ? base : nil)
        if mode == "edited" { try #require(editor.setExpression(at: 0, read) == nil) }
        let firstStep = mode == "earlySource" ? 1 : 2
        editor.selectStep(firstStep)
        await editor.refresh()
        #expect(editor.preview?.value(row: 0, column: 0) == .string("1"))

        try "ID\n9\n8\n7\n".write(to: csv, atomically: true, encoding: .utf8)
        let values = await editor.distinctValues(column: "ID", limit: 10)
        #expect(values?.values == [.string("1"), .string("2")] + (firstStep == 1 ? [.string("3")] : []))
        editor.selectStep(firstStep - 1)
        await editor.refresh()
        editor.selectStep(firstStep)
        await editor.refresh()
        #expect(editor.preview?.value(row: 0, column: 0) == .string("1"))
    }

    @Test func previewPreservesUnusedErrorsTryAndForwardBindings() async throws {
        let query = QueryEditorState.model(name: "Q", source: """
        let
            Unused = error "unused",
            Source = #table({"ID"}, {{7}}),
            Failure = error "caught",
            Forward = Later,
            Later = try Failure otherwise Source
        in Forward
        """, tableName: nil, locked: false)
        let editor = QueryEditorState()
        editor.addQuery(query, base: nil)
        for step in [1, 3, 4, 5] {
            editor.selectStep(step)
            await editor.refresh()
            #expect(editor.errorMessage == nil)
            #expect(editor.preview?.value(row: 0, column: 0) == .double(7))
        }
    }

    @Test func p5ListPreviewAfterDrillDownDoesNotAcceptTableCommands() async throws {
        let state = await state(#"#table({"A", "B"}, {{1, 2}, {3, 4}})"#)
        #expect(state.perform(.drillDown(column: "A", row: nil)) == .applied)
        await state.refresh()
        #expect(state.preview?.columns.map(\.name) == ["List"])
        let outcome = state.perform(.removeColumns(["List"]))
        await state.refresh()
        #expect(outcome != .applied, "Lệnh bảng được thêm sau danh sách, lỗi xem trước: \(state.errorMessage ?? "không")")
    }

    /// Chạy được trên main trước đợt 1 (cột `time` của PostgreSQL).
    @Test func p9FillDownOnSourceTypedTimeColumnStillWorks() async throws {
        let data = try TableData(columns: [TableColumn(name: "T", data: ColumnBuilder.dateTimes([0.5, nil]), sourceType: .time)])
        let state = QueryEditorState()
        state.addQuery(from: LoadedTable(name: "Q", data: data, origin: LoadedOrigin(kind: .csv, location: "/khong/co/q.csv", itemName: "Q", itemKind: .file)))
        await state.refresh()
        #expect(state.perform(.fillDown(["T"])) == .applied)
        await state.refresh()
        #expect(state.errorMessage == nil, "\(state.errorMessage ?? "")")
        #expect(state.preview?.rowCount == 2)
    }
}
