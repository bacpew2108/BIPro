import ColumnStore
import Foundation
import Testing
@testable import BIPro

@MainActor
struct PhaseKDistinctTests {
    @Test func scansAllHundredThousandRowsAtSelectedStepAndHonoursLimit() async throws {
        let values: [Int64?] = (0..<100_000).map { row in
            if row == 99_999 { return nil }
            return row < 80_000 ? 1 : 2
        }
        let editor = QueryEditorState()
        let table = try TableData(columns: [TableColumn(name: "Qty", data: ColumnBuilder.integers(values))])
        let query = QueryModel(name: "Large", steps: [
            QueryStep(name: "Source", expression: "#table({}, {})"),
            QueryStep(name: "PreviewOnly", expression: "Table.FirstN(Source, 1000)"),
        ], lockedStepCount: 1)
        editor.addQuery(query, base: table)
        let last = await editor.distinctValues(column: "Qty", limit: 3)
        #expect(last == DistinctValues(values: [.integer(1)], isComplete: true))
        editor.selectStep(0)
        await editor.refresh()
        #expect(editor.preview?.rowCount == 1_000)

        let limited = await editor.distinctValues(column: "Qty", limit: 2)
        #expect(limited == DistinctValues(values: [.integer(1), .integer(2)], isComplete: false))
        let entire = await editor.distinctValues(column: "Qty", limit: 3)
        #expect(entire == DistinctValues(values: [.integer(1), .integer(2), .blank], isComplete: true))
        let zero = await editor.distinctValues(column: "Qty", limit: 0)
        #expect(zero == DistinctValues(values: [], isComplete: false))
        let missing = await editor.distinctValues(column: "Missing", limit: 3)
        #expect(missing == nil)
    }

    @Test func errorCellDoesNotBecomeBlankOrClaimComplete() async throws {
        let state = QueryEditorState()
        let table = try TableData(
            columns: [TableColumn(name: "Qty", data: ColumnBuilder.integers([1, nil, 2]))],
            errorMask: [0: [1: "bad value"]]
        )
        state.addQuery(QueryModel(name: "Large", steps: [QueryStep(name: "Source", expression: "#table({}, {})")],
                                  lockedStepCount: 1), base: table)
        let values = await state.distinctValues(column: "Qty", limit: 10)
        #expect(values == DistinctValues(values: [.integer(1), .integer(2)], isComplete: false))
    }

    @Test func returningToTheSameStepDiscardsOutstandingValues() async throws {
        let editor = QueryEditorState()
        let table = try TableData(columns: [TableColumn(name: "Qty", data: ColumnBuilder.integers([1, 2]))])
        let gate = DispatchSemaphore(value: 0)
        let first = QueryModel(name: "First", steps: [QueryStep(name: "Source", expression: "#table({}, {})")], lockedStepCount: 1)
        let second = QueryModel(name: "Second", steps: first.steps, lockedStepCount: 1)
        editor.addQuery(first, baseLoader: { gate.wait(); return table })
        editor.addQuery(second, base: table)
        var started = false
        let request = Task { @MainActor in
            started = true
            return await editor.distinctValues(column: "Qty", limit: 2)
        }
        while !started { await Task.yield() }
        editor.selectQuery(second.id)
        editor.selectQuery(first.id)
        gate.signal()
        #expect(await request.value == nil)
        let retry = await editor.distinctValues(column: "Qty", limit: 2)
        #expect(retry == DistinctValues(values: [.integer(1), .integer(2)], isComplete: true))

        let cancelled = Task { await editor.distinctValues(column: "Qty", limit: 2) }
        cancelled.cancel()
        #expect(await cancelled.value == nil)
    }
}
