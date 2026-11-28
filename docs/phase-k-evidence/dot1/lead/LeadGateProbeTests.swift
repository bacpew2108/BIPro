// Probe tạm của lead ở cổng ghép đợt 1. Mỗi ca khẳng định hành vi ĐÚNG, nên ca trượt nghĩa là lỗi được tái hiện.
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
@Suite struct LeadGateProbeTests {
    private func state(_ source: String, name: String = "Q") async -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: name, steps: [QueryStep(name: "Source", expression: source)]), base: nil)
        await state.refresh()
        return state
    }

    private func filterModel(_ state: QueryEditorState, column: String, daxType: DAXType) throws -> ColumnFilterModel {
        let table = try #require(state.preview)
        let index = try #require(table.index(ofColumn: column))
        let (options, errors) = ColumnFilterModel.previewOptions(from: table, columnIndex: index)
        return ColumnFilterModel(columnName: column, daxType: daxType, sourceType: table.columns[index].sourceType,
                                 previewOptions: options, previewRowCount: table.rowCount, hasColumnErrors: errors,
                                 loadMoreHandler: { name, limit in await state.distinctValues(column: name, limit: limit) })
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
    }

    @Test func p2LoadMoreOnColumnWithErrorCellDoesNotClaimTheLimit() async throws {
        let state = await state(#"#table(type table [Label = text], {{"a"}, {error "bad"}, {"b"}})"#)
        let model = try filterModel(state, column: "Label", daxType: .string)
        await model.loadMore()
        #expect(model.options.count == 2)
        #expect(model.completeness != .distinctLimitReached(limit: 1000), "completeness: \(model.completeness)")
    }

    @Test func p3UncheckingATimeValueRemovesThatRow() async throws {
        let state = await state(#"#table(type table [T = time], {{#time(13,0,0)}, {#time(14,0,0)}, {#time(15,0,0)}})"#)
        let model = try filterModel(state, column: "T", daxType: .dateTime)
        #expect(model.options.count == 3)
        model.toggleOption(model.options[0].id)
        let command = try #require(model.buildCommand())
        #expect(state.perform(command) == .applied)
        await state.refresh()
        let expression = state.selectedQuery?.steps.last?.expression ?? ""
        #expect(state.preview?.rowCount == 2, "rows: \(state.preview?.rowCount ?? -1), M: \(expression)")
    }

    @Test func p4FilterOnColumnWithSpaceMatchesDesktopFieldAndEnablesClearFilter() async throws {
        let state = await state(#"#table({"Order Id"}, {{1}, {2}})"#)
        #expect(state.perform(.excludeValues(column: "Order Id", values: [.number(1)])) == .applied)
        let expression = try #require(state.selectedQuery?.steps.last?.expression)
        #expect(expression.contains("[Order Id]"), "M: \(expression)")
        #expect(ColumnFilterModel.detectStepState(stepExpression: expression, columnName: "Order Id").hasFilter, "M: \(expression)")
    }

    /// Desktop xếp danh sách giá trị tăng dần (filter-number-menu.png: dữ liệu 0, 1.5, -2, null, ... hiện (null), -2, 0, 1.5, 3).
    @Test func p6FilterValueListIsSortedLikeDesktop() async throws {
        let state = await state(#"#table(type table [Qty = nullable number], {{0}, {1.5}, {-2}, {null}, {3}})"#)
        let model = try filterModel(state, column: "Qty", daxType: .double)
        #expect(model.options.map(\.label).dropFirst().map { $0 } == ["-2", "0", "1.5", "3"], "thứ tự: \(model.options.map(\.label))")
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
