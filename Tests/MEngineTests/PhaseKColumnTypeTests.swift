import ColumnStore
import Foundation
import MEngine
import Testing

struct PhaseKColumnTypeTests {
    private let evaluator = MEvaluator(environment: .init())

    @Test func allColumnTypesGenerateMAndTimeWithLocaleUsesDesktopStepName() throws {
        let pairs: [(MColumnType, String)] = [
            (.text, "type text"), (.wholeNumber, "Int64.Type"), (.decimal, "type number"),
            (.fixedDecimal, "Currency.Type"), (.percentage, "Percentage.Type"), (.date, "type date"),
            (.dateTime, "type datetime"), (.dateTimeZone, "type datetimezone"), (.time, "type time"),
            (.duration, "type duration"), (.logical, "type logical"), (.binary, "type binary"),
        ]
        for (type, spelling) in pairs {
            let command = StepCommand.changeType([.init(column: "Input", type: type)])
            let step = try #require(StepFactory.steps(for: command, after: "Staged", existingNames: []).first)
            #expect(step == MStep(name: "Changed Type", expression: "Table.TransformColumnTypes(Staged,{{\"Input\", \(spelling)}})"))
        }
        let time = StepCommand.changeType([.init(column: "Input", type: .time)], culture: "en-US")
        let localeStep = try #require(StepFactory.steps(for: time, after: "Staged", existingNames: []).first)
        #expect(localeStep == MStep(name: "Changed Type with Locale",
                                   expression: #"Table.TransformColumnTypes(Staged, {{"Input", type time}}, "en-US")"#))
    }

    @Test func convertsSixTypesAndPreservesNullAndUpstreamCellErrors() throws {
        let source = """
        let
            Source = #table({"Fixed", "Percent", "Time", "Zoned", "Duration", "Binary"},
                {{"1.23456", "12.5%", "13:04:05", "2025-01-02T13:04:05+07:00", "1.02:03:04", "QQ=="},
                 {"-1.23455", "0.125", "2:45 PM", "2025-01-02T13:04:05-05:30", "-1.02:03:04", "QUI="},
                 {"oops", "oops", "oops", "oops", "oops", "oops"},
                 {null, null, null, null, null, null},
                 {error "upstream", error "upstream", error "upstream", error "upstream", error "upstream", error "upstream"},
                 {"oops", "oops", "oops", "oops", "oops", "!"}}),
            Typed = Table.TransformColumnTypes(Source, {{"Fixed", Currency.Type}, {"Percent", Percentage.Type},
                {"Time", type time}, {"Zoned", type datetimezone}, {"Duration", type duration}, {"Binary", type binary}}, "en-US")
        in
            Typed
        """
        guard case .table(let table) = try evaluator.evaluateNow(source: source) else {
            Issue.record("Kết quả phải là bảng")
            return
        }
        #expect(table.columns.map(\.sourceType) == [nil, nil, .time, .dateTimeZone, .duration, .binary])
        let elapsed = Double(13 * 3600 + 4 * 60 + 5) / 86_400
        let afternoon = Double(14 * 3600 + 45 * 60) / 86_400
        let duration = 1 + Double(2 * 3600 + 3 * 60 + 4) / 86_400
        #expect(table.value(row: 0, column: 0) == .currency(12_346))
        #expect(table.value(row: 1, column: 0) == .currency(-12_346))
        #expect(table.value(row: 0, column: 1) == .double(0.125))
        #expect(table.value(row: 1, column: 1) == .double(0.125))
        #expect(MTables.cell(table, row: 0, column: 2) == .time(elapsed))
        #expect(MTables.cell(table, row: 1, column: 2) == .time(afternoon))
        #expect(MTables.cell(table, row: 0, column: 3).kindName == "datetimezone")
        #expect(table.value(row: 0, column: 3) == .string("2025-01-02T13:04:05+07:00"))
        #expect(table.value(row: 1, column: 3) == .string("2025-01-02T13:04:05-05:30"))
        #expect(MTables.cell(table, row: 0, column: 4) == .duration(duration))
        #expect(MTables.cell(table, row: 1, column: 4) == .duration(-duration))
        #expect(MTables.cell(table, row: 0, column: 5) == .binary(Data([0x41])))
        #expect(MTables.cell(table, row: 1, column: 5) == .binary(Data([0x41, 0x42])))
        #expect(MTables.cell(table, row: 2, column: 5) == .binary(Data([0xa2, 0x8a, 0x6c])))
        let reasons = ["DataFormat.Error", "DataFormat.Error", "Expression.Error",
                       "DataFormat.Error", "Expression.Error", "DataFormat.Error"]
        for (column, reason) in reasons.enumerated() {
            #expect(table.error(row: 5, column: column)?.hasPrefix(reason) == true)
            if case .error(let error) = MTables.cell(table, row: 5, column: column) {
                #expect(error.reason == reason)
            } else {
                Issue.record("Cột \(column) cần giữ lỗi chuyển kiểu")
            }
            #expect(MTables.cell(table, row: 3, column: column) == .null)
            #expect(table.error(row: 4, column: column) == "upstream")
        }
    }

    @Test func convertsMixedTextAndTypedLiteralsFromW0() throws {
        let source = """
        let
            Input = #table({"Zoned", "Binary"},
                {{"2025-01-02T13:04:05+07:00", "QQ=="},
                 {#datetimezone(2025, 1, 2, 13, 4, 5, -5, -30), #binary({65, 66})},
                 {error "upstream", error "upstream"}}),
            Output = Table.TransformColumnTypes(Input, {{"Zoned", type datetimezone}, {"Binary", type binary}}, "en-US")
        in
            Output
        """
        guard case .table(let table) = try evaluator.evaluateNow(source: source) else {
            Issue.record("Kết quả phải là bảng")
            return
        }
        #expect(table.value(row: 1, column: 0) == .string("2025-01-02T13:04:05-05:30"))
        #expect(MTables.cell(table, row: 1, column: 1) == .binary(Data([0x41, 0x42])))
        #expect(table.error(row: 2, column: 0) == "upstream")
        #expect(table.error(row: 2, column: 1) == "upstream")
        #expect(throws: MError.self) { try evaluator.evaluateNow(source: "#binary({256})") }
        #expect(throws: MError.self) { try evaluator.evaluateNow(source: "#datetimezone(2025, 1, 2, 13, 4, 5, 15, 0)") }
    }
}
