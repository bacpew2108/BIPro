// Sinh PBIX thử cho các dạng M thêm ở V-1…V-15 (lọc gộp, `each true`, sớm nhất/muộn nhất, lọc ngày tương đối, Replace Values khác
// kiểu, Sum, Product): dựng bằng đúng lệnh của Query Editor, Close & Apply rồi lưu. Chạy khi chép vào Tests/BIProTests/ và đặt
// BIPRO_DESKTOP_OUT=<thư mục>. Bộ lọc tương đối tính theo ngày chạy: so với Desktop trong cùng ngày.
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
@Suite struct DesktopCasesVTests {
    private static let letters = #"#table(type table [N = Int64.Type, S = text], {{1, "a"}, {2, "b"}, {3, "c"}, {4, "a"}, {null, null}})"#
    private static let numbers = "#table(type table [I = Int64.Type, N = nullable number, T = nullable time, S = text], "
        + #"{{1, 1, #time(1, 0, 0), "alpha"}, {2, 2.5, #time(2, 0, 0), "beta"}, {null, null, null, "c"}})"#
    private static let dates: String = {
        let days = ["2024, 9, 20", "2025, 11, 29", "2026, 3, 9", "2026, 10, 15", "2026, 11, 28", "2026, 11, 29", "2026, 11, 30",
                    "2026, 12, 30", "2027, 1, 13"]
        let rows = days.map { "{#date(\($0)), #datetime(\($0), 10, 30, 0), #datetimezone(\($0), 10, 30, 0, 7, 0)}" }
        return "#table(type table [D = nullable date, W = nullable datetime, Z = nullable datetimezone], {"
            + rows.joined(separator: ", ") + ", {null, null, null}})"
    }()

    private struct Case {
        let name: String
        let source: String
        var commands: [StepCommand] = []
        /// Bỏ tích lần lượt ở danh sách giá trị của cột; nhãn rỗng thì tích lại hết.
        var filters: [(column: String, unchecked: [String])] = []
    }

    private static func filter(_ column: String, _ op: FilterOperator, count: Int? = nil, unit: DateUnit = .day,
                               period: DatePeriod = .previous) -> StepCommand {
        .filterRows(column: column, clauses: [FilterClause(op: op, value: count.map { .number(Double($0)) } ?? .null, unit: unit,
                                                           period: period)], join: .and)
    }

    private static var cases: [Case] {
        [
            Case(name: "V_LocGop", source: letters, filters: [("S", ["a"]), ("N", ["3"])]),
            Case(name: "V_EachTrue", source: letters, filters: [("S", ["a"]), ("S", [])]),
            Case(name: "V_SomNhat", source: dates, commands: [.filterExtreme(column: "D", latest: false, excludes: false)]),
            Case(name: "V_HaiDau", source: dates, commands: [
                .filterRows(column: "D", clauses: [FilterClause(op: .isEarliest), FilterClause(op: .isLatest)], join: .or)]),
            Case(name: "V_NgayToi", source: dates, commands: [filter("D", .isInNext, count: 45)]),
            Case(name: "V_ThangTruoc", source: dates, commands: [filter("W", .isInPrevious, count: 2, unit: .month)]),
            Case(name: "V_NamNay", source: dates, commands: [filter("Z", .isInYear, period: .current)]),
            Case(name: "V_TuDauNam", source: dates, commands: [filter("D", .isInYear, period: .yearToDate)]),
            Case(name: "V_TuanNay", source: dates, commands: [filter("D", .isInWeek, period: .current)]),
            Case(name: "V_Quy4", source: dates, commands: [filter("D", .isInQuarter, period: .number(4))]),
            Case(name: "V_Thang3", source: dates, commands: [filter("Z", .isInMonth, period: .number(3))]),
            Case(name: "V_GioTruoc", source: dates, commands: [filter("W", .isInPrevious, count: 100_000, unit: .hour)]),
            Case(name: "V_ThayKhacKieu", source: numbers, commands: [
                .replaceValue(old: .text("alpha"), new: .text("x"), columns: ["T", "S"], wholeValue: true)]),
            Case(name: "V_ThaySo", source: numbers, commands: [.replaceValue(old: .number(1), new: .number(5), columns: ["I", "N"])]),
            Case(name: "V_Tong", source: numbers, commands: [.combineNumbers(columns: ["I", "N"], product: false, name: "Addition")]),
            Case(name: "V_Tich", source: numbers, commands: [.combineNumbers(columns: ["I", "N"], product: true, name: "Multiplication")]),
        ]
    }

