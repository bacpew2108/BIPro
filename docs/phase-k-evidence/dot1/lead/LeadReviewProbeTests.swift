// Probe tạm của lead cho các mục của /code-review. Mỗi ca khẳng định hành vi ĐÚNG.
import ColumnStore
import Foundation
@testable import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
@Suite struct LeadReviewProbeTests {
    private func state(_ source: String, name: String = "Q") async -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: name, steps: [QueryStep(name: "Source", expression: source)]), base: nil)
        await state.refresh()
        return state
    }

    private let table = #"#table({"Lead Source", "N"}, {{"Web", 1}, {"Shop", 2}})"#

    @Test(arguments: ["filterEquals", "excludeValues", "filterRows", "removeEmpty", "drillDown"])
    func insertingAStepKeepsMultiWordFieldNames(kind: String) async throws {
        let command: StepCommand = switch kind {
        case "filterEquals": .filterEquals(column: "Lead Source", values: [.text("Web")])
        case "excludeValues": .excludeValues(column: "Lead Source", values: [.text("Web")])
        case "filterRows": .filterRows(column: "Lead Source", clauses: [FilterClause(op: .equals, value: .text("Web"))], join: .and)
        case "removeEmpty": .removeEmpty(column: "Lead Source")
        default: .drillDown(column: "Lead Source", row: nil)
        }
        let state = await state(table)
        #expect(state.perform(command) == .applied)
        await state.refresh()
        #expect(state.errorMessage == nil)
        state.selectStep(0)
        await state.refresh()
        #expect(state.perform(.reverseRows, confirmInsert: true) == .applied)
        let last = try #require(state.selectedQuery?.steps.count) - 1
        state.selectStep(last)
        await state.refresh()
        #expect(state.errorMessage == nil, "\(state.selectedQuery?.steps.last?.expression ?? "") → \(state.errorMessage ?? "")")
    }

    @Test func renamingAQueryKeepsMultiWordFieldNames() async throws {
        let state = await state(#"#table({"N"}, {{1}})"#, name: "Sales")
        state.addQuery(QueryModel(name: "Other", steps: [
            QueryStep(name: "Source", expression: #"#table({"Total Sales"}, {{1}, {2}})"#),
            QueryStep(name: "Kept", expression: "Table.SelectRows(Source, each [Total Sales] = 1)"),
            QueryStep(name: "Joined", expression: "Table.Combine({Kept, Sales})"),
        ]), base: nil)
        let id = try #require(state.queries.first { $0.name == "Sales" }?.id)
        #expect(state.renameQuery(id, to: "Revenue") == nil)
        let kept = state.queries.first { $0.name == "Other" }?.steps[1].expression ?? ""
        #expect(kept.contains("[Total Sales]"), "M: \(kept)")
    }

    @Test func fillDownKeepsUndecodableBinaryText() async throws {
        let data = try TableData(columns: [TableColumn(name: "B", data: ColumnBuilder.strings(["abc\\001", nil]), sourceType: .binary)])
        let state = QueryEditorState()
        state.addQuery(from: LoadedTable(name: "Q", data: data, origin: LoadedOrigin(kind: .csv, location: "/khong/co/q.csv", itemName: "Q", itemKind: .file)))
        await state.refresh()
        #expect(state.perform(.fillDown(["B"])) == .applied)
        await state.refresh()
        #expect(state.errorMessage == nil, "\(state.errorMessage ?? "")")
    }

    @Test func openRecordMarkerIsNotAFieldName() async throws {
        var parsed = "lỗi cú pháp"
        if let expression = try? MParser.parse("type [A = text, ...]") { parsed = "\(expression)" }
        #expect(!parsed.contains("name: \"...\""), "\(parsed)")
    }

    @Test func replaceErrorsWorksOnTimeColumn() async throws {
        let state = await state(#"#table(type table [T = time], {{#time(1,0,0)}, {error "bad"}})"#)
        let table = try #require(state.preview)
        var context = QueryRibbonContext(selectedColumns: ["T"], columnTypes: ["T": table.columns[0].data.type], allColumns: ["T"])
        context.columnSourceTypes = ["T": .time]
        context.replaceErrorText = "00:00:00"
        #expect(QueryRibbonCommand.replaceErrors.stepCommand(context: context) != nil)
    }
}
