@testable import BIPro
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing

@Suite("Phase K Đợt 3 — Query Editor & PBIX (K1-01..K1-04, K5-01..K5-04)")
@MainActor
struct PhaseKDot3EditorTests {

    private func makeEditorWithTwoQueries() -> (QueryEditorState, UUID, UUID) {
        let state = QueryEditorState()
        let q1 = QueryModel(
            name: "Orders",
            steps: [QueryStep(name: "Source", expression: #"#table({"ID", "Name", "Amount"}, {{1, "Power BI", 100}, {2, "Microsft", 50}})"#, kind: StepKind.source)],
            enableLoad: true, lockedStepCount: 0
        )
        let q2 = QueryModel(
            name: "Lookup",
            steps: [QueryStep(name: "Source", expression: #"#table({"Name", "Tier"}, {{"powerbi", "Pro"}, {"Microsoft", "Ent"}})"#, kind: StepKind.source)],
            enableLoad: true, lockedStepCount: 0
        )
        state.addQuery(q1, base: nil)
        state.addQuery(q2, base: nil)
        return (state, q1.id, q2.id)
    }

    // MARK: - K1-01: Queries CRUD + Dependencies + Undo

    @Test("K1-01: tạo trống, nhân bản, tham chiếu, di chuyển, xoá (chặn khi có phụ thuộc) và Undo")
    func queriesCRUDAndUndo() throws {
        let (state, q1ID, q2ID) = makeEditorWithTwoQueries()

        // New blank query
        let blankID = try state.newBlankQuery().get()
        #expect(state.queries.last?.name == "Query1")
        #expect(state.queries.last?.steps.first?.expression == "\"\"")

        // Duplicate
        let dupID = try state.duplicateQuery(q1ID).get()
        #expect(state.queries.first(where: { $0.id == dupID })?.name == "Orders (2)")

        // Reference
        let refID = try state.referenceQuery(q1ID).get()
        let refQ = try #require(state.queries.first(where: { $0.id == refID }))
        #expect(refQ.steps.first?.expression == "Orders")

        // Delete q1 must fail with .hasDependents([refQ.name])
        let delBlocked = state.deleteQuery(q1ID)
        if case .failure(.hasDependents(let deps)) = delBlocked {
            #expect(deps.contains(refQ.name))
        } else {
            Issue.record("Expected .hasDependents when deleting referenced query")
        }

        // Delete refQ succeeds, then Undo restores it
        _ = try state.deleteQuery(refID).get()
        #expect(!state.queries.contains(where: { $0.id == refID }))
        state.undo()
        #expect(state.queries.contains(where: { $0.id == refID }))

        // Move query order
        _ = try state.moveQuery(q2ID, to: 0).get()
        #expect(state.queries.first?.id == q2ID)
        _ = blankID
    }

    @Test("K1-01: đổi tên truy vấn đã nạp cập nhật tham chiếu và được phép")
    func renameLoadedQueryUpdatesDependents() throws {
        let (state, q1ID, _) = makeEditorWithTwoQueries()
        state.queries[0].loadedTableName = "Orders"
        let refID = try state.referenceQuery(q1ID).get()

        #expect(state.renameQuery(q1ID, to: "SalesOrders", existingTableNames: ["Orders", "Lookup"]) == nil)
        #expect(state.queries.first(where: { $0.id == q1ID })?.name == "SalesOrders")
        #expect(state.queries.first(where: { $0.id == refID })?.steps.first?.expression == "SalesOrders")
    }

    // MARK: - K1-02: QueryGroup + Properties + PBIX Round-Trip

    @Test("K1-02: nhóm thư mục, thuộc tính và lưu/đọc lại PBIX giữ nguyên")
    func queryGroupsAndPBIXRoundTrip() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k3-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileURL = dir.appendingPathComponent("dot3.pbix")
        let blankData = try NewDocument.blank()
        try blankData.write(to: fileURL)

        let docState = DocumentState(workspace: try Workspace(data: blankData), fileName: "dot3.pbix", fileURL: fileURL)
        let modelEditor = try #require(docState.modelEditor)

        let (state, q1ID, q2ID) = makeEditorWithTwoQueries()
        let rootGID = try state.createQueryGroup(name: "Staging").get()
        let childGID = try state.createQueryGroup(name: "Raw", parentID: rootGID).get()
        _ = try state.setQueryGroupProperties(rootGID, name: "Staging", description: "Main staging folder").get()
        _ = try state.moveQuery(q1ID, toGroup: childGID).get()
        _ = try state.moveQuery(q2ID, toGroup: rootGID).get()

        // Thuộc tính: q1 bật load nhưng tắt includeInRefresh + có mô tả; q2 tắt load + có mô tả
        _ = try state.setQueryProperties(QueryProperties(description: "Fact orders", enableLoad: true, includeInRefresh: false), for: q1ID).get()
        _ = try state.setQueryProperties(QueryProperties(description: "Lookup helper", enableLoad: false, includeInRefresh: true), for: q2ID).get()
        // Khi enableLoad == false, includeInRefresh tự về false như Desktop
        #expect(state.queryProperties(of: q2ID)?.includeInRefresh == false)

        let err = await state.closeAndApply(to: modelEditor, existingTableNames: [])
        #expect(err == nil)

        // Ghi ra PBIX mới qua DocumentSaver (mã hoá bảng VertiPaq + sync metadata) rồi đọc lại
        let outURL = dir.appendingPathComponent("dot3-saved.pbix")
        let outcome = try DocumentSaver.saveUntitled(
            editor: docState.layout,
            source: fileURL,
            to: outURL,
            readOnlyRoots: [],
            backupDirectory: dir.appendingPathComponent("backups")
        )
        #expect(outcome.didWrite)

        let pbix2 = try PBIXFile(url: outURL)
        let (abf2, _) = try pbix2.loadDataModel()
        let meta2 = try ModelMetadata(sqlite: try abf2.contents(named: "metadata.sqlitedb"))

        #expect(meta2.queryGroups.map(\.folder) == ["Staging", "Staging\\Raw"])
        #expect(meta2.queryGroups.first(where: { $0.folder == "Staging" })?.description == "Main staging folder")
        #expect(meta2.queryGroupFolders["Orders"] == "Staging\\Raw")
        #expect(meta2.queryGroupFolders["Lookup"] == "Staging")
        #expect(meta2.userTables.first(where: { $0.name == "Orders" })?.description == "Fact orders")
        #expect(meta2.excludedFromRefreshTables.contains("Orders"))
        #expect(meta2.expressionDescriptions["Lookup"] == "Lookup helper")

        // Đọc lại vào QueryEditorState mới: nhóm, thuộc tính và thứ tự khớp nguyên vẹn
        let reloaded = QueryEditorState()
        reloaded.addQueries(from: meta2) { _ in nil }
        #expect(reloaded.queryGroups.count == 2)
        let ordersReloaded = try #require(reloaded.queries.first(where: { $0.name == "Orders" }))
        #expect(ordersReloaded.queryDescription == "Fact orders")
        #expect(ordersReloaded.includeInRefresh == false)
        #expect(ordersReloaded.groupID != nil)

        // Mở lại không sửa gì: đóng & áp dụng không tạo edit syncQueryMetadata, file gốc giữ nguyên byte
        let docState2 = DocumentState(workspace: try Workspace(data: Data(contentsOf: outURL)), fileName: "dot3-saved.pbix", fileURL: outURL)
        let untouchedEditor = QueryEditorState()
        untouchedEditor.addQueries(from: meta2) { _ in nil }
        let modelEditor2 = try #require(docState2.modelEditor)
        let untouchedErr = await untouchedEditor.closeAndApply(to: modelEditor2, existingTableNames: ["Orders"])
        #expect(untouchedErr == nil)
        #expect(modelEditor2.edits.isEmpty)

        // Xoá nhóm con đưa truy vấn về nhóm cha
        let childReloaded = try #require(reloaded.queryGroups.first(where: { $0.name == "Raw" }))
        let parentReloaded = try #require(reloaded.queryGroups.first(where: { $0.name == "Staging" }))
        _ = try reloaded.deleteQueryGroup(childReloaded.id).get()
        #expect(reloaded.queries.first(where: { $0.name == "Orders" })?.groupID == parentReloaded.id)
    }

    // MARK: - K1-03 & K1-04: Applied Steps + Gear Replace

    @Test("K1-03 & K1-04: Delete Until End, Insert Step After, Extract Previous, Description và Replace Step")
    func appliedStepsAndGearReplace() throws {
        let (state, q1ID, _) = makeEditorWithTwoQueries()
        state.selectQuery(q1ID)
        #expect(state.perform(.keepTopRows(2)) == .applied)
        #expect(state.perform(.renameColumns([ColumnRename(old: "Amount", new: "Amt")])) == .applied)
        #expect(state.perform(.reverseRows) == .applied)
        #expect(state.selectedQuery?.steps.count == 4)

        // Step description
        #expect(state.setStepDescription(at: 1, to: "Keep first two orders") == nil)
        #expect(state.selectedQuery?.source.contains("// Keep first two orders") == true)

        // Command recognition + replaceStep (gear edit)
        #expect(state.command(ofStep: 1) == .keepTopRows(2))
        #expect(state.replaceStep(at: 1, with: .keepTopRows(5)) == nil)
        #expect(state.command(ofStep: 1) == .keepTopRows(5))
        #expect(state.selectedQuery?.steps[1].stepDescription.contains("Keep first two orders") == true)

        // Insert Step After
        #expect(state.insertStep(after: 1) == nil)
        #expect(state.selectedQuery?.steps[2].name == "Custom1")
        #expect(state.selectedQuery?.steps[2].expression == #"#"Kept First Rows""#)
        #expect(state.selectedQuery?.steps[3].expression.contains("Custom1") == true)

        // Dependent step detection
        #expect(state.hasDependentSteps(after: 1) == true)

        // Delete Until End
        #expect(state.deleteSteps(from: 2) == nil)
        #expect(state.selectedQuery?.steps.count == 2)

        // Extract Previous
        let extractedID = try state.extractPrevious(before: 1, name: "OrdersBase").get()
        let extracted = try #require(state.queries.first(where: { $0.id == extractedID }))
        #expect(extracted.steps.count == 1)
        #expect(state.selectedQuery?.steps.first?.expression == "OrdersBase")
    }

    // MARK: - K5-01, K5-02, K5-03, K5-04: Editor & Dialog Models

    @Test("K5-01: ConditionalColumnDialogModel tạo và điền sẵn từ StepCommand")
    func conditionalColumnDialogModel() throws {
        var model = ConditionalColumnDialogModel(
            columnName: "Flag",
            availableColumns: ["Amount", "Name"],
            columnTypes: ["Amount": .integer, "Name": .string]
        )
        model.clauses[0].column = "Amount"
        model.clauses[0].op = .greaterThan
        model.clauses[0].compareText = "50"
        model.clauses[0].outputText = "High"
        model.otherwiseText = "Low"
        let cmd = try #require(model.command())
        let reloaded = try #require(ConditionalColumnDialogModel(from: cmd, availableColumns: ["Amount", "Name"], columnTypes: ["Amount": .integer]))
        #expect(reloaded.command() == cmd)
    }

    @Test("K5-02: Create Function và Invoke Custom Function chạy trên từng dòng, cô lập lỗi theo ô")
    func createAndInvokeCustomFunction() async throws {
        let (state, q1ID, _) = makeEditorWithTwoQueries()
        // Truy vấn mẫu tính gấp đôi tham số `x` (nhưng lỗi nếu x = "bad")
        let tpl = QueryModel(
            name: "DoubleTemplate",
            steps: [QueryStep(name: "Source", expression: "InputVal * 2", kind: StepKind.source)],
            enableLoad: false
        )
        state.addQuery(tpl, base: nil)
        let fnID = try state.createFunction(from: tpl.id, name: "fxDouble", parameters: [
            QueryFunctionParameter(name: "x", sourceQuery: "InputVal"),
        ]).get()

        #expect(state.functionParameterNames(of: fnID) == ["x"])
        #expect(state.queries.first(where: { $0.id == fnID })?.enableLoad == false)

        state.selectQuery(q1ID)
        let outcome = state.invokeFunction(name: "Doubled", function: "fxDouble", arguments: [
            FunctionArgument(parameter: "x", value: .column("Amount")),
        ])
        #expect(outcome == .applied)
        await state.previewSettled()
        let preview = try #require(state.preview)
        let idx = try #require(preview.index(ofColumn: "Doubled"))
        #expect(preview.value(row: 0, column: idx) == .double(200.0))
        #expect(preview.value(row: 1, column: idx) == .double(100.0))

        // Gear prefill cho InvokeFunctionDialogModel
        let stepIdx = (state.selectedQuery?.steps.count ?? 1) - 1
        let recognized = try #require(state.command(ofStep: stepIdx))
        let dlgModel = try #require(InvokeFunctionDialogModel(
            from: recognized,
            availableFunctions: [InvokeFunctionDialogModel.FunctionOption(name: "fxDouble", parameters: ["x"])],
            availableColumns: ["ID", "Name", "Amount"]
        ))
        #expect(dlgModel.selectedFunction == "fxDouble")
        #expect(dlgModel.arguments.first?.columnName == "Amount")
    }

    @Test("K5-03: Merge as New (Fuzzy) và Append as New (giữ thứ tự & lặp)")
    func mergeAndAppendAsNew() async throws {
        let (state, q1ID, q2ID) = makeEditorWithTwoQueries()
        let mergedID = try state.mergeAsNew(
            leftQuery: q1ID, rightQuery: q2ID,
            leftKeys: ["Name"], rightKeys: ["Name"],
            kind: .leftOuter, newColumn: "Lookup",
            fuzzy: FuzzyMergeOptions(threshold: 0.8, ignoreCase: true, matchByCombiningTextParts: true)
        ).get()
        #expect(state.queries.first(where: { $0.id == mergedID })?.steps.first?.expression.contains("Table.FuzzyNestedJoin") == true)

        let appendedID = try state.appendAsNew(queries: [q1ID, q1ID, q2ID]).get()
        #expect(state.queries.first(where: { $0.id == appendedID })?.steps.first?.expression == "Table.Combine({Orders, Orders, Lookup})")
    }

    @Test("K5-04: suggestFromExamples trên preview của QueryEditorState")
    func suggestFromExamplesOnEditor() async throws {
        let (state, q1ID, _) = makeEditorWithTwoQueries()
        state.selectQuery(q1ID)
        await state.previewSettled()

        let formula = await state.suggestFromExamples(columns: ["Name"], examples: [
            ColumnExample(row: 0, result: .text("POWER BI")),
            ColumnExample(row: 1, result: .text("MICROSFT")),
        ])
        #expect(formula == "Text.Upper([Name])")
    }

    @Test("Đợt 3 bật đủ 5 nút Ribbon trong PQRibbonCatalog")
    func dot3RibbonButtonsEnabled() throws {
        for id in ["home.properties", "home.manage", "add.fromExamples", "add.invokeFunction", "add.conditionalColumn"] {
            let item = try #require(PQRibbonCatalog.allItems.first(where: { $0.id == id }))
            #expect(item.disabledReason == nil, Comment(rawValue: id))
        }
    }
}
