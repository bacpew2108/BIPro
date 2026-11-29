// Khác biệt V-1…V-11 với Power BI Desktop (docs/phase-k-evidence/dot1/lead/desktop/QUAN-SAT-UI.md).
import ColumnStore
import Foundation
@testable import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
@Suite struct DesktopMatchTests {
    private func state(_ steps: [(String, String)]) async -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: steps.map { QueryStep(name: $0.0, expression: $0.1) }), base: nil)
        await state.refresh()
        return state
    }

    private let letters = #"#table(type table [N = Int64.Type, S = text], {{1, "beta"}, {2, "Alpha"}, {3, "alpha"}, {4, "Beta"}, {5, "Zed"}})"#

    private func names(_ state: QueryEditorState) -> [String] { state.selectedQuery?.steps.map(\.name) ?? [] }
    private func expression(_ state: QueryEditorState, _ index: Int) -> String { state.selectedQuery?.steps[index].expression ?? "" }

    private func uncheck(_ labels: [String], in model: ColumnFilterModel) {
        for option in model.options where labels.contains(option.label) { model.toggleOption(option.id) }
    }

    /// Tích hết như người dùng: từ trạng thái trung gian phải bấm hai lần (V-13).
    private func selectAll(_ model: ColumnFilterModel) {
        while model.selectAllState != .all { model.toggleSelectAll() }
    }

    private func unchecked(_ model: ColumnFilterModel) -> [String] {
        model.options.filter { !model.selectedIDs.contains($0.id) }.map(\.label)
    }

    // MARK: V-2: lọc từ danh sách ở bước giữa không hỏi

    @Test func valueFilterOnAMiddleStepInsertsWithoutAsking() async throws {
        let state = await state([("Source", letters), ("Reversed Rows", "Table.ReverseRows(Source)")])
        state.selectStep(0)
        await state.refresh()
        let model = try #require(await state.columnFilter(for: "S"))
        uncheck(["Beta"], in: model)
        let command = try #require(model.buildCommand())
        #expect(state.applyColumnFilter(command, from: model) == .applied)
        #expect(names(state) == ["Source", "Filtered Rows", "Reversed Rows"])
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([S] <> "Beta"))"#)
        #expect(expression(state, 2) == #"Table.ReverseRows(#"Filtered Rows")"#)
    }

    // MARK: V-1: lọc tiếp trên bước lọc theo danh sách thì sửa chính bước đó

    @Test func reopeningTheFilterShowsRemovedValuesAndEditsTheSameStep() async throws {
        let state = await state([("Source", letters), ("Filtered Rows", #"Table.SelectRows(Source, each ([S] <> "Beta"))"#),
                                 ("Reversed Rows", #"Table.ReverseRows(#"Filtered Rows")"#)])
        state.selectStep(1)
        await state.refresh()
        let model = try #require(await state.columnFilter(for: "S"))
        #expect(model.options.count == 5)
        #expect(unchecked(model) == ["Beta"])
        #expect(model.hasActiveFilter)
        uncheck(["Zed"], in: model)
        let command = try #require(model.buildCommand())
        #expect(state.applyColumnFilter(command, from: model) == .applied)
        #expect(names(state) == ["Source", "Filtered Rows", "Reversed Rows"])
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([S] <> "Beta" and [S] <> "Zed"))"#)
        #expect(state.selectedStepIndex == 1)
        await state.refresh()
        #expect(state.preview?.rowCount == 3)
        state.undo()
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([S] <> "Beta"))"#)
    }

    @Test func aKeepListFilterReopensWithOnlyItsValuesChecked() async throws {
        let state = await state([("Source", letters), ("Filtered Rows", #"Table.SelectRows(Source, each ([S] = "Alpha" or [S] = "Zed"))"#)])
        let model = try #require(await state.columnFilter(for: "S"))
        #expect(Set(unchecked(model)) == ["beta", "alpha", "Beta"])
        uncheck(["alpha"], in: model)   // tích thêm
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        await state.refresh()
        #expect(names(state) == ["Source", "Filtered Rows"])
        #expect(state.preview?.rowCount == 3)
    }

    @Test func anAlwaysTrueFilterStepIsReplaced() async throws {
        let state = await state([("Source", letters), ("Kept", "Table.SelectRows(Source, each true)")])
        let model = try #require(await state.columnFilter(for: "S"))
        #expect(unchecked(model).isEmpty)
        uncheck(["Zed"], in: model)
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        #expect(names(state) == ["Source", "Kept"])
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([S] <> "Zed"))"#)
    }

    // Lọc cột khác trên bước lọc theo danh sách: gộp theo nhóm từng cột (quan sát lượt 2).

    @Test func filteringAnotherColumnMergesIntoTheStepAndMovesTheEditedGroupLast() async throws {
        let state = await state([("Source", letters), ("Filtered Rows", #"Table.SelectRows(Source, each ([S] <> "Beta"))"#)])
        let first = try #require(await state.columnFilter(for: "N"))
        #expect(first.options.map(\.label) == ["1", "2", "3", "5"])   // chỉ dòng qua điều kiện của cột khác
        #expect(unchecked(first).isEmpty)
        #expect(first.buildCommand() == nil)
        uncheck(["1"], in: first)
        #expect(state.applyColumnFilter(try #require(first.buildCommand()), from: first) == .applied)
        #expect(names(state) == ["Source", "Filtered Rows"])
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([S] <> "Beta") and ([N] <> 1))"#)
        await state.refresh()

        let again = try #require(await state.columnFilter(for: "S"))
        #expect(again.options.map(\.label) == ["Alpha", "alpha", "Beta", "Zed"])   // "beta" là dòng N = 1 đã bị bỏ
        #expect(unchecked(again) == ["Beta"])
        uncheck(["Zed"], in: again)
        #expect(state.applyColumnFilter(try #require(again.buildCommand()), from: again) == .applied)
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([N] <> 1) and ([S] <> "Beta" and [S] <> "Zed"))"#)
        await state.refresh()
        #expect(state.preview?.rowCount == 2)

        let all = try #require(await state.columnFilter(for: "S"))
        selectAll(all)
        #expect(state.applyColumnFilter(try #require(all.buildCommand()), from: all) == .applied)
        #expect(expression(state, 1) == "Table.SelectRows(Source, each ([N] <> 1))")
        await state.refresh()
        let last = try #require(await state.columnFilter(for: "N"))
        selectAll(last)
        #expect(state.applyColumnFilter(try #require(last.buildCommand()), from: last) == .applied)
        #expect(expression(state, 1) == "Table.SelectRows(Source, each true)")
    }

    /// [SUY ĐOÁN] Clear Filter trên bước gộp chỉ bỏ nhóm của cột đó, để không mất bộ lọc cột khác.
    @Test func clearingOneColumnKeepsTheOtherColumnsFilter() async throws {
        let state = await state([("Source", letters),
                                 ("Filtered Rows", #"Table.SelectRows(Source, each ([N] <> 1) and ([S] <> "Zed"))"#)])
        let model = try #require(await state.columnFilter(for: "S"))
        #expect(state.clearColumnFilter(model) == nil)
        #expect(expression(state, 1) == "Table.SelectRows(Source, each ([N] <> 1))")
        await state.refresh()
        let only = try #require(await state.columnFilter(for: "N"))
        #expect(state.clearColumnFilter(only) == nil)
        #expect(names(state) == ["Source"])
    }

    /// Bước không phải danh sách giá trị (so sánh khoảng như `[ID] > 0` trên Desktop, điều kiện trộn cột) thì thêm bước mới.
    @Test(arguments: [#"Table.SelectRows(Source, each [N] > 0)"#, #"Table.SelectRows(Source, each [S] > "A")"#,
                      #"Table.SelectRows(Source, each ([S] <> "Zed" and [N] <> 1))"#, #"Table.SelectRows(Source, each [S] = "Zed" or [N] = 1)"#,
                      #"Table.SelectRows(Source, each [N] = 1 or [N] = 2 and [S] <> "Zed")"#, #"Table.ReverseRows(Source)"#])
    func otherStepsGetANewFilterStep(previous: String) async throws {
        let state = await state([("Source", letters), ("Step", previous)])
        let model = try #require(await state.columnFilter(for: "S"))
        let first = try #require(model.options.first)
        model.toggleOption(first.id)
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        #expect(names(state) == ["Source", "Step", "Filtered Rows"])
        #expect(expression(state, 1) == previous)
    }

    /// Giá trị bộ lọc nêu mà không còn trong danh sách (hết ở nguồn, hay bị điều kiện cột khác bỏ) vẫn hiện để giữ hay tích lại.
    @Test func valuesNamedByTheStepStayInTheList() async throws {
        let state = await state([("Source", letters),
                                 ("Filtered Rows", #"Table.SelectRows(Source, each ([N] <> 1) and ([S] <> "beta" and [S] <> "Gone"))"#)])
        let model = try #require(await state.columnFilter(for: "S"))
        #expect(unchecked(model) == ["beta", "Gone"])
        uncheck(["Zed"], in: model)
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        #expect(names(state) == ["Source", "Filtered Rows"])
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([N] <> 1) and ([S] <> "beta" and [S] <> "Gone" and [S] <> "Zed"))"#)
    }

    @Test(arguments: [false, true])
    func loadMoreKeepsTheValuesTheStepNames(keepList: Bool) async throws {
        // 1.000 dòng đầu chỉ có ba giá trị; sau đó hơn 1.000 giá trị khác, rồi `late` đứng cuối.
        let rows = ((0..<1000).map { "a\($0 % 3)" } + (0..<1200).map { "v\(1000 + $0)" } + ["late"]).map { "{\"\($0)\"}" }.joined(separator: ",")
        let filter = keepList ? #"([C] = "a0" or [C] = "late")"# : #"([C] <> "late")"#
        let state = await state([("Source", "#table(type table [C = text], {\(rows)})"), ("Filtered Rows", "Table.SelectRows(Source, each \(filter))")])
        let model = try #require(await state.columnFilter(for: "C"))
        await model.loadMore()
        #expect(model.options.count > 900)
        #expect(model.options.contains { $0.label == "late" })
        uncheck([keepList ? "a0" : "a1"], in: model)
        if keepList { uncheck(["a1"], in: model) }   // tích thêm a1, bỏ a0
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        let expected = keepList ? #"([C] = "a1" or [C] = "late")"# : #"([C] <> "a1" and [C] <> "late")"#
        #expect(expression(state, 1) == "Table.SelectRows(Source, each \(expected))")
    }

    @Test func okWithoutAChangeLeavesTheStepAlone() async throws {
        let before = #"Table.SelectRows(Source, each ([S] <> "Beta") and ([N] <> 1))"#
        let state = await state([("Source", letters), ("Filtered Rows", before)])
        let model = try #require(await state.columnFilter(for: "S"))
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        #expect(expression(state, 1) == before)
        #expect(!state.hasPendingChanges && !state.canUndo)
    }

    /// Bước đã lưu trong tệp: mở hộp lọc không được đọc lại nguồn, nên giữ cách cũ là thêm bước tính từ bảng đã lưu.
    @Test func aSavedFilterStepIsNotRewritten() async throws {
        let state = QueryEditorState()
        let saved = try TableData(columns: [TableColumn(name: "S", data: ColumnBuilder.strings(["a", "b", "saved"]))])
        let source = #"let Source = #table({"S"}, {{"c"}, {"fresh"}}), #"Filtered Rows" = Table.SelectRows(Source, each ([S] <> "c")) in #"Filtered Rows""#
        state.addQuery(QueryEditorState.model(name: "Q", source: source, tableName: "Q", locked: true), base: saved)
        await state.refresh()
        let model = try #require(await state.columnFilter(for: "S"))
        #expect(model.options.map(\.label) == ["a", "b", "saved"])
        uncheck(["a"], in: model)
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        #expect(names(state) == ["Source", "Filtered Rows", "Filtered Rows1"])
        #expect(state.selectedQuery?.lockedStepCount == 2)
        await state.refresh()
        #expect(state.preview?.rowCount == 2)
    }

    @Test(arguments: ["[S] = [T]", #"[S] = Text.Upper("a")"#, "[S] <> Other"])
    func comparisonsWithoutConstantsAreNotValueLists(predicate: String) {
        #expect(ValueListFilter(expression: "Table.SelectRows(Source, each \(predicate))") == nil)
    }

    @Test(arguments: ["[S] = #date(2025, 1, 1)", "[S] <> #time(1, 0, 0) and [S] <> null", "[S] = -1", "[S] = true"])
    func comparisonsWithConstantsAreValueLists(predicate: String) {
        #expect(ValueListFilter(expression: "Table.SelectRows(Source, each \(predicate))") != nil)
    }

    @Test func typedValuesAreCheckedByValueNotBySpelling() async throws {
        let state = await state([("Source", "#table(type table [T = time], {{#time(1,0,0)}, {#time(14,30,15.5)}, {#time(3,0,0)}})"),
                                 ("Filtered Rows", "Table.SelectRows(Source, each ([T]<>#time(14,30,15.50)))")])
        let model = try #require(await state.columnFilter(for: "T"))
        #expect(model.options.count == 3)
        #expect(unchecked(model) == ["14:30:15.5"])
    }

    /// Sửa bước giữ nguyên dạng của nó: đổi `<>` thành danh sách giữ sẽ đánh rơi giá trị nằm ngoài 1.000 dòng xem trước.
    @Test func anExcludeFilterStaysAnExcludeFilter() async throws {
        let rows = (0..<1005).map { "{\($0 < 1000 ? ["null", "\"x\"", "\"z\""][$0 % 3] : "\"y\"")}" }.joined(separator: ",")
        let state = await state([("Source", "#table(type table [C = nullable text], {{\"\"},\(rows)})"),
                                 ("Filtered Rows", #"Table.SelectRows(Source, each [C] <> null and [C] <> "")"#)])
        let model = try #require(await state.columnFilter(for: "C"))
        uncheck(["x"], in: model)
        let command = try #require(model.buildCommand())
        #expect(state.applyColumnFilter(command, from: model) == .applied)
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([C] <> null and [C] <> "" and [C] <> "x"))"#)
        await state.refresh()
        #expect(state.preview?.rowCount ?? 0 > 0)   // dòng `z` và các dòng `y` chưa thấy vẫn còn
        #expect(await state.distinctValues(column: "C", limit: 10)?.values.contains(.string("y")) == true)
    }

    @Test(arguments: [#"Table.SelectRows(Source, each ([S] <> "Beta"))"#, #"Table.SelectRows(Source, each ([S] = "Zed"))"#])
    func tickingEveryValueShowsAllRowsAgain(filter: String) async throws {
        let state = await state([("Source", letters), ("Filtered Rows", filter)])
        let model = try #require(await state.columnFilter(for: "S"))
        selectAll(model)
        let command = try #require(model.buildCommand(), "OK bị tắt khi tích lại hết")
        #expect(state.applyColumnFilter(command, from: model) == .applied)
        #expect(expression(state, 1) == "Table.SelectRows(Source, each true)")
        let reopened = try #require(await state.columnFilter(for: "S"))
        #expect(reopened.buildCommand() == nil)   // không đổi gì thì không có lệnh
    }

    @Test func aFilterNamingAValueBeyondThePreviewIsStillEdited() async throws {
        let rows = (0..<1005).map { "{\($0 < 1004 ? "\"a\(($0 % 3))\"" : "\"late\"")}" }.joined(separator: ",")
        let state = await state([("Source", "#table(type table [C = text], {\(rows)})"),
                                 ("Filtered Rows", #"Table.SelectRows(Source, each ([C] <> "late"))"#)])
        let model = try #require(await state.columnFilter(for: "C"))
        #expect(unchecked(model) == ["late"])
        uncheck(["a1"], in: model)
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        #expect(names(state) == ["Source", "Filtered Rows"])
        #expect(expression(state, 1) == #"Table.SelectRows(Source, each ([C] <> "a1" and [C] <> "late"))"#)
    }

    // MARK: V-3: công thức sai cú pháp được giữ trong bước

    @Test func aFormulaWithASyntaxErrorStaysInTheStep() async throws {
        let state = await state([("Source", letters), ("Kept", "Table.FirstN(Source, 2)")])
        #expect(state.setExpression(at: 1, "Table.FirstN(Source, ") == nil)
        await state.refresh()
        #expect(expression(state, 1) == "Table.FirstN(Source,")
        #expect(state.preview == nil)
        #expect(state.errorMessage?.hasPrefix("Expression.SyntaxError: ") == true, "\(state.errorMessage ?? "")")
        #expect(state.stepErrors["Kept"] != nil)
        state.selectStep(0)
        await state.refresh()
        #expect(state.preview?.rowCount == 5)
        state.selectStep(1)
        await state.refresh()
        #expect(expression(state, 1) == "Table.FirstN(Source,")
        #expect(state.setExpression(at: 1, "Table.FirstN(Source, 1)") == nil)
        await state.refresh()
        #expect(state.preview?.rowCount == 1)
        #expect(state.stepErrors["Kept"] == nil)
    }

    /// Bước từ tệp mà bộ đọc M của BI Pro không hiểu vẫn xem được bảng đã lưu và không chặn Apply.
    @Test func anUnreadableSavedStepStillShowsItsSavedTable() async throws {
        let state = QueryEditorState()
        let saved = try TableData(columns: [TableColumn(name: "N", data: ColumnBuilder.integers([1, 2]))])
        state.addQuery(QueryEditorState.model(name: "Q", source: "let Source = ??? broken", tableName: "Q", locked: true), base: saved)
        await state.refresh()
        #expect(state.errorMessage == nil, "\(state.errorMessage ?? "")")
        #expect(state.preview?.rowCount == 2)
    }

    @Test func anUnreadableSavedStepDoesNotBlockApplyingLaterSteps() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-saved-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let document = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)),
                                     fileName: untitled.lastPathComponent, fileURL: untitled)
        let state = QueryEditorState()
        let saved = try TableData(columns: [TableColumn(name: "N", data: ColumnBuilder.integers([1, 2]))])
        state.addQuery(QueryEditorState.model(name: "Q", source: "let Source = ??? broken", tableName: nil, locked: true), base: saved)
        await state.refresh()
        #expect(state.perform(.keepTopRows(1)) == .applied)
        let reason = await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames)
        #expect(reason == nil, "\(reason ?? "")")
    }

    @Test func renamingAStepAlsoUpdatesAStepWithASyntaxError() async throws {
        let state = await state([("Source", letters), ("Kept", "Table.FirstN(Source, 2)")])
        #expect(state.setExpression(at: 1, "Table.FirstN(Source,") == nil)
        #expect(state.renameStep(at: 0, to: "Data") == nil)
        #expect(expression(state, 1) == "Table.FirstN(Data,")
    }

    @Test(arguments: ["if true then Source else Source", #"Table.SelectRows(Source, each [Missing] = 1)"#])
    func aLaterSyntaxErrorDoesNotReachEarlierSteps(middle: String) async throws {
        let state = await state([("Source", letters), ("Middle", middle), ("Last", "Table.FirstN(Middle, 1)")])
        #expect(state.setExpression(at: 2, "Table.FirstN(Middle, ") == nil)
        state.selectStep(1)
        await state.refresh()
        #expect(state.errorMessage?.contains("SyntaxError") != true, "\(state.errorMessage ?? "")")
        if middle.hasPrefix("if") { #expect(state.preview?.rowCount == 5) }
    }

    @Test func anEmptyFormulaIsStillRejected() async throws {
        let state = await state([("Source", letters)])
        #expect(state.setExpression(at: 0, "   ") != nil)
        #expect(expression(state, 0) == letters)
    }

    /// M sai cú pháp không được ghi vào mô hình, kể cả truy vấn tắt Enable load: Desktop không mở được cả tệp (D-1).
    @Test(arguments: [true, false])
    func aSyntaxErrorBlocksApply(enableLoad: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-k1-syntax-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let untitled = try UntitledDocuments.create(root: root)
        let document = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)),
                                     fileName: untitled.lastPathComponent, fileURL: untitled)
        let state = await state([("Source", letters), ("Kept", "Table.FirstN(Source, 2)")])
        let id = try #require(state.selectedQueryID)
        state.setEnableLoad(id, enableLoad)
        #expect(state.setExpression(at: 1, "Table.FirstN(Source, (") == nil)
        let reason = await state.closeAndApply(to: document.modelEditor, existingTableNames: [])
        #expect(reason?.contains("Kept") == true, "\(reason ?? "áp dụng được")")
        #expect(state.hasUnappliedQueries)
        #expect(document.workspace.metadata?.expressionBodies["Q"] == nil)
        #expect(document.existingTableNames.contains("Q") == false)
    }

    // MARK: V-4: thời lượng dưới một ngày

    nonisolated static let durations: [(Double, String)] = [
        (3600, "0.01:00:00"), (0, "0.00:00:00"), (-5, "-00:00:05"), (-9000, "-02:30:00"),
        (-183845, "-2.03:04:05"), (93784, "1.02:03:04"), (0.5, "0.00:00:00.5000000"),
    ]

    @Test(arguments: durations)
    func durationsAlwaysShowTheDayPart(seconds: Double, text: String) {
        #expect(NavigatorFormat.sourceCell(.double(seconds / 86_400), .duration) == text)
    }

    // MARK: V-5: thứ tự danh sách giá trị chữ

    @Test func textValuesSortLikeDesktop() async throws {
        let rows = ["beta", "Alpha", "alpha", "", "_x", "Beta", "10", "9", "Ánh", " lead", "Zed"]
            .map { "{\(StepFactory.quote($0))}" }.joined(separator: ", ")
        let state = await state([("Source", "#table(type table [S = text], {\(rows)})")])
        let model = try #require(await state.columnFilter(for: "S"))
        #expect(model.options.map(\.label).dropFirst().map { $0 } == [" lead", "10", "9", "Alpha", "alpha", "beta", "Beta", "Zed", "_x", "Ánh"])
    }

    // MARK: V-6: menu lọc cột Time

    @Test func timeColumnsUseGreaterAndLessThan() {
        let titles = ColumnFilterModel.filterSubmenuEntries(for: .dateTime, sourceType: .time).map(\.title.en)
        #expect(titles == ["Equals…", "Does Not Equal…", "Greater Than…", "Greater Than Or Equal To…", "Less Than…",
                           "Less Than Or Equal To…", "Between…", "Is Earliest", "Is Latest", "Is Not Earliest", "Is Not Latest"])
        let model = FilterRowsDialogModel(primaryColumn: "T", columns: [FilterRowsColumnMeta(name: "T", daxType: .dateTime, sourceType: .time, suggestions: [])])
        #expect(model.operators(for: "T").map { model.operatorTitle($0, for: "T").en }
            == ["equals", "does not equal", "is greater than", "is greater than or equal to", "is less than", "is less than or equal to"])
        let cell = GridContextMenuCatalog.cellMenu(column: "T", row: 0, value: .dateTime(0.5), hasError: false, daxType: .dateTime, sourceType: .time)
        guard case .submenu(let children)? = cell.first(where: { $0.id == "filters" })?.action else {
            Issue.record("menu ô không có Filters")
            return
        }
        #expect(children.map(\.title.en)
            == ["Equals", "Does Not Equal", "Greater Than", "Greater Than Or Equal To", "Less Than", "Less Than Or Equal To"])
    }

    /// M quan sát trên Desktop: `Table.SelectRows(prev, let earliest = List.Min(prev[T]) in each [T] = earliest)`.
    nonisolated static let extremes: [(Int, String, String, String, Int)] = [
        (0, "earliest", "List.Min", "=", 1), (1, "latest", "List.Max", "=", 2),
        (2, "earliest", "List.Min", "<>", 3), (3, "latest", "List.Max", "<>", 2),
    ]

    @Test(arguments: extremes)
    func earliestAndLatestRunTheDesktopFormula(index: Int, name: String, function: String, comparison: String, rows: Int) async throws {
        let state = await state([("Source", "#table(type table [T = time], {{#time(13,0,0)}, {#time(1,0,0)}, {#time(13,0,0)}, {#time(2,0,0)}})")])
        let entries = ColumnFilterModel.filterSubmenuEntries(for: .dateTime, sourceType: .time).compactMap { $0.command(for: "T") }
        try #require(entries.count == 4)
        #expect(state.perform(entries[index]) == .applied)
        #expect(expression(state, 1) == "Table.SelectRows(Source, let \(name) = \(function)(Source[T]) in each [T] \(comparison) \(name))")
        await state.refresh()
        #expect(state.preview?.rowCount == rows, "\(state.errorMessage ?? "")")
    }

    // MARK: V-8: Replace Values trên cột khác kiểu (hộp kiểu Any)

    @Test func replaceValuesAcrossKindsWritesTextAndWholeValueReplacer() async throws {
        let state = await state([("Source", "#table(type table [T = time, S = text], {{#time(1,0,0), \"alpha\"}, {#time(2,0,0), \"alphabet\"}})")])
        var context = QueryRibbonContext(selectedColumns: ["T", "S"], columnTypes: ["T": .dateTime, "S": .string], allColumns: ["T", "S"])
        context.columnSourceTypes = ["T": .time]
        context.replaceOld = "alpha"
        context.replaceNew = "beta"
        let command = try #require(QueryRibbonCommand.replaceValue.stepCommand(context: context))
        #expect(state.perform(command) == .applied)
        #expect(expression(state, 1) == #"Table.ReplaceValue(Source,"alpha","beta",Replacer.ReplaceValue,{"T", "S"})"#)
        await state.refresh()
        #expect(state.errorMessage == nil, "\(state.errorMessage ?? "")")
        #expect(state.preview?.value(row: 0, column: 1) == .string("beta"))
        #expect(state.preview?.value(row: 1, column: 1) == .string("alphabet"))   // thay cả giá trị, không thay trong chữ
        #expect(state.preview?.columns[0].sourceType == .time)
    }

    @Test func columnMenusOfferReplaceValuesForMixedKindsAndNoReplaceErrorsForSeveralColumns() throws {
        var context = QueryRibbonContext(selectedColumns: ["T", "S"], columnTypes: ["T": .dateTime, "S": .string], allColumns: ["T", "S", "N"])
        context.columnSourceTypes = ["T": .time]
        let items = GridContextMenuCatalog.headerMenu(clickedColumn: "T", context: context)
        #expect(items.first { $0.id == "replaceValues" }?.isEnabled == true)
        #expect(!items.contains { $0.id == "replaceErrors" })   // V-14
    }

    // MARK: V-12: đang sửa công thức thì lệnh Ribbon mờ

    @Test func ribbonCommandsAreBlockedWhileTheFormulaIsBeingEdited() {
        let blocked: [PQTarget] = [.command(.removeColumns), .command(.groupByCount), .action(.refreshPreview), .action(.merge), .action(.append)]
        let allowed: [PQTarget] = [.action(.closeAndApply), .action(.apply), .action(.close), .action(.advancedEditor)]
        #expect(blocked.allSatisfy(QueryRibbonView.waitsForFormula))
        #expect(!allowed.contains(where: QueryRibbonView.waitsForFormula))
    }

    // MARK: V-13: (Chọn tất cả) ở trạng thái trung gian

    @Test func selectAllFromAPartialSelectionClearsAndOkFiltersEverythingOut() async throws {
        let state = await state([("Source", letters)])
        let model = try #require(await state.columnFilter(for: "S"))
        uncheck(["Zed"], in: model)
        model.toggleSelectAll()
        #expect(model.selectAllState == .none)
        let command = try #require(model.buildCommand(), "OK bị tắt khi không tích giá trị nào")
        #expect(state.applyColumnFilter(command, from: model) == .applied)
        await state.refresh()
        #expect(state.preview?.rowCount == 0)
        let again = try #require(await state.columnFilter(for: "S"))
        again.toggleSelectAll()
        #expect(again.selectAllState == .all)
    }

    // MARK: V-7 (phần đã quan sát) và V-6 cho cột ngày

    @Test(arguments: [MSourceType.date, .dateTime, .dateTimeZone])
    func dateColumnMenusFollowDesktop(source: MSourceType) {
        let type: DAXType = source == .dateTimeZone ? .string : .dateTime
        let titles = ColumnFilterModel.filterSubmenuEntries(for: type, sourceType: source).map(\.title.en)
        #expect(titles == ["Equals…", "Before…", "After…", "Between…", "Is Earliest", "Is Latest", "Is Not Earliest", "Is Not Latest",
                           "Custom Filter…"])
        #expect(ColumnFilterModel.filterSubmenuTitle(for: type, sourceType: source).en
            == (source == .dateTimeZone ? "Date/Time/Timezone Filters" : "Date Filters"))
    }

    nonisolated static let latestSources: [(String, String)] = [
        ("date", "{{#date(2025,1,1)}, {#date(2025,3,1)}, {null}}"),
        ("datetimezone", "{{#datetimezone(2025,1,1,0,0,0,7,0)}, {#datetimezone(2025,3,1,0,0,0,0,0)}, {null}}"),
    ]

    @Test(arguments: latestSources)
    func latestWorksOnDateColumns(type: String, rows: String) async throws {
        let state = await state([("Source", "#table(type table [D = nullable \(type)], \(rows))")])
        #expect(state.perform(.filterExtreme(column: "D", latest: true, excludes: false)) == .applied)
        await state.refresh()
        #expect(state.errorMessage == nil, "\(state.errorMessage ?? "")")
        #expect(state.preview?.rowCount == 1)
    }

    // MARK: V-1 trên bước đã lưu: hỏi trước khi đọc lại nguồn

    private func savedFilterState() async throws -> QueryEditorState {
        let state = QueryEditorState()
        let saved = try TableData(columns: [TableColumn(name: "S", data: ColumnBuilder.strings(["a", "b"]))])
        let source = #"let Source = #table({"S"}, {{"a"}, {"b"}, {"c"}}), #"Filtered Rows" = Table.SelectRows(Source, each ([S] <> "c")) in #"Filtered Rows""#
        state.addQuery(QueryEditorState.model(name: "Q", source: source, tableName: "Q", locked: true), base: saved)
        await state.refresh()
        return state
    }

    @Test func aSavedStepNeedsTheSourceOnlyForAColumnItFilters() async throws {
        let state = try await savedFilterState()
        #expect(state.savedFilterNeedsSource(for: "S"))
        state.selectStep(0)
        #expect(!state.savedFilterNeedsSource(for: "S"))
        let unsaved = await self.state([("Source", letters), ("Filtered Rows", #"Table.SelectRows(Source, each ([S] <> "Zed"))"#)])
        #expect(!unsaved.savedFilterNeedsSource(for: "S"))
    }

    @Test func readingTheSourceEditsTheSavedStep() async throws {
        let state = try await savedFilterState()
        let model = try #require(await state.columnFilter(for: "S", readingSource: true))
        #expect(model.options.map(\.label) == ["a", "b", "c"])
        #expect(unchecked(model) == ["c"])
        uncheck(["a"], in: model)
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied)
        #expect(names(state) == ["Source", "Filtered Rows"])
        #expect(state.selectedQuery?.lockedStepCount == 0)
        await state.refresh()
        #expect(state.preview?.rowCount == 1)
    }

    /// Chèn vào giữa các bước đã lưu buộc đọc lại nguồn nên bộ lọc phải hỏi như mọi lệnh khác.
    @Test func filteringBeforeASavedStepStillAsks() async throws {
        let state = try await savedFilterState()
        state.selectStep(0)
        await state.refresh()
        let model = try #require(await state.columnFilter(for: "S"))
        model.toggleOption(try #require(model.options.first).id)
        #expect(state.insertingRereadsSource)
        #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .needsInsertConfirmation)
        #expect(names(state) == ["Source", "Filtered Rows"])
        #expect(state.selectedQuery?.lockedStepCount == 2)
    }

    /// [SUY ĐOÁN] Nhiều cột số khác kiểu vẫn thay bằng số: viết thành chữ thì không dòng nào khớp.
    @Test func numberColumnsOfDifferentTypesReplaceNumbers() throws {
        var context = QueryRibbonContext(selectedColumns: ["I", "D"], columnTypes: ["I": .integer, "D": .double], allColumns: ["I", "D"])
        context.replaceOld = "1"
        context.replaceNew = "2.5"
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: context)
            == .replaceValue(old: .number(1), new: .number(2.5), columns: ["I", "D"]))
        context.replaceOld = "(null)"
        context.replaceNew = "0"
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: context)
            == .replaceValue(old: .null, new: .number(0), columns: ["I", "D"]))
        context.replaceNew = "abc"
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: context) == nil)
    }

    // MARK: lệnh bấm trước khi bản xem trước tính xong

    @Test func commandsCanWaitForThePreview() async throws {
        let state = await state([("Source", letters)])
        #expect(!state.isPreviewPending)
        #expect(state.perform(.removeColumns(["N"])) == .applied)
        #expect(state.isPreviewPending)
        await state.previewSettled()
        #expect(!state.isPreviewPending)
        #expect(state.preview?.columns.map(\.name) == ["S"])
    }

    // MARK: V-9: cột Binary

    @Test func binaryMenusDoNotOfferReplaceValuesOrFilters() async throws {
        let cell = GridContextMenuCatalog.cellMenu(column: "B", row: 0, value: .string("YWI="), hasError: false, daxType: .string, sourceType: .binary)
        #expect(cell.map(\.id) == ["copy", "drillDown", "addAsNewQuery"])
        var context = QueryRibbonContext(selectedColumns: ["B"], columnTypes: ["B": .string], allColumns: ["B", "S"])
        context.columnSourceTypes = ["B": .binary]
        let header = GridContextMenuCatalog.headerMenu(clickedColumn: "B", context: context)
        #expect(!header.contains { $0.id == "replaceValues" })
        #expect(header.contains { $0.id == "replaceErrors" })
        var two = QueryRibbonContext(selectedColumns: ["B", "C"], columnTypes: ["B": .string, "C": .string], allColumns: ["B", "C", "S"])
        two.columnSourceTypes = ["B": .binary, "C": .binary]
        #expect(!GridContextMenuCatalog.headerMenu(clickedColumn: "B", context: two).contains { $0.id == "replaceValues" })
    }

    // MARK: V-10: giờ dạng 12 giờ

    @Test(arguments: [("1:05 PM", 13, 5, 0.0), ("12:00 AM", 0, 0, 0.0), ("12:30:15.5 pm", 12, 30, 15.5), ("1:05PM", 13, 5, 0.0)])
    func twelveHourTimeIsAccepted(text: String, hour: Int, minute: Int, second: Double) {
        let expected = MLiteral(.dateTime((Double(hour * 3600 + minute * 60) + second) / 86_400), sourceType: .time)
        #expect(FilterRowsDialogModel.temporalLiteral(text, sourceType: .time) == expected)
    }

    @Test(arguments: ["13:00 PM", "0:30 AM", "1 PM", "PM", "1:05 XM"])
    func badTwelveHourTimeIsRejected(text: String) {
        #expect(FilterRowsDialogModel.temporalLiteral(text, sourceType: .time) == nil)
    }

    @Test func durationsDoNotTakeAmOrPm() {
        #expect(FilterRowsDialogModel.temporalLiteral("1:00:00 PM", sourceType: .duration) == nil)
    }

    // MARK: V-11: hỏi Insert Step trước khi mở hộp Replace Values

    @Test func replaceValuesAsksFirstOnlyOnAMiddleStep() async throws {
        let state = await state([("Source", letters), ("Reversed Rows", "Table.ReverseRows(Source)")])
        #expect(!state.isIntermediateStepSelected)
        state.selectStep(0)
        #expect(state.isIntermediateStepSelected)
    }
}
