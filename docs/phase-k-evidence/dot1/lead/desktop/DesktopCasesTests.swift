// Sinh PBIX thử cho đối chiếu Desktop đợt 1 Phase K: mỗi truy vấn dựng bằng đúng lệnh của Query Editor, rồi Close & Apply và lưu.
// Chạy khi đặt BIPRO_DESKTOP_OUT=<thư mục>. Bản lưu làm bằng chứng: docs/phase-k-evidence/dot1/lead/.
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
@Suite struct DesktopCasesTests {
    /// Dữ liệu tự đủ: tên cột lạ, cột Time, Duration, DateTimeZone.
    private static let base = """
    #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, \
    #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, \
    Zoned = nullable datetimezone], {\
    {1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, \
    {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, \
    {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, \
    {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}})
    """

    private struct Case {
        let name: String
        var source = DesktopCasesTests.base
        /// Lệnh áp lần lượt; mỗi lệnh dựng từ bản xem trước hiện tại như giao diện làm.
        let commands: [(TableData) throws -> StepCommand]
    }

    private static func literal(_ table: TableData, _ column: String, row: Int) throws -> MLiteral {
        let index = try #require(table.index(ofColumn: column))
        return try #require(MLiteral(table.value(row: row, column: index), sourceType: table.columns[index].sourceType))
    }

