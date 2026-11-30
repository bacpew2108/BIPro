import ColumnStore
import Foundation
import MEngine
import Testing
@testable import BIPro

@MainActor
@Suite("PowerQuery — Cell Preview & Applied Steps X Fixes")
struct PowerQueryGridAndStepFixesTests {

    private func makeInlineQueryState() async throws -> QueryEditorState {
        let state = QueryEditorState()
        let source = #"#table({"Region", "Qty", "Note"}, {{"North", 10, "Long multi#(lf)line text"}, {"South", 20, null}})"#
        let query = QueryModel(
            name: "Sales",
            steps: [QueryStep(name: "Source", expression: source, kind: StepKind.source)],
            lockedStepCount: 0
        )
        state.addQuery(query, base: nil)
        await state.refresh()
        return state
    }

    // MARK: - Bug 1: Cell Value Preview

    @Test("Bấm ô văn bản, số, null trả về CellValuePreview đầy đủ không cắt ngắn")
    func cellValuePreviewScalarAndNull() async throws {
        let state = try await makeInlineQueryState()
        let table = try #require(state.preview)

        let notePreview = try #require(CellValuePreview.make(from: table, row: 0, column: 2))
        #expect(notePreview.columnName == "Note")
        #expect(notePreview.coordinates == CellValuePreview.Coordinates(row: 0, column: 2))
        #expect(notePreview.content == .scalar(text: "Long multi\nline text", isNull: false))
        #expect(notePreview.copyText == "Long multi\nline text")
        #expect(!notePreview.canDrillDown)

        let nullPreview = try #require(CellValuePreview.make(from: table, row: 1, column: 2))
        #expect(nullPreview.content == .scalar(text: "null", isNull: true))
        #expect(nullPreview.copyText == "")

        #expect(CellValuePreview.make(from: table, row: 99, column: 0) == nil)
        #expect(CellValuePreview.make(from: table, row: 0, column: 99) == nil)
    }

    @Test("Bấm ô lỗi trả về nội dung lỗi đầy đủ trong CellValuePreview")
    func cellValuePreviewErrorCell() throws {
        let base = try MTables.build(names: ["Val"], types: [nil], rows: [[.number(1)]])
        let table = try TableData(columns: base.columns,
                                  errorMask: [0: [0: "DataFormat.Error: Couldn't convert to Number"]])

        let preview = try #require(CellValuePreview.make(from: table, row: 0, column: 0))
        #expect(preview.content == .error(message: "DataFormat.Error: Couldn't convert to Number"))
        #expect(preview.copyText == "DataFormat.Error: Couldn't convert to Number")
        #expect(!preview.canDrillDown)
    }

    @Test("Bấm ô cấu trúc (Record, List, Nested Table) xem trước nội dung và cho phép Drill Down")
    func cellValuePreviewStructuredAndNested() throws {
        let rec: MValue = .record([MField(name: "City", value: .text("Hanoi")), MField(name: "Pop", value: .number(8000000))])
        let list: MValue = .list([.text("A"), .text("B"), .text("C")])
        let table = try MTables.build(names: ["Rec", "Items"], types: [nil, nil], rows: [[rec, list]])

        let recPreview = try #require(CellValuePreview.make(from: table, row: 0, column: 0))
        #expect(recPreview.canDrillDown)
        if case .record(let fields, let total) = recPreview.content {
            #expect(total == 2)
            #expect(fields.map(\.name) == ["City", "Pop"])
            #expect(fields.first?.value == "Hanoi")
        } else {
            Issue.record("Expected record preview")
        }

        let listPreview = try #require(CellValuePreview.make(from: table, row: 0, column: 1))
        #expect(listPreview.canDrillDown)
        #expect(listPreview.content == .list(items: ["A", "B", "C"], totalCount: 3))

        let sub = try MTables.build(names: ["K", "V"], types: [nil, nil], rows: [[.text("x"), .number(42)]])
        let baseParent = try MTables.build(names: ["Nested"], types: [nil], rows: [[.text("Table")]])
        let parent = try TableData(columns: baseParent.columns, nested: [0: [sub]])
        let nestedPreview = try #require(CellValuePreview.make(from: parent, row: 0, column: 0))
        #expect(nestedPreview.canDrillDown)
        if case .table(let cols, let rows, let total) = nestedPreview.content {
            #expect(cols == ["K", "V"])
            #expect(total == 1)
            #expect(rows == [["x", "42"]])
        } else {
            Issue.record("Expected nested table preview")
        }
    }

