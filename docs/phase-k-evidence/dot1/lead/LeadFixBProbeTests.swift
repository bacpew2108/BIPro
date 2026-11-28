// Probe tạm của lead khi kiểm lượt sửa B. Mỗi ca khẳng định hành vi ĐÚNG.
import ColumnStore
import Foundation
@testable import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
@Suite struct LeadFixBProbeTests {
    private func state(_ source: String) async -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: source)]), base: nil)
        await state.refresh()
        return state
    }

    private func context(_ table: TableData, column: String) -> QueryRibbonContext {
        var types: [String: DAXType] = [:]
        var sources: [String: MSourceType] = [:]
        for c in table.columns {
            types[c.name] = c.data.type
            if let s = c.sourceType { sources[c.name] = s }
        }
        var ctx = QueryRibbonContext(selectedColumns: [column], columnTypes: types, allColumns: table.columns.map(\.name))
        ctx.dateColumns = Set(table.columns.filter { $0.sourceType == .date }.map(\.name))
        ctx.columnSourceTypes = sources
        return ctx
    }

    @Test func jsonStepsKeepTheirNames() throws {
        let root = MValue.list([.record([MField(name: "a", value: .number(1))]), .record([MField(name: "a", value: .number(2))])])
        let plan = try JsonQuery.build(root: root, sourceExpression: "Json.Document(File.Contents(\"x.json\"))")
        let titles = plan.steps.map { AppliedStepsDisplay.stepTitle(for: $0) }
        #expect(titles == plan.steps.map(\.name), "hiện \(titles), tên bước \(plan.steps.map(\.name))")
    }

    @Test func renamedNavigationStepShowsTheNewName() {
        let step = QueryStep(name: "Chọn bảng bán hàng", expression: "Source{[Item=\"S\",Kind=\"Sheet\"]}[Data]", kind: "navigation")
        #expect(AppliedStepsDisplay.stepTitle(for: step) == step.name)
    }

    @Test(arguments: [
        ("time", "#time(13,0,0)", "#time(14,0,0)"),
        ("duration", "#duration(1,2,3,4)", "#duration(0,1,0,0)"),
        ("datetimezone", "#datetimezone(2025,1,2,3,4,5,7,0)", "#datetimezone(2025,2,2,3,4,5,7,0)"),
    ])
    func replaceValuesFromCellWorksOnTypedColumns(type: String, old: String, new: String) async throws {
        let state = await state("#table(type table [V = nullable \(type)], {{\(old)}, {\(new)}})")
        let table = try #require(state.preview)
        let column = table.columns[0]
        // Đúng cách menu ô điền sẵn "Giá trị cần tìm".
        func text(_ row: Int) -> String {
            let value = table.value(row: row, column: 0)
            if let special = NavigatorFormat.sourceCell(value, column.sourceType) { return special }
            if case .string(let s) = value { return s }
            return "\(value)"
        }
        var ctx = context(table, column: "V")
        ctx.replaceOld = text(0)
        ctx.replaceNew = text(1)
        let command = QueryRibbonCommand.replaceValue.stepCommand(context: ctx)
        #expect(command != nil, "\(type): hộp Replace Values không tạo được lệnh với \(text(0)) → \(text(1))")
        guard let command else { return }
        #expect(state.perform(command) == .applied)
        await state.refresh()
        let result = try #require(state.preview, "\(state.errorMessage ?? "")")
        #expect(result.value(row: 0, column: 0) == result.value(row: 1, column: 0),
                "\(type): không thay dòng nào, M: \(state.selectedQuery?.steps.last?.expression ?? "")")
    }

    /// Chọn một gợi ý trong Filter Rows (chữ như lưới) phải lọc đúng dòng đó.
    @Test func filterRowsAcceptsEveryGridSuggestion() async throws {
        let evaluator = MEvaluator(environment: MEnvironment())
        var generator = SystemRandomNumberGenerator()
        var failures: [String] = []
        for kind in ["time", "duration", "datetimezone"] {
            var literals: [String] = []
            for i in 0..<400 {
                let fraction = i % 2 == 0 ? 0 : Int.random(in: 0..<10_000_000, using: &generator)
                let second = "\(Int.random(in: 0..<60, using: &generator)).\(String(format: "%07d", fraction))"
                let h = Int.random(in: 0..<24, using: &generator), m = Int.random(in: 0..<60, using: &generator)
                switch kind {
                case "time": literals.append("#time(\(h),\(m),\(second))")
                case "duration":
                    let sign = i % 4 < 2 ? 1 : -1
                    let days = i % 5 == 0 ? 0 : Int.random(in: 0..<40, using: &generator)
                    literals.append("#duration(\(sign * days),\(sign * h),\(sign * m),\(sign < 0 ? "-" : "")\(second))")
                default:
                    let off = Int.random(in: -13...13, using: &generator)
                    let offMinutes = [0, 30, 45].randomElement(using: &generator)! * (off < 0 ? -1 : 1)
                    literals.append("#datetimezone(\(Int.random(in: 1901...2090, using: &generator)),\(Int.random(in: 1...12, using: &generator)),\(Int.random(in: 1...28, using: &generator)),\(h),\(m),\(second),\(off),\(offMinutes))")
                }
            }
            let rows = literals.enumerated().map { "{\($0.offset), \($0.element)}" }.joined(separator: ",")
            let source = "#table(type table [ID = Int64.Type, V = nullable \(kind)], {\(rows)})"
            guard case .table(let data) = try await evaluator.evaluate(source: source) else { Issue.record("không phải bảng"); return }
            let column = data.columns[1]
            let model = FilterRowsDialogModel(primaryColumn: "V", columns: [FilterRowsColumnMeta(name: "V", daxType: column.data.type, sourceType: column.sourceType, suggestions: [])])
            var conditions: [String] = []
            var unparsed: [String] = []
            for row in 0..<data.rowCount {
                let value = data.value(row: row, column: 1)
                let text: String
                if let special = NavigatorFormat.sourceCell(value, column.sourceType) { text = special }
                else if case .string(let s) = value { text = s }
                else { text = "\(value)" }
                guard let literal = model.parseLiteral(text, for: "V", op: .equals) else { unparsed.append(text); conditions.append("null"); continue }
                conditions.append(literal.m)
            }
            if !unparsed.isEmpty { failures.append("\(kind): \(unparsed.count) gợi ý không đọc được, ví dụ \(unparsed.prefix(3))") }
            guard !conditions.isEmpty else { continue }
            let check = """
            let T = \(source),
                L = {\(conditions.joined(separator: ","))},
                R = Table.SelectRows(T, each [V] = L{[ID]})
            in R
            """
            guard case .table(let matched) = try await evaluator.evaluate(source: check) else { Issue.record("không phải bảng"); return }
            if matched.rowCount != conditions.count - unparsed.count {
                failures.append("\(kind): \(conditions.count - unparsed.count - matched.rowCount)/\(conditions.count) gợi ý lọc sai dòng")
            }
        }
        #expect(failures.isEmpty, "\(failures.joined(separator: "\n"))")
    }
}
