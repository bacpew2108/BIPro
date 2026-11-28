// G-3 (docs/tasks/k1-review.md): chữ của ô Time phải đúng giờ đã lưu, và chọn lại chữ đó trong Filter Rows ra đúng giá trị.
import ColumnStore
import MEngine
import Testing
@testable import BIPro

@Suite struct TimeCellDisplayTests {
    private func text(_ serial: Double) -> String? { NavigatorFormat.sourceCell(.dateTime(serial), .time) }

    @Test func everyWholeSecondShowsItsOwnTime() {
        func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        var wrong: [String] = []
        for second in 0..<86_400 {
            let expected: String = two(second / 3600) + ":" + two(second / 60 % 60) + ":" + two(second % 60)
            let shown = text(Double(second) / 86_400) ?? "nil"
            if shown != expected { wrong.append("\(expected) hiện \(shown)") }
        }
        #expect(wrong.isEmpty, "\(wrong.count) giá trị sai, ví dụ \(wrong.prefix(3))")
    }

    @Test(arguments: [
        (46_800.125, "13:00:00.125"),
        (21_831.5, "06:03:51.5"),
        (0.0000001, "00:00:00.0000001"),
        (86_399.9999999, "23:59:59.9999999"),
    ])
    func fractionalSecondsKeepSevenDigitsAtMost(seconds: Double, expected: String) {
        #expect(text(seconds / 86_400) == expected)
    }

    @Test func filterRowsReadsTheShownTimeBackToTheStoredValue() throws {
        let model = FilterRowsDialogModel(primaryColumn: "T", columns: [FilterRowsColumnMeta(name: "T", daxType: .dateTime, sourceType: .time, suggestions: [])])
        let wrong = try (0..<86_400).filter { second in
            let stored = StoredValue.dateTime(Double(second) / 86_400)
            let shown = try #require(NavigatorFormat.sourceCell(stored, .time))
            return model.parseLiteral(shown, for: "T", op: .equals) != MLiteral(stored, sourceType: .time)
        }
        #expect(wrong.isEmpty, "\(wrong.count) giá trị lọc sai, ví dụ giây \(wrong.prefix(3))")
    }

    /// Nguồn lưu giờ và khoảng thời gian bằng phép chia khác phép tính của literal M (PostgreSQL: phần trăm giây, micro giây).
    @Test(arguments: [(MSourceType.time, 8_640_000.0), (MSourceType.duration, 8_640_000.0), (MSourceType.duration, 86_400_000_000.0)])
    func filterRowsReadsFractionsStoredByASource(sourceType: MSourceType, unitsPerDay: Double) throws {
        let daxType: DAXType = sourceType == .time ? .dateTime : .double
        let model = FilterRowsDialogModel(primaryColumn: "T", columns: [FilterRowsColumnMeta(name: "T", daxType: daxType, sourceType: sourceType, suggestions: [])])
        let wrong = try stride(from: 1, to: Int(unitsPerDay), by: Int(unitsPerDay) / 20_000 + 1).filter { units in
            let serial = Double(units) / unitsPerDay
            let stored: StoredValue = sourceType == .time ? .dateTime(serial) : .double(serial * 3)
            let shown = try #require(NavigatorFormat.sourceCell(stored, sourceType))
            return model.parseLiteral(shown, for: "T", op: .equals) != MLiteral(stored, sourceType: sourceType)
        }
        #expect(wrong.isEmpty, "\(wrong.count) giá trị lọc sai, ví dụ \(wrong.prefix(3))")
    }

    /// 08:30:15.01 lưu kiểu PostgreSQL: lọc theo chữ trên lưới giữ đúng một dòng.
    @Test @MainActor func filteringByTheShownCentisecondKeepsThatRow() async throws {
        let units = [3_061_501.0, 3_061_502, 3_061_507, 4_320_033]
        let data = try TableData(columns: [TableColumn(name: "T", data: ColumnBuilder.dateTimes(units.map { $0 / 8_640_000 }), sourceType: .time)])
        let model = FilterRowsDialogModel(primaryColumn: "T", columns: [FilterRowsColumnMeta(name: "T", daxType: .dateTime, sourceType: .time, suggestions: [])])
        for row in 0..<data.rowCount {
            let state = QueryEditorState()
            state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: "#table({}, {})")], lockedStepCount: 1), base: data)
            await state.refresh()
            let shown = try #require(NavigatorFormat.sourceCell(data.value(row: row, column: 0), .time))
            let literal = try #require(model.parseLiteral(shown, for: "T", op: .equals))
            #expect(state.perform(.filterEquals(column: "T", values: [literal])) == .applied)
            await state.refresh()
            #expect(state.preview?.rowCount == 1, "\(shown): \(state.errorMessage ?? "\(state.preview?.rowCount ?? -1) dòng")")
        }
    }
}
