import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
struct PhaseKPersistenceTests {
    @Test func parameterChainRunsInPreviewAndApplyAndSurvivesPBIXSave() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-parameters-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let base = "2 meta [IsParameterQuery = true, Type = \"Any\"]\r\n"
        let threshold = "let n = #\"Base Qty\" + 1 in n meta [\n\tIsParameterQuery = true, Type = \"Number\"\n]\n"
        let body = """
        let
            Source = #table(type table [ID = Int64.Type], {{1}, {2}, {3}, {4}}),
            Result = Table.SelectRows(Source, each [ID] >= Qty)
        in
            Result
        """
        let untitled = try UntitledDocuments.create(root: root)
        let document = try open(untitled)
        let data = try TableData(columns: [TableColumn(name: "ID", data: ColumnBuilder.integers([4]))])
        let table = LoadedTable(name: "Orders", data: data, queryText: body)
        try #require(document.modelEditor.apply(TableLoader.edits(for: [table]) + [
            .setQuery(name: "Qty", expression: threshold),
            .setQuery(name: "Base Qty", expression: base),
        ]) == nil)
        let start = root.appendingPathComponent("before.pbix")
        let end = root.appendingPathComponent("after.pbix")
        let backups = root.appendingPathComponent("Backups")
        try #require(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: start,
                                                    readOnlyRoots: [], backupDirectory: backups).didWrite)

        let reopened = try open(start)
        reopened.showQueryEditor()
        let editor = try #require(reopened.queryEditorState)
        #expect(editor.queries.map(\.name) == ["Orders"])
        let modified = body.replacingOccurrences(of: "[ID] >= Qty", with: "[ID] >= Qty and [ID] > #\"Base Qty\"")
        try #require(editor.applyAdvancedSource(modified) == nil)
        await editor.refresh()
        #expect(editor.errorMessage == nil)
        #expect(ids(try #require(editor.preview)) == [.integer(3), .integer(4)])
        try #require(await editor.closeAndApply(to: reopened.modelEditor, existingTableNames: reopened.existingTableNames) == nil)
        try #require(try DocumentSaver.save(editor: reopened.layout, source: start, to: end, expectedStamp: nil,
                                            readOnlyRoots: [], backupDirectory: backups).didWrite)

        let final = try open(end)
        let finalTable = try #require(TableDataEncoding.tableData(from: final.workspace.table("Orders")))
        #expect(ids(finalTable) == [.integer(3), .integer(4)])
        let bodies = try #require(final.workspace.metadata).expressionBodies
        #expect(Array(try #require(bodies["Base Qty"]).utf8) == Array(base.utf8))
        #expect(Array(try #require(bodies["Qty"]).utf8) == Array(threshold.utf8))

        final.showQueryEditor()
        let finalEditor = try #require(final.queryEditorState)
        let conflicting = QueryModel(name: "qty", steps: [QueryStep(name: "Source", expression: "0")], enableLoad: false)
        finalEditor.addQuery(conflicting, base: nil)
        let conflict = await finalEditor.closeAndApply(to: final.modelEditor, existingTableNames: final.existingTableNames)
        #expect(conflict?.contains("qty") == true)
        #expect(final.workspace.metadata?.expressionBodies == bodies)
    }

    @Test func editedCSVStepsReplayAndPersistTheirNewRows() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-edit-csv-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let (start, csv) = try makeCSVDocument(root)
        let document = try open(start)
        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)
        #expect(editor.stepEditability(at: 3) == .editable)

        // Đổi thứ tự vẫn đánh giá đúng tham chiếu M tới một binding nằm sau.
        try #require(editor.moveStep(at: 3, by: 1) == nil)
        await editor.refresh()
        #expect(ids(try #require(editor.preview)) == [.integer(1), .integer(2), .integer(3)])
        editor.undo()

        editor.selectStep(2)
        #expect(editor.perform(.reverseRows) == .needsInsertConfirmation)
        try #require(editor.perform(.reverseRows, confirmInsert: true) == .applied)
        await editor.refresh()
        #expect(ids(try #require(editor.preview)) == [.integer(4), .integer(3), .integer(2), .integer(1)])
        editor.undo()

        try "ID\n1\n2\n3\n4\n5\n".write(to: csv, atomically: true, encoding: .utf8)
        try #require(editor.setExpression(at: 3, "Table.FirstN(Types, 5)") == nil)
        try #require(editor.deleteStep(at: 4) == nil)
        try #require(await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
        let end = root.appendingPathComponent("after.pbix")
        try #require(try DocumentSaver.save(editor: document.layout, source: start, to: end, expectedStamp: nil,
                                            readOnlyRoots: [], backupDirectory: root.appendingPathComponent("Backups")).didWrite)
        let reopened = try open(end)
        #expect(reopened.workspace.rowCount("Orders") == 5)
        #expect(reopened.workspace.metadata?.partitionQueries["Orders"]?.contains("Table.FirstN(Types, 5)") == true)
        #expect(reopened.workspace.metadata?.partitionQueries["Orders"]?.contains("Table.LastN") == false)
    }

    @Test func savedRowsSurviveMissingSourceFailedApplyAndUndo() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-missing-csv-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let (start, csv) = try makeCSVDocument(root)
        let document = try open(start)
        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)
        let original = try #require(editor.selectedQuery)
        let savedIDs: [StoredValue] = [.integer(2), .integer(3)]
        let undoDepth = document.layout.undoDepth

        // Một lần xem trước thành công không được dùng thay cho nguồn đã mất lúc Apply.
        try #require(editor.setExpression(at: 3, "Table.FirstN(Types, 4)") == nil)
        editor.selectStep(4)
        await editor.refresh()
        #expect(ids(try #require(editor.preview)) == [.integer(3), .integer(4)])
        try FileManager.default.removeItem(at: csv)
        let reason = await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames)
        #expect(reason?.contains(csv.path) == true)
        #expect(document.layout.undoDepth == undoDepth)
        #expect(ids(try #require(TableDataEncoding.tableData(from: document.workspace.table("Orders")))) == savedIDs)
        #expect(document.workspace.metadata?.partitionQueries["Orders"] == original.source)

        editor.undo()
        editor.selectStep(4)
        await editor.refresh()
        #expect(ids(try #require(editor.preview)) == savedIDs)
        try #require(editor.renameStep(at: 3, to: "Kept First") == nil)
        #expect(editor.selectedQuery?.steps.last?.expression == #"Table.LastN(#"Kept First", 2)"#)
        editor.selectStep(4)
        #expect(editor.perform(.reverseRows) == .applied)
        await editor.refresh()
        #expect(ids(try #require(editor.preview)) == [.integer(3), .integer(2)])
        try #require(await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)

        try #require(editor.setExpression(at: 3, "Table.FirstN(Types, 1)") == nil)
        await editor.refresh()
        #expect(editor.errorMessage?.contains(csv.path) == true)
        let id = try #require(editor.selectedQueryID)
        editor.setEnableLoad(id, false)
        let dropReason = await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames)
        #expect(dropReason == nil)
        #expect(!document.existingTableNames.contains("Orders"))
        #expect(document.workspace.metadata?.expressionBodies["Orders"]?.contains(csv.path) == true)
    }

    @Test func unsupportedPrefixStaysLockedWithFunctionName() async throws {
        let editor = QueryEditorState()
        let data = try TableData(columns: [TableColumn(name: "ID", data: ColumnBuilder.integers([7, 8]))])
        editor.addQuery(QueryEditorState.model(
            name: "Orders", source: "let Source = let get = () => Mystery.Read() in get(), Result = Source in Result",
            tableName: "Orders", locked: true
        ), base: data)
        guard case .locked(let reason) = editor.stepEditability(at: 0) else {
            Issue.record("Phải khoá phần nguồn cần hàm chưa hỗ trợ")
            return
        }
        #expect(reason.contains("Mystery.Read"))
        #expect(editor.setExpression(at: 1, "#table({}, {})") == reason)
        #expect(!editor.canUndo)
        #expect(editor.perform(.keepTopRows(1)) == .applied)
        await editor.refresh()
        #expect(ids(try #require(editor.preview)) == [.integer(7)])

        let local = QueryEditorState()
        local.addQuery(QueryEditorState.model(
            name: "Local", source: #"let Source = let #"Mystery.Read" = () => "Remote.Unknown()" in #"Mystery.Read"() in Source"#,
            tableName: "Local", locked: true
        ), base: data)
        #expect(local.stepEditability(at: 0) == .editable)
    }

    @Test func filterShowsRowsBeforeCellErrorAndApplyKeepsSavedModel() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-filter-error-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let (start, _) = try makeCSVDocument(root)
        let document = try open(start)
        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)
        let source = """
        let
            Source = #table(type table [ID = Int64.Type, Label = text],
                            {{1, "X"}, {2, error "bad label"}, {3, "Y"}})
        in
            Source
        """
        try #require(editor.applyAdvancedSource(source) == nil)
        try #require(editor.perform(.removeEmpty(column: "Label")) == .applied)
        await editor.refresh()
        let preview = try #require(editor.preview)
        #expect(preview.rowCount == 2)
        #expect(preview.value(row: 0, column: 0) == .integer(1))
        #expect(preview.error(row: 1, column: 0)?.contains("bad label") == true)
        #expect(preview.error(row: 1, column: 1)?.contains("bad label") == true)
        let reason = await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames)
        #expect(reason?.contains("bad label") == true)
        #expect(ids(try #require(TableDataEncoding.tableData(from: document.workspace.table("Orders")))) == [.integer(2), .integer(3)])
    }

    @Test func refreshFromCSVWithCellErrorsStillReturnsTheTable() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-refresh-error-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let (start, csv) = try makeCSVDocument(root)
        try "ID\n1\noops\n3\n4\n".write(to: csv, atomically: true, encoding: .utf8)
        let document = try open(start)
        let metadata = try #require(document.workspace.metadata)
        let result = await RefreshCoordinator.evaluateAll(metadata: metadata, existingTable: { _ in nil })
        #expect(result.summary.failed == 0)
        #expect(result.summary.succeeded == 1)
        let refreshed = result.refreshed.first?.data
        #expect(refreshed.map(ids) == [.blank, .integer(3)])
        #expect(refreshed?.error(row: 0, column: 0) != nil)

        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)
        let id = try #require(editor.selectedQueryID)
        #expect(await editor.refreshSource(of: id) == nil)
        await editor.refresh()
        let preview = try #require(editor.preview)
        #expect(ids(preview) == [.blank, .integer(3)])
        #expect(preview.error(row: 0, column: 0) != nil)
    }

    private func makeCSVDocument(_ root: URL) throws -> (pbix: URL, csv: URL) {
        let untitled = try UntitledDocuments.create(root: root)
        let csv = root.appendingPathComponent("orders.csv")
        try "ID\n1\n2\n3\n4\n".write(to: csv, atomically: true, encoding: .utf8)
        let source = """
        let
            Source = Csv.Document(File.Contents(\(StepFactory.quote(csv.path))), [Delimiter=",", Columns=1, Encoding=65001]),
            Headers = Table.PromoteHeaders(Source),
            Types = Table.TransformColumnTypes(Headers, {{"ID", Int64.Type}}),
            First = Table.FirstN(Types, 3),
            Last = Table.LastN(First, 2)
        in
            Last
        """
        let document = try open(untitled)
        let data = try TableData(columns: [TableColumn(name: "ID", data: ColumnBuilder.integers([2, 3]))])
        try #require(TableLoader.apply([LoadedTable(name: "Orders", data: data, queryText: source)],
                                      to: document.modelEditor) == nil)
        let pbix = root.appendingPathComponent("before.pbix")
        try #require(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: pbix,
                                                    readOnlyRoots: [], backupDirectory: root.appendingPathComponent("Backups")).didWrite)
        return (pbix, csv)
    }

    private func open(_ url: URL) throws -> DocumentState {
        DocumentState(workspace: try Workspace(data: Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
    }

    private func ids(_ table: TableData) -> [StoredValue] {
        (0..<table.rowCount).map { table.value(row: $0, column: 0) }
    }
}
