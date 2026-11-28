import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

@Suite @MainActor
struct QueryDesktopRoundTripTests {
    @Test func closingWithPendingChangesKeepsTheEditorDraft() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-pq-draft-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let document = try open(UntitledDocuments.create(root: root))
        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)
        var query = QueryEditorState.model(name: "Pending", source: #"let Source = #table({"ID"}, {{1}, {2}}) in Source"#,
                                           tableName: nil, locked: false)
        query.appliedSource = nil
        editor.addQuery(query, base: nil)
        try #require(editor.perform(.keepTopRows(1)) == .applied)

        document.closeQueryEditor()
        #expect(document.queryEditorState == nil)
        #expect(!document.workspace.userTables.contains { $0.name == "Pending" })
        document.showQueryEditor()
        let reopened = try #require(document.queryEditorState)
        #expect(reopened === editor)
        #expect(reopened.selectedQuery?.steps.last?.name == "Kept First Rows")
        await reopened.refresh()
        #expect(reopened.preview?.rowCount == 1)

        document.closeQueryEditor()
        let data = try TableData(columns: [TableColumn(name: "ID", data: ColumnBuilder.integers([3]))])
        document.showQueryEditor(loaded: [LoadedTable(name: "Pending", data: data, status: .new)])
        #expect(editor.queries.count == 2)
        #expect(Set(editor.queries.map(\.name)).count == 2)
        #expect(editor.queries.first?.steps.last?.name == "Kept First Rows")

        document.closeQueryEditor()
        document.discardDeferredQueryChanges()
        document.showQueryEditor()
        #expect(document.queryEditorState?.queries.contains { $0.name == "Pending" } == false)
    }

    @Test func savesColumnTransformsAndReappliesDependentQuery() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-pq-roundtrip-\(UUID())",
                                                                               isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let backups = root.appendingPathComponent("Backups", isDirectory: true)
        let baseline = root.appendingPathComponent("bipro-pq-before-apply.pbix")
        let updated = root.appendingPathComponent("bipro-pq-after-apply.pbix")
        let document = try open(untitled)
        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)

        var source = QueryEditorState.model(name: "PQSource", source: """
            let
                Source = #table({"ID", "Amount", "Discard"}, {{1, "1.234,50", "x"}, {2, "9,25", "y"}, {3, "10,00", "z"}}),
                #"Typed ID" = Table.TransformColumnTypes(Source, {{"ID", Int64.Type}})
            in
                #"Typed ID"
            """, tableName: nil, locked: false)
        source.appliedSource = nil
        editor.addQuery(source, base: nil)

        let choose = QueryRibbonContext(selectedColumns: ["ID", "Amount"], allColumns: ["ID", "Amount", "Discard"])
        #expect(editor.perform(try #require(QueryRibbonCommand.chooseColumns.stepCommand(context: choose))) == .applied)
        let amount = QueryRibbonContext(selectedColumns: ["Amount"], allColumns: ["ID", "Amount"])
        #expect(editor.perform(try #require(QueryRibbonCommand.moveToBeginning.stepCommand(context: amount))) == .applied)
        var locale = amount
        locale.localeColumnType = .decimal
        locale.culture = "vi-VN"
        #expect(editor.perform(try #require(QueryRibbonCommand.changeTypeUsingLocale.stepCommand(context: locale))) == .applied)
        #expect(editor.perform(try #require(QueryRibbonCommand.duplicateColumn.stepCommand(context: amount))) == .applied)

        var dependent = QueryEditorState.model(name: "PQDependent", source: """
            let
                Source = PQSource,
                #"Kept Last Rows" = Table.LastN(Source, 2)
            in
                #"Kept Last Rows"
            """, tableName: nil, locked: false)
        dependent.appliedSource = nil
        editor.addQuery(dependent, base: nil)
        #expect(await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
        #expect(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: baseline,
                                               readOnlyRoots: [], backupDirectory: backups).didWrite)

        let reopened = try open(baseline)
        try check(reopened.workspace, table: "PQSource", amounts: [1234.5, 9.25, 10])
        try check(reopened.workspace, table: "PQDependent", amounts: [9.25, 10])
        reopened.showQueryEditor()
        let reopenedEditor = try #require(reopened.queryEditorState)
        let sourceQuery = try #require(reopenedEditor.queries.first { $0.name == "PQSource" })
        reopenedEditor.selectQuery(sourceQuery.id)
        reopenedEditor.selectStep(0)
        await reopenedEditor.refresh()
        #expect(reopenedEditor.preview?.columns.map(\.name) == ["ID", "Amount", "Discard"])
        #expect(reopenedEditor.preview?.value(row: 0, column: 1) == .string("1.234,50"))

        reopenedEditor.selectStep(sourceQuery.steps.count - 1)
        #expect(reopenedEditor.perform(.keepTopRows(2)) == .applied)
        #expect(await reopenedEditor.closeAndApply(to: reopened.modelEditor, existingTableNames: reopened.existingTableNames) == nil)
        #expect(try DocumentSaver.save(editor: reopened.layout, source: baseline, to: updated, expectedStamp: nil,
                                       readOnlyRoots: [], backupDirectory: backups).didWrite)

        let final = try open(updated)
        try check(final.workspace, table: "PQSource", amounts: [1234.5, 9.25])
        try check(final.workspace, table: "PQDependent", amounts: [1234.5, 9.25])
        let partitions = try #require(final.workspace.metadata).partitionQueries
        #expect(partitions["PQSource"] == reopenedEditor.selectedQuery?.source)
        #expect(partitions["PQDependent"] == dependent.source)
        let steps = try MQuery.parse(try #require(partitions["PQSource"])).steps
        #expect(steps.map(\.name) == ["Source", "Typed ID", "Removed Other Columns", "Reordered Columns",
                                     "Changed Type with Locale", "Duplicated Column", "Kept First Rows"])

        try exportFixtures([baseline, updated])
    }

    @Test func sourceChangesReachLoadedQueriesThroughASavedHiddenQuery() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-pq-hidden-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let backups = root.appendingPathComponent("Backups", isDirectory: true)
        let baseline = root.appendingPathComponent("bipro-pq-hidden-before.pbix")
        let updated = root.appendingPathComponent("bipro-pq-hidden-after.pbix")
        let document = try open(untitled)
        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)
        let source: [(name: String, m: String)] = [
            ("PQInput", #"let Source = #table(type table [ID = Int64.Type], {{1}, {2}, {3}}) in Source"#),
            ("PQIntermediate", #"let Source = PQInput, #"Skipped First Row" = Table.Skip(Source, 1) in #"Skipped First Row""#),
            ("PQOutput", #"let Source = PQIntermediate, #"Kept Last Row" = Table.LastN(Source, 1) in #"Kept Last Row""#),
        ]
        for (name, m) in source {
            var query = QueryEditorState.model(name: name, source: m, tableName: nil, locked: false)
            query.appliedSource = nil
            editor.addQuery(query, base: nil)
            if name == "PQIntermediate" { editor.setEnableLoad(query.id, false) }
        }
        try #require(await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
        try #require(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: baseline,
                                                    readOnlyRoots: [], backupDirectory: backups).didWrite)

        let intermediateM = try MQuery.parse(source[1].m).source
        let outputM = try MQuery.parse(source[2].m).source
        let reopened = try open(baseline)
        try checkHiddenPipeline(reopened.workspace, outputID: 3, intermediateM: intermediateM, outputM: outputM)
        reopened.showQueryEditor()
        let reopenedEditor = try #require(reopened.queryEditorState)
        let input = try #require(reopenedEditor.queries.first { $0.name == "PQInput" })
        let middle = try #require(reopenedEditor.queries.first { $0.name == "PQIntermediate" })
        let output = try #require(reopenedEditor.queries.first { $0.name == "PQOutput" })
        #expect(!middle.enableLoad)
        reopenedEditor.selectQuery(input.id)
        try #require(reopenedEditor.perform(.keepTopRows(2)) == .applied)
        reopenedEditor.selectQuery(output.id)
        await reopenedEditor.refresh()
        #expect(reopenedEditor.preview?.value(row: 0, column: 0) == .integer(2))
        try #require(await reopenedEditor.closeAndApply(to: reopened.modelEditor, existingTableNames: reopened.existingTableNames) == nil)
        try #require(try DocumentSaver.save(editor: reopened.layout, source: baseline, to: updated, expectedStamp: nil,
                                           readOnlyRoots: [], backupDirectory: backups).didWrite)

        let final = try open(updated)
        try checkHiddenPipeline(final.workspace, outputID: 2, intermediateM: intermediateM, outputM: outputM)
        #expect(final.workspace.rowCount("PQInput") == 2)
        try exportFixtures([baseline, updated])
    }

    @Test func reopeningSavedDatesKeepsDateAndDatetimeDistinctInPreview() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-pq-date-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let saved = root.appendingPathComponent("dates.pbix")
        let backups = root.appendingPathComponent("Backups", isDirectory: true)
        let document = try open(untitled)
        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)
        let m = #"let Source = #table(type table [Day = date, Stamp = datetime], {{#date(2025,1,1), #datetime(2025,1,1,0,0,0)}}) in Source"#
        var query = QueryEditorState.model(name: "Dates", source: m, tableName: nil, locked: false)
        query.appliedSource = nil
        editor.addQuery(query, base: nil)
        try #require(await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
        try #require(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: saved,
                                                    readOnlyRoots: [], backupDirectory: backups).didWrite)

        let reopened = try open(saved)
        reopened.showQueryEditor()
        let reopenedEditor = try #require(reopened.queryEditorState)
        let restored = try #require(reopenedEditor.queries.first { $0.name == "Dates" })
        reopenedEditor.selectQuery(restored.id)
        await reopenedEditor.refresh()
        let preview = try #require(reopenedEditor.preview)
        let serial = 45_658.0
        #expect(MTables.cell(preview, row: 0, column: 0) == .date(serial))
        #expect(MTables.cell(preview, row: 0, column: 1) == .dateTime(serial))
    }

    @Test func transformationMatrixCanBeReopenedWithMAndResults() async throws {
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let m = try String(contentsOf: project.appendingPathComponent("docs/phase-f-evidence/pq-editor-transform-checks.m"),
                           encoding: .utf8)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-pq-checks-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let saved = root.appendingPathComponent("bipro-pq-transform-verified.pbix")
        let backups = root.appendingPathComponent("Backups", isDirectory: true)
        let document = try open(untitled)
        document.showQueryEditor()
        let editor = try #require(document.queryEditorState)
        var query = QueryEditorState.model(name: "PQChecks", source: m, tableName: nil, locked: false)
        query.appliedSource = nil
        editor.addQuery(query, base: nil)
        let preview = try await editor.evaluateFull(query)
        let failures = (0..<preview.rowCount).filter { preview.value(row: $0, column: 1) != .boolean(true) }
            .map { String(describing: preview.value(row: $0, column: 0)) + ": " + (preview.error(row: $0, column: 1) ?? "false") }
        try #require(preview.rowCount == 17)
        try #require(failures.isEmpty, "Unexpected transformation results: \(failures)")
        try #require(await editor.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames) == nil)
        try #require(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: saved,
                                                    readOnlyRoots: [], backupDirectory: backups).didWrite)
        let reopened = try open(saved)
        let stored = try #require(TableDataEncoding.tableData(from: reopened.workspace.table("PQChecks")))
        #expect(MTables.identical(stored, preview))
        #expect(reopened.workspace.metadata?.partitionQueries["PQChecks"] == query.source)
        try exportFixtures([saved])
    }

    private func checkHiddenPipeline(_ workspace: Workspace, outputID: Int64, intermediateM: String, outputM: String) throws {
        let metadata = try #require(workspace.metadata)
        #expect(!workspace.userTables.contains { $0.name == "PQIntermediate" })
        #expect(metadata.expressionBodies["PQIntermediate"] == intermediateM)
        #expect(metadata.partitionQueries["PQOutput"] == outputM)
        let output = try #require(TableDataEncoding.tableData(from: workspace.table("PQOutput")))
        #expect(output.rowCount == 1)
        #expect(output.value(row: 0, column: 0) == .integer(outputID))
    }

    private func exportFixtures(_ files: [URL]) throws {
        guard let directory = ProcessInfo.processInfo.environment["BIPRO_PQ_FIXTURE_DIR"] else { return }
        let destination = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        for file in files {
            try Data(contentsOf: file).write(to: destination.appendingPathComponent(file.lastPathComponent), options: .atomic)
        }
    }

    private func open(_ file: URL) throws -> DocumentState {
        DocumentState(workspace: try Workspace(data: Data(contentsOf: file)), fileName: file.lastPathComponent, fileURL: file)
    }

    private func check(_ workspace: Workspace, table: String, amounts: [Double]) throws {
        let metadata = try #require(workspace.metadata)
        let columns = metadata.columns.filter { $0.tableName == table && $0.kind == .data }
        #expect(columns.map(\.name) == ["Amount", "ID", "Amount - Copy"])
        #expect(columns.map(\.dataType) == [.double, .int64, .double])
        #expect(workspace.rowCount(table) == amounts.count)
        let values = try #require(TableDataEncoding.tableData(from: workspace.table(table)))
        #expect((0..<values.rowCount).map { values.value(row: $0, column: 0) } == amounts.map(StoredValue.double))
        #expect((0..<values.rowCount).map { values.value(row: $0, column: 2) } == amounts.map(StoredValue.double))
    }
}