    // MARK: - Bug 3: Applied Steps X Delete & Rollback

    @Test("Không cho xoá bước đầu tiên (Source) khi có nhiều bước — khớp Desktop role-first")
    func cannotDeleteFirstStep() async throws {
        let state = try await makeInlineQueryState()
        #expect(state.perform(.reverseRows) == .applied)
        await state.refresh()
        #expect(state.selectedQuery?.steps.count == 2)

        let error = state.deleteStep(at: 0)
        #expect(error != nil)
        #expect(state.selectedQuery?.steps.count == 2)
        #expect(state.selectedQuery?.steps.first?.name == "Source")
    }

    @Test("Xoá bước giữa quay về bước liền trước (index - 1) thay vì nhảy sang bước lỗi phía sau")
    func deletingIntermediateStepSelectsPreviousStep() async throws {
        let state = try await makeInlineQueryState()
        #expect(state.perform(.renameColumns([ColumnRename(old: "Region", new: "Area")])) == .applied)
        #expect(state.perform(.keepTopRows(1)) == .applied)
        await state.refresh()
        #expect(state.selectedQuery?.steps.count == 3)

        // Xoá bước giữa (index 1: Renamed Columns) → phải chọn về bước trước (index 0: Source)
        #expect(state.deleteStep(at: 1) == nil)
        #expect(state.selectedStepIndex == 0)
        await state.refresh()
        #expect(state.errorMessage == nil)
        #expect(state.preview?.rowCount == 2)
    }

    @Test("Xoá bước bị lỗi ở cuối quay lại bước trước sạch lỗi và dọn stepErrors")
    func deletingBrokenLastStepReturnsCleanlyToPrevious() async throws {
        let state = try await makeInlineQueryState()
        #expect(state.perform(.keepTopRows(1)) == .applied)
        let brokenName = try #require(state.selectedQuery?.steps.last?.name)
        #expect(state.setExpression(at: 1, "Table.SelectRows(Source, each [MissingCol] = 1)") == nil)
        await state.refresh()
        #expect(state.errorMessage != nil)
        #expect(state.stepErrors[brokenName] != nil)

        #expect(state.deleteStep(at: 1) == nil)
        #expect(state.selectedStepIndex == 0)
        #expect(state.stepErrors[brokenName] == nil)
        await state.refresh()
        #expect(state.errorMessage == nil)
        #expect(state.preview?.rowCount == 2)
    }

    @Test("Xoá bước thêm sau phần nguồn đã lưu giữ nguyên bảng nền và quay lại bước cuối nguồn không lỗi")
    func deletingStepAfterSavedPrefixKeepsSavedBaseTable() async throws {
        let state = QueryEditorState()
        let saved = try MTables.build(names: ["ID"], types: [nil], rows: [[.number(1)], [.number(2)], [.number(3)]])
        let source = #"let Source = Csv.Document(File.Contents("C:\missing\file.csv")), #"Promoted Headers" = Table.PromoteHeaders(Source) in #"Promoted Headers""#
        let model = QueryEditorState.model(name: "Orders", source: source, tableName: "Orders", locked: true)
        state.addQuery(model, base: saved)
        await state.refresh()
        #expect(state.preview?.rowCount == 3)
        #expect(state.deletingRereadsSource(at: 1) == true)

        // Thêm bước mới sau phần nguồn đã lưu
        #expect(state.perform(.keepTopRows(1)) == .applied)
        await state.refresh()
        #expect(state.preview?.rowCount == 1)
        #expect(state.deletingRereadsSource(at: 2) == false)

        // Bấm X xoá bước vừa thêm (index 2) → quay lại bước 1 với bảng đã lưu, không lỗi file missing
        #expect(state.deleteStep(at: 2) == nil)
        #expect(state.selectedStepIndex == 1)
        await state.refresh()
        #expect(state.errorMessage == nil)
        #expect(state.preview?.rowCount == 3)
    }
}
