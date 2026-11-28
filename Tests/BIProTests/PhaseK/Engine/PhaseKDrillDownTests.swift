import ColumnStore
import MEngine
import Testing
@testable import BIPro

@MainActor
struct PhaseKDrillDownTests {
    @Test func navigationReplacesFollowingStepsOnlyAfterConfirmationAndUndoes() async throws {
        let state = makeState()
        state.selectStep(0)
        let original = state.queries
        let command: StepCommand = .drillDown(column: "Qty", row: 1)
        #expect(state.perform(command) == .needsNavigationConfirmation)
        #expect(state.perform(command, confirmInsert: true) == .needsNavigationConfirmation)
        #expect(state.queries == original)
        #expect(!state.canUndo && !state.hasPendingChanges)
        try #require(state.perform(command, confirmNavigation: true) == .applied)
        #expect(state.selectedQuery?.steps.map(\.name) == ["Source", "Qty"])
        #expect(state.selectedQuery?.steps.last?.kind == "navigation")
        #expect(state.selectedQuery?.steps.last?.expression == "Source{1}[Qty]")
        await state.refresh()
        #expect(state.preview?.rowCount == 1)
        #expect(state.preview?.value(row: 0, column: 0) == .double(5))
        #expect(state.errorMessage == nil)
        state.undo()
        #expect(state.queries == original)
        #expect(state.selectedStepIndex == 0)
        #expect(!state.hasPendingChanges)
    }

    @Test func columnDrillDownUsesListPreviewAndPreservesNullAndError() async throws {
        let state = makeState()
        try #require(state.perform(.drillDown(column: "Label", row: nil)) == .applied)
        #expect(state.selectedQuery?.steps.last?.name == "Label")
        #expect(state.selectedQuery?.steps.last?.expression == "Staged[Label]")
        await state.refresh()
        let table = try #require(state.preview)
        #expect(table.columns.map(\.name) == ["List"])
        #expect(table.rowCount == 4)
        #expect(table.value(row: 0, column: 0) == .string("Alpha"))
        #expect(table.value(row: 1, column: 0) == .blank)
        #expect(table.error(row: 2, column: 0) == "bad label")
        #expect(table.value(row: 3, column: 0) == .string("beta"))
    }

    @Test func addAsNewCopiesOnlySelectedPrefixAndKeepsOriginal() async throws {
        let state = makeState()
        state.selectStep(0)
        let original = try #require(state.selectedQuery)
        try #require(state.addQueryFromDrillDown(column: "Qty", row: 0) == nil)
        let copy = try #require(state.selectedQuery)
        #expect(state.queries.first == original)
        #expect(copy.name == "Qty")
        #expect(copy.steps.map(\.name) == ["Source", "Qty1"])
        #expect(copy.steps.first?.expression == original.steps.first?.expression)
        #expect(copy.steps.last?.expression == "Source{0}[Qty]")
        #expect(!copy.enableLoad)
        await state.refresh()
        #expect(state.preview?.value(row: 0, column: 0) == .double(0))

        state.undo()
        #expect(state.queries == [original])
        #expect(state.selectedStepIndex == 0)
        state.redo()
        #expect(state.selectedQuery == copy)
        #expect(state.queries.first == original)
    }

    private func makeState() -> QueryEditorState {
        let source = """
        let
            Source = #table(type table [Qty = Int64.Type, Label = text],
                            {{0, "Alpha"}, {5, null}, {9, error "bad label"}, {10, "beta"}}),
            Staged = Table.ReorderColumns(Source, {"Label", "Qty"})
        in
            Staged
        """
        let state = QueryEditorState()
        state.addQuery(QueryEditorState.model(name: "Query1", source: source, tableName: nil, locked: false), base: nil)
        return state
    }
}
