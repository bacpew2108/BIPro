import MEngine
import Testing
@testable import BIPro

@MainActor
@Suite struct BareFieldProbeTests {
    @Test func commandsThatWriteBareFieldNames() async {
        for column in ["Amount (USD)", "Order-Id", "a.", ".a", "a..b", "Plain Name"] {
            let source = "#table({\(StepFactory.quote(column)), \"K\"}, {{\"abc\", 1}})"
            let commands: [(String, StepCommand)] = [
                ("Group By Min", .groupBy(keys: ["K"], aggregates: [GroupAggregate(name: "M", operation: .min, column: column)])),
                ("Add Column ▸ Extract", .extractText(column: column, kind: .length, newColumnName: "L")),
                ("Lọc (fieldSelector)", .excludeValues(column: column, values: [.text("x")])),
            ]
            for (label, command) in commands {
                let state = QueryEditorState()
                state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: source)]), base: nil)
                await state.refresh()
                _ = state.perform(command)
                await state.refresh()
                print("PROBE [\(column)] \(label): \(state.errorMessage == nil ? "BI Pro chạy" : "BI Pro LỖI") · \(state.selectedQuery!.steps.last!.expression.suffix(60))")
            }
        }
    }
}
