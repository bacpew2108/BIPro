import MEngine
import Testing
@testable import BIPro

@MainActor
@Suite struct PhaseKRoundOneContractTests {
    private func makeState() -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Sample", steps: [
            QueryStep(name: "Source", expression: #"#table({"Qty"}, {{1}, {2}})"#),
            QueryStep(name: "Staged", expression: "Source"),
            QueryStep(name: "Output", expression: "Staged"),
        ], lockedStepCount: 1), base: nil)
        return state
    }

    @Test func editabilityUsesExistingLockReason() throws {
        let state = makeState()
        let reason = try #require(state.renameStep(at: 0, to: "Raw"))
        #expect(state.stepEditability(at: 0) == .locked(reason: reason))
        #expect(state.stepEditability(at: 1) == .editable)
        for index in [-1, 3] {
            let missing = try #require(state.renameStep(at: index, to: "Raw"))
            #expect(state.stepEditability(at: index) == .locked(reason: missing))
        }
        let emptyState = QueryEditorState()
        let missing = try #require(emptyState.renameStep(at: 0, to: "Raw"))
        #expect(emptyState.stepEditability(at: 0) == .locked(reason: missing))
        #expect(!state.hasPendingChanges)
        #expect(!state.canUndo)
    }

    @Test func newCommandsProduceNoStepsAndLeaveTheQueryUntouched() {
        let state = makeState()
        state.selectStep(1)
        let original = state.queries
        let commands: [StepCommand] = [
            .filterRows(column: "Qty", clauses: [
                FilterClause(op: .greaterThanOrEqual, value: .number(0)),
                FilterClause(op: .equals, value: .text("beta"), column: "Label", join: .or),
            ], join: .and),
            .excludeValues(column: "Qty", values: [.number(1)]),
            .removeEmpty(column: "Qty"),
            .drillDown(column: "Qty", row: nil),
            .drillDown(column: "Qty", row: 0),
        ]
        for command in commands {
            #expect(StepFactory.steps(for: command, after: "Staged", existingNames: []).isEmpty)
            if case .rejected(let reason) = state.perform(command) {
                #expect(!reason.isEmpty)
            } else {
                Issue.record("Lệnh stub phải từ chối khi chưa sinh được bước.")
            }
        }
        #expect(state.queries == original)
        #expect(state.selectedStepIndex == 1)
        #expect(!state.hasPendingChanges)
        #expect(!state.canUndo)

        #expect(state.perform(.keepTopRows(1)) == .needsInsertConfirmation)
        #expect(state.perform(.keepTopRows(1), confirmInsert: true) == .applied)
        #expect(state.selectedQuery?.steps[2].expression == "Table.FirstN(Staged,1)")
        #expect(state.canUndo)
        state.undo()
        #expect(state.queries == original)
        #expect(state.selectedStepIndex == 1)
        #expect(!state.hasPendingChanges)
    }

    @Test func newStateStubsDoNotModifyTheQuery() async throws {
        let state = makeState()
        let original = state.queries
        let reason = try #require(state.addQueryFromDrillDown(column: "Qty", row: nil))
        #expect(!reason.isEmpty)
        let values = await state.distinctValues(column: "Qty", limit: 10)
        #expect(values == nil)
        #expect(state.queries == original)
        #expect(state.selectedStepIndex == 2)
        #expect(!state.hasPendingChanges)
        #expect(!state.canUndo)
    }
}