    private func canonical(_ value: StoredValue) -> String {
        switch value {
        case .blank: "∅"
        case .integer(let v): "n:\(v)"
        case .double(let v): "n:\(v)"
        case .currency(let v): "n:\(Double(v) / 10_000)"
        case .string(let v): "s:\(v)"
        case .boolean(let v): "b:\(v)"
        case .dateTime(let v): "d:\(v)"
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["BIPRO_DESKTOP_OUT"] != nil))
    func writeCases() async throws {
        let out = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["BIPRO_DESKTOP_OUT"]))
        let expected = out.appendingPathComponent("expected")
        try FileManager.default.createDirectory(at: expected, withIntermediateDirectories: true)
        let untitled = try UntitledDocuments.create(root: out.appendingPathComponent("tmp"))
        let document = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)), fileName: untitled.lastPathComponent, fileURL: untitled)
        let state = QueryEditorState()
        for item in Self.cases {
            state.addQuery(QueryModel(name: item.name, steps: [QueryStep(name: "Source", expression: item.source)]), base: nil)
            state.selectQuery(try #require(state.queries.last).id)
            state.selectStep(0)
            await state.refresh()
            for command in item.commands {
                #expect(state.perform(command) == .applied, "\(item.name)")
                await state.refresh()
                #expect(state.errorMessage == nil, "\(item.name): \(state.errorMessage ?? "")")
            }
            for filter in item.filters {
                let model = try #require(await state.columnFilter(for: filter.column))
                if filter.unchecked.isEmpty {
                    while model.selectAllState != .all { model.toggleSelectAll() }
                } else {
                    for option in model.options where filter.unchecked.contains(option.label) { model.toggleOption(option.id) }
                }
                #expect(state.applyColumnFilter(try #require(model.buildCommand()), from: model) == .applied, "\(item.name)")
                await state.refresh()
                #expect(state.errorMessage == nil, "\(item.name): \(state.errorMessage ?? "")")
            }
        }
        let reason = await state.closeAndApply(to: document.modelEditor, existingTableNames: document.existingTableNames)
        #expect(reason == nil, "Apply: \(reason ?? "")")
        let pbix = out.appendingPathComponent("bipro-v.pbix")
        try? FileManager.default.removeItem(at: pbix)
        #expect(try DocumentSaver.saveUntitled(editor: document.layout, source: untitled, to: pbix, readOnlyRoots: [],
                                               backupDirectory: out.appendingPathComponent("Backups")).didWrite)
        let saved = try Workspace(data: Data(contentsOf: pbix))
        var report = ""
        for query in state.queries {
            report += "## \(query.name)\n\(query.source)\n\n"
            let table = try #require(TableDataEncoding.tableData(from: saved.table(query.name)), "thiếu bảng \(query.name)")
            var lines = [table.columns.map(\.name).joined(separator: "\t")]
            for row in 0..<table.rowCount {
                lines.append(table.columns.indices.map { canonical(table.value(row: row, column: $0)) }.joined(separator: "\t"))
            }
            try (lines.joined(separator: "\n") + "\n").write(to: expected.appendingPathComponent("\(query.name).tsv"), atomically: true, encoding: .utf8)
            report += "dòng: \(table.rowCount) · kiểu: \(table.columns.map { "\($0.name)=\($0.data.type)\($0.sourceType.map { "/\($0)" } ?? "")" }.joined(separator: ", "))\n\n"
        }
        try report.write(to: out.appendingPathComponent("queries.md"), atomically: true, encoding: .utf8)
    }
}
