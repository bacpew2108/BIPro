// G-2 (docs/tasks/k1-review.md): chỉ bước đi vào một phần tử (`prev{…}[…]`) hiện "Navigation"; bước khác hiện tên của nó.
import MEngine
import Testing
@testable import BIPro

@MainActor
@Suite struct AppliedStepsTitleTests {
    private func titles(_ steps: [QueryStep]) -> [String] { steps.map { AppliedStepsDisplay.stepTitle(for: $0) } }

    @Test func jsonStepsKeepTheirNames() throws {
        let root = MValue.list([.record([MField(name: "a", value: .number(1))]), .record([MField(name: "a", value: .number(2))])])
        let plan = try JsonQuery.build(root: root, sourceExpression: #"Json.Document(File.Contents("x.json"))"#)
        #expect(titles(plan.steps) == ["Source", "Converted to Table", "Expanded Column1", "Changed Type"])
    }

    @Test func sourceNavigationStepShowsNavigation() {
        let step = QueryStep(name: "Sales_Sheet", expression: #"Source{[Item="Sales",Kind="Sheet"]}[Data]"#, kind: "navigation")
        #expect(titles([step]) == ["Navigation"])
    }

    @Test func renamedCellDrillDownShowsTheNewName() async throws {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: #"#table({"Day"}, {{"Mon"}})"#)]), base: nil)
        await state.refresh()
        #expect(state.perform(.drillDown(column: "Day", row: 0)) == .applied)
        #expect(titles(state.selectedQuery?.steps ?? []) == ["Source", "Navigation"])
        #expect(state.renameStep(at: 1, to: "Ngày đầu") == nil)
        #expect(titles(state.selectedQuery?.steps ?? []) == ["Source", "Ngày đầu"])
        state.undo()
        #expect(titles(state.selectedQuery?.steps ?? []) == ["Source", "Navigation"])
    }
}