    private static var cases: [Case] {
        [
            Case(name: "Goc", commands: []),
            Case(name: "F_OrderId", commands: [{ _ in .filterRows(column: "Order Id", clauses: [FilterClause(op: .greaterThan, value: .number(1))], join: .and) }]),
            Case(name: "F_2024", commands: [{ _ in .excludeValues(column: "2024", values: [.number(10)]) }]),
            Case(name: "F_Dot", commands: [{ _ in .removeEmpty(column: "1.5") }]),
            Case(name: "F_USD", commands: [{ _ in .filterEquals(column: "Amount (USD)", values: [.number(100), .number(300)]) }]),
            Case(name: "F_HaiCach", commands: [{ _ in .filterRows(column: "A  B", clauses: [FilterClause(op: .lessThan, value: .number(3))], join: .and) }]),
            Case(name: "F_ChamCuoi", commands: [{ _ in .excludeValues(column: "a.", values: [.number(2)]) }]),
            Case(name: "F_AndOr", commands: [{ _ in
                .filterRows(column: "Order Id", clauses: [
                    FilterClause(op: .greaterThanOrEqual, value: .number(2)), FilterClause(op: .lessThanOrEqual, value: .number(3)),
                    FilterClause(op: .equals, value: .text("Phone"), column: "Lead Source", join: .or)], join: .and)
            }]),
            Case(name: "F_Time", commands: [{ .excludeValues(column: "Clock", values: [try literal($0, "Clock", row: 1)]) }]),
            Case(name: "F_TimeEq", commands: [{ .filterEquals(column: "Clock", values: [try literal($0, "Clock", row: 0)]) }]),
            Case(name: "F_Duration", commands: [{ .excludeValues(column: "Span", values: [try literal($0, "Span", row: 1)]) }]),
            Case(name: "F_Zone", commands: [{ .excludeValues(column: "Zoned", values: [try literal($0, "Zoned", row: 0)]) }]),
            Case(name: "F_Date", commands: [{ .filterRows(column: "Day", clauses: [FilterClause(op: .greaterThan, value: try literal($0, "Day", row: 0))], join: .and) }]),
            Case(name: "T_FillDown", commands: [{ _ in .fillDown(["Clock", "Span", "Zoned"]) }]),
            Case(name: "T_Doi", commands: [{ _ in .changeType([ColumnTypeChange(column: "Clock", type: .dateTime), ColumnTypeChange(column: "Span", type: .decimal)]) }]),
            Case(name: "T_Thay", commands: [{ .replaceValue(old: try literal($0, "Clock", row: 0), new: try literal($0, "Clock", row: 3), columns: ["Clock"]) }]),
            Case(name: "T_Nhom", commands: [{ _ in .groupBy(keys: ["Clock"], aggregates: [GroupAggregate(name: "Count", operation: .countRows)]) }]),
            Case(name: "C_Chen", commands: [
                { _ in .filterEquals(column: "Lead Source", values: [.text("Web")]) },
            ]),
            Case(name: "G_NhomDau", commands: [{ _ in .groupBy(keys: ["Lead Source"], aggregates: [
                GroupAggregate(name: "Tong", operation: .sum, column: "Amount (USD)"), GroupAggregate(name: "Nho nhat", operation: .min, column: "a.")]) }]),
            Case(name: "E_ChuDau", commands: [
                { _ in .renameColumns([ColumnRename(old: "Lead Source", new: "Nguồn (A).")]) },
                { _ in .extractText(column: "Nguồn (A).", kind: .length, newColumnName: "Do dai") }]),
            Case(name: "E_NgayDau", commands: [
                { _ in .renameColumns([ColumnRename(old: "Day", new: "Ngày..mua")]) },
                { _ in .extractDate(column: "Ngày..mua", kind: .year, newColumnName: "Nam") }]),
            Case(name: "C_CotTuyY", commands: [{ _ in .addCustomColumn(name: "CC", formula: StepFactory.fieldSelector("a.") + " + " + StepFactory.fieldSelector("Order Id")) }]),
            Case(name: "Loi_O", source: #"#table(type table [ID = Int64.Type, Label = text], {{1, "a"}, {error "bad id", "b"}, {3, error "bad label"}})"#, commands: []),
        ]
    }

    private func canonical(_ value: StoredValue) -> String {
        switch value {
        case .blank: "∅"
        case .integer(let v): "n:\(v)"
        case .double(let v): "n:\(v)"
        case .currency(let v): "n:\(Double(v) / 10_000)"
        case .string(let v): "s:\(v)"
        case .boolean(let v): "b:\(v)"
        case .dateTime(let v): "d:\(v)"
        }
    }

    /// Ca tham số nối tiếp và ca CSV của danh sách đối chiếu đợt 1: sửa trong Query Editor rồi Apply, lưu.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BIPRO_DESKTOP_OUT"] != nil))
    func writeParameterAndCSVCases() async throws {
        let out = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["BIPRO_DESKTOP_OUT"]))
        try FileManager.default.createDirectory(at: out.appendingPathComponent("expected-khac"), withIntermediateDirectories: true)
        let csv = out.appendingPathComponent("orders.csv")
        try "ID\n1\n2\n3\n4\n".write(to: csv, atomically: true, encoding: .utf8)
        let parameterBody = """
        let
            Source = #table(type table [ID = Int64.Type], {{1}, {2}, {3}, {4}}),
            Result = Table.SelectRows(Source, each [ID] >= Qty)
        in
            Result
        """
        let csvBody = """
        let
            Source = Csv.Document(File.Contents(\(StepFactory.quote(csv.path))), [Delimiter=",", Columns=1, Encoding=65001]),
            Headers = Table.PromoteHeaders(Source),
            Types = Table.TransformColumnTypes(Headers, {{"ID", Int64.Type}}),
            First = Table.FirstN(Types, 3),
            Last = Table.LastN(First, 2)
        in
            Last
        """
        for (name, body, edit) in [
            ("tham-so", parameterBody, parameterBody.replacingOccurrences(of: "[ID] >= Qty", with: "[ID] >= Qty and [ID] > #\"Base Qty\"")),
            ("csv", csvBody, csvBody.replacingOccurrences(of: "Table.LastN(First, 2)", with: "Table.LastN(First, 1)")),
        ] {
            let untitled = try UntitledDocuments.create(root: out.appendingPathComponent("tmp-\(name)"))
            let document = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)), fileName: untitled.lastPathComponent, fileURL: untitled)
            let data = try TableData(columns: [TableColumn(name: "ID", data: ColumnBuilder.integers([4]))])
            var edits = TableLoader.edits(for: [LoadedTable(name: "Orders", data: data, queryText: body)])
            if name == "tham-so" {
                edits += [.setQuery(name: "Qty", expression: "let n = #\"Base Qty\" + 1 in n meta [\n\tIsParameterQuery = true, Type = \"Number\"\n]\n"),
                          .setQuery(name: "Base Qty", expression: "2 meta [IsParameterQuery = true, Type = \"Any\"]\r\n")]
            }
            try #require(document.modelEditor.apply(edits) == nil)
            let start = out.appendingPathComponent("\(name)-truoc.pbix"), end = out.appendingPathComponent("\(name).pbix")
            let backups = out.appendingPathComponent("Backups")
            for url in [start, end] { try? FileManager.default.removeItem(at: url) }
            try #require(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: start, readOnlyRoots: [], backupDirectory: backups).didWrite)
            let reopened = DocumentState(workspace: try Workspace(data: Data(contentsOf: start)), fileName: start.lastPathComponent, fileURL: start)
            reopened.showQueryEditor()
            let editor = try #require(reopened.queryEditorState)
            try #require(editor.applyAdvancedSource(edit) == nil)
            await editor.refresh()
            #expect(editor.errorMessage == nil, "\(name): \(editor.errorMessage ?? "")")
            try #require(await editor.closeAndApply(to: reopened.modelEditor, existingTableNames: reopened.existingTableNames) == nil)
            try #require(try DocumentSaver.save(editor: reopened.layout, source: start, to: end, expectedStamp: nil, readOnlyRoots: [], backupDirectory: backups).didWrite)
            let saved = try Workspace(data: Data(contentsOf: end))
            let table = try #require(TableDataEncoding.tableData(from: saved.table("Orders")))
            let lines = ["ID"] + (0..<table.rowCount).map { canonical(table.value(row: $0, column: 0)) }
            try (lines.joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("expected-khac/\(name).tsv"), atomically: true, encoding: .utf8)
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["BIPRO_DESKTOP_OUT"] != nil))
    func writeDesktopCases() async throws {
        let out = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["BIPRO_DESKTOP_OUT"]))
        let expected = out.appendingPathComponent("expected")
        try FileManager.default.createDirectory(at: expected, withIntermediateDirectories: true)
        let untitled = try UntitledDocuments.create(root: out.appendingPathComponent("tmp"))
        let document = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)), fileName: untitled.lastPathComponent, fileURL: untitled)
        let state = QueryEditorState()
        let only = ProcessInfo.processInfo.environment["BIPRO_DESKTOP_ONLY"]
        if only == "toi-gian" {
            state.addQuery(QueryModel(name: "Nen", steps: [QueryStep(name: "Source", expression: #"#table({"x"}, {{1}})"#)]), base: nil)
            try #require(await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
            #expect(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: out.appendingPathComponent("toi-gian.pbix"),
                                                   readOnlyRoots: [], backupDirectory: out.appendingPathComponent("Backups")).didWrite)
            return
        }
        let skip = Set((ProcessInfo.processInfo.environment["BIPRO_DESKTOP_SKIP"] ?? "").split(separator: ",").map(String.init))
        for item in Self.cases where !skip.contains(item.name) {
            state.addQuery(QueryModel(name: item.name, steps: [QueryStep(name: "Source", expression: item.source)]), base: nil)
            state.selectQuery(try #require(state.queries.last).id)
            state.selectStep(0)
            await state.refresh()
            for command in item.commands {
                let preview = try #require(state.preview, "\(item.name): \(state.errorMessage ?? "")")
                #expect(state.perform(try command(preview)) == .applied, "\(item.name)")
                await state.refresh()
                #expect(state.errorMessage == nil, "\(item.name): \(state.errorMessage ?? "")")
            }
        }
        // Chèn bước ở giữa (G-1): bước lọc cột nhiều từ phải giữ tên cột.
        state.selectQuery(try #require(state.queries.first { $0.name == "C_Chen" }).id)
        state.selectStep(0)
        await state.refresh()
        #expect(state.perform(.reverseRows, confirmInsert: true) == .applied)
        // Drill Down thành truy vấn mới (giá trị đơn, không nạp).
        state.selectQuery(try #require(state.queries.first { $0.name == "Goc" }).id)
        state.selectStep(0)
        await state.refresh()
        _ = state.addQueryFromDrillDown(column: "Lead Source", row: 0)
        if let drill = state.selectedQuery, drill.name != "Goc" { state.setEnableLoad(drill.id, false) }
        let reason = await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames)
        #expect(reason == nil, "Apply: \(reason ?? "")")

        let pbix = out.appendingPathComponent("bipro-dot1.pbix")
        try? FileManager.default.removeItem(at: pbix)
        #expect(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: pbix, readOnlyRoots: [],
                                               backupDirectory: out.appendingPathComponent("Backups")).didWrite)
        let saved = try Workspace(data: Data(contentsOf: pbix))
        var report = ""
        for query in state.queries {
            report += "## \(query.name) (nạp: \(query.enableLoad))\n\(query.source)\n\n"
            guard query.enableLoad else { continue }
            let table = try #require(TableDataEncoding.tableData(from: saved.table(query.name)), "thiếu bảng \(query.name)")
            var lines = [table.columns.map(\.name).joined(separator: "\t")]
            for row in 0..<table.rowCount {
                lines.append(table.columns.indices.map { canonical(table.value(row: row, column: $0)) }.joined(separator: "\t"))
            }
            try (lines.joined(separator: "\n") + "\n").write(to: expected.appendingPathComponent("\(query.name).tsv"), atomically: true, encoding: .utf8)
            report += "dòng: \(table.rowCount) · kiểu: \(table.columns.map { "\($0.name)=\($0.data.type)\($0.sourceType.map { "/\($0)" } ?? "")" }.joined(separator: ", "))\n\n"
        }
        try report.write(to: out.appendingPathComponent("queries.md"), atomically: true, encoding: .utf8)
    }
}
