// Hàm M lọc ngày tương đối. Kết quả chờ đợi chép từ Power BI Desktop 2.160 đo lúc Chủ nhật 2026-11-29 16:49:46 (+07:00):
// docs/phase-k-evidence/dot1/lead/desktop/probe-ngay-tuong-doi.tsv và probe-ngay-tuong-doi-2.tsv.

import Foundation
@testable import MEngine
import Testing

@Suite struct RelativeDateTests {
    /// 2026-11-29 16:49:46, giờ máy +07:00.
    private static let instant = MClock.Instant(serial: 46_355 + (16.0 * 3600 + 49 * 60 + 46) / 86_400, offsetMinutes: 420)

    private func value(_ source: String) async throws -> MValue {
        try await MClock.$fixed.withValue(Self.instant) {
            try await MEvaluator(environment: MEnvironment()).evaluate(source: source)
        }
    }

    @Test func theFixedInstantIsTheSundayDesktopMeasuredOn() async throws {
        #expect(try await value("Date.DayOfWeek(#date(2026, 11, 29))") == .number(0))
        #expect(try await value("#date(2026, 11, 29)") == .date(46_355))
    }

    nonisolated static let dayCases: [(String, String)] = [
        ("Date.IsInCurrentYear", "2026-01-01 .. 2026-12-31 (365)"),
        ("Date.IsInNextYear", "2027-01-01 .. 2027-12-31 (365)"),
        ("Date.IsInPreviousYear", "2025-01-01 .. 2025-12-31 (365)"),
        ("Date.IsInYearToDate", "2026-01-01 .. 2026-11-29 (333)"),
        ("each Date.IsInNextNYears(_, 2)", "2027-01-01 .. 2028-12-31 (731)"),
        ("each Date.IsInPreviousNYears(_, 2)", "2024-01-01 .. 2025-12-31 (731)"),
        ("Date.IsInCurrentQuarter", "2026-10-01 .. 2026-12-31 (92)"),
        ("Date.IsInNextQuarter", "2027-01-01 .. 2027-03-31 (90)"),
        ("Date.IsInPreviousQuarter", "2026-07-01 .. 2026-09-30 (92)"),
        ("each Date.IsInNextNQuarters(_, 2)", "2027-01-01 .. 2027-06-30 (181)"),
        ("each Date.IsInPreviousNQuarters(_, 2)", "2026-04-01 .. 2026-09-30 (183)"),
        ("Date.IsInCurrentMonth", "2026-11-01 .. 2026-11-30 (30)"),
        ("Date.IsInNextMonth", "2026-12-01 .. 2026-12-31 (31)"),
        ("Date.IsInPreviousMonth", "2026-10-01 .. 2026-10-31 (31)"),
        ("each Date.IsInNextNMonths(_, 2)", "2026-12-01 .. 2027-01-31 (62)"),
        ("each Date.IsInPreviousNMonths(_, 2)", "2026-09-01 .. 2026-10-31 (61)"),
        ("Date.IsInCurrentWeek", "2026-11-29 .. 2026-12-05 (7)"),
        ("Date.IsInNextWeek", "2026-12-06 .. 2026-12-12 (7)"),
        ("Date.IsInPreviousWeek", "2026-11-22 .. 2026-11-28 (7)"),
        ("each Date.IsInNextNWeeks(_, 2)", "2026-12-06 .. 2026-12-19 (14)"),
        ("each Date.IsInPreviousNWeeks(_, 2)", "2026-11-15 .. 2026-11-28 (14)"),
        ("Date.IsInCurrentDay", "2026-11-29 .. 2026-11-29 (1)"),
        ("Date.IsInNextDay", "2026-11-30 .. 2026-11-30 (1)"),
        ("Date.IsInPreviousDay", "2026-11-28 .. 2026-11-28 (1)"),
        ("each Date.IsInNextNDays(_, 3)", "2026-11-30 .. 2026-12-02 (3)"),
        ("each Date.IsInPreviousNDays(_, 3)", "2026-11-26 .. 2026-11-28 (3)"),
    ]

    @Test(arguments: dayCases)
    func dayRangesMatchDesktop(function: String, expected: String) async throws {
        let result = try await value("""
        let Days = List.Transform({-1100..1100}, each Date.AddDays(#date(2026, 11, 29), _)),
            Matches = List.Select(Days, \(function))
        in {List.Min(Matches), List.Max(Matches), List.Count(Matches)}
        """)
        guard case .list(let items) = result, items.count == 3, case .date(let low) = items[0], case .date(let high) = items[1],
              case .number(let count) = items[2] else { Issue.record("\(result)"); return }
        func day(_ serial: Double) -> String {
            let civil = ValueDateHelper.civilFromSerial(serial)
            return String(format: "%04d-%02d-%02d", civil.year, civil.month, civil.day)
        }
        #expect("\(day(low)) .. \(day(high)) (\(Int(count)))" == expected)
    }

    /// Giá trị cách thời điểm đo từ -300 tới 300 đơn vị (`step` giây).
    nonisolated static let timeCases: [(String, Int, String)] = [
        ("DateTime.IsInCurrentHour", 60, "29 16:00:46 .. 29 16:59:46 (60)"),
        ("DateTime.IsInNextHour", 60, "29 17:00:46 .. 29 17:59:46 (60)"),
        ("DateTime.IsInPreviousHour", 60, "29 15:00:46 .. 29 15:59:46 (60)"),
        ("each DateTime.IsInNextNHours(_, 2)", 60, "29 17:00:46 .. 29 18:59:46 (120)"),
        ("each DateTime.IsInPreviousNHours(_, 2)", 60, "29 14:00:46 .. 29 15:59:46 (120)"),
        ("DateTime.IsInCurrentMinute", 1, "29 16:49:00 .. 29 16:49:59 (60)"),
        ("DateTime.IsInNextMinute", 1, "29 16:50:00 .. 29 16:50:59 (60)"),
        ("DateTime.IsInPreviousMinute", 1, "29 16:48:00 .. 29 16:48:59 (60)"),
        ("each DateTime.IsInNextNMinutes(_, 2)", 1, "29 16:50:00 .. 29 16:51:59 (120)"),
        ("each DateTime.IsInPreviousNMinutes(_, 2)", 1, "29 16:47:00 .. 29 16:48:59 (120)"),
        ("DateTime.IsInCurrentSecond", 1, "29 16:49:46 .. 29 16:49:46 (1)"),
        ("DateTime.IsInNextSecond", 1, "29 16:49:47 .. 29 16:49:47 (1)"),
        ("DateTime.IsInPreviousSecond", 1, "29 16:49:45 .. 29 16:49:45 (1)"),
        ("each DateTime.IsInNextNSeconds(_, 5)", 1, "29 16:49:47 .. 29 16:49:51 (5)"),
        ("each DateTime.IsInPreviousNSeconds(_, 5)", 1, "29 16:49:41 .. 29 16:49:45 (5)"),
    ]

    @Test(arguments: timeCases)
    func timeRangesMatchDesktop(function: String, step: Int, expected: String) async throws {
        let result = try await value("""
        let Values = List.Transform({-300..300}, each #datetime(2026, 11, 29, 16, 49, 46) + #duration(0, 0, 0, _ * \(step))),
            Matches = List.Select(Values, \(function))
        in {List.Min(Matches), List.Max(Matches), List.Count(Matches)}
        """)
        guard case .list(let items) = result, items.count == 3, case .dateTime(let low) = items[0], case .dateTime(let high) = items[1],
              case .number(let count) = items[2] else { Issue.record("\(result)"); return }
        func stamp(_ serial: Double) -> String {
            let seconds = Int((serial * 86_400).rounded()), ofDay = ((seconds % 86_400) + 86_400) % 86_400
            let day = ValueDateHelper.civilFromSerial(Double((seconds - ofDay) / 86_400)).day
            return String(format: "%02d %02d:%02d:%02d", day, ofDay / 3600, ofDay / 60 % 60, ofDay % 60)
        }
        #expect("\(stamp(low)) .. \(stamp(high)) (\(Int(count)))" == expected)
    }

    nonisolated static let edgeCases: [(String, MValue)] = [
        ("Date.IsInCurrentDay(null)", .null),
        ("DateTime.IsInCurrentHour(null)", .null),
        ("Date.IsInNextNDays(null, 1)", .null),
        ("Date.QuarterOfYear(null)", .null),
        ("Date.IsInNextNDays(#date(2026, 11, 30), 0)", .logical(false)),
        ("Date.IsInNextNDays(#date(2026, 11, 29), -1)", .logical(false)),
        ("Date.IsInNextNDays(#date(2026, 11, 30), 2.0)", .logical(true)),
        ("Date.IsInCurrentDay(#datetime(2026, 11, 29, 16, 49, 46))", .logical(true)),
        ("DateTime.IsInCurrentHour(#date(2026, 11, 29))", .logical(false)),
        ("DateTime.IsInPreviousNHours(#date(2026, 11, 29), 24)", .logical(true)),
        (#"Date.IsInCurrentDay("2026-11-29")"#, .logical(true)),
        (#"Date.IsInCurrentDay("2026-01-01")"#, .logical(false)),
        ("Date.IsInCurrentDay(46000)", .logical(false)),
        // Cùng thời điểm đo, viết ở múi -12:00: ngày ghi là 28 nhưng hàm đổi về giờ máy.
        ("Date.IsInCurrentDay(#datetimezone(2026, 11, 28, 21, 49, 46, -12, 0))", .logical(true)),
        ("DateTime.IsInCurrentHour(#datetimezone(2026, 11, 28, 21, 49, 46, -12, 0))", .logical(true)),
        ("Date.IsInYearToDate(#date(2026, 11, 30))", .logical(false)),
        // Date.Month và Date.QuarterOfYear đọc ngày ghi trong giá trị, không đổi múi.
        ("Date.Month(#datetimezone(2026, 3, 31, 23, 30, 0, -12, 0))", .number(3)),
        ("Date.QuarterOfYear(#datetimezone(2026, 3, 31, 23, 30, 0, -12, 0))", .number(1)),
        ("List.Min({#datetimezone(2026, 1, 1, 5, 0, 0, 7, 0), #datetimezone(2026, 1, 1, 0, 0, 0, 0, 0), null})",
         .dateTimeZone(46_023 + 5.0 / 24, offsetMinutes: 420)),
    ]

    @Test(arguments: edgeCases)
    func edgeValuesMatchDesktop(source: String, expected: MValue) async throws {
        #expect(try await value(source) == expected)
    }

    @Test(arguments: [
        "Date.IsInNextNDays(#date(2026, 11, 30), 1.5)", "Date.IsInNextNDays(#date(2026, 11, 29), null)",
        "Date.IsInNextNDays(#date(2026, 11, 30), 100000000)", "Date.IsInCurrentDay(#time(1, 0, 0))", #"Date.Month("2026-03-01")"#,
    ])
    func invalidArgumentsAreErrors(source: String) async {
        await #expect(throws: MError.self) { try await value(source) }
    }

    /// Ngày ngoài phạm vi hay chữ không đúng dạng báo lỗi, không làm sập app và không âm thầm trả sai.
    @Test(arguments: [
        "Date.IsInCurrentDay(Date.AddDays(#date(2026, 1, 1), 1e20))", "Date.IsInYearToDate(Date.AddDays(#date(2026, 1, 1), #nan))",
        "DateTime.IsInCurrentHour(Date.AddDays(#datetime(2026, 1, 1, 0, 0, 0), -1e300))",
        #"DateTime.IsInCurrentHour("2026-11-29 4:49:00 PM")"#, #"Date.IsInCurrentYear("1/2/2026")"#, #"Date.IsInCurrentDay("2026-11-29x")"#,
    ])
    func unreadableDatesAreErrors(source: String) async {
        await #expect(throws: MError.self) { try await value(source) }
    }

    /// Đổi `datetimezone` về giờ máy theo độ lệch tại chính thời điểm của giá trị (giờ mùa hè).
    @Test func zonedValuesUseTheMachineOffsetAtTheirOwnInstant() async throws {
        // Máy ở New York, hôm nay trong tháng 11 (-05:00); 2026-07-01 04:30Z là 00:30 ngày 1/7 (-04:00), thuộc quý 3.
        let november = MClock.Instant(serial: 46_355.5, offsetMinutes: -300, timeZone: TimeZone(identifier: "America/New_York"))
        let result = try await MClock.$fixed.withValue(november) {
            try await MEvaluator(environment: MEnvironment())
                .evaluate(source: "Date.IsInPreviousQuarter(#datetimezone(2026, 7, 1, 4, 30, 0, 0, 0))")
        }
        #expect(result == .logical(true))
    }

    /// Một lần chạy truy vấn dùng một mốc giờ cho mọi dòng.
    @Test func oneEvaluationSeesOneInstant() async throws {
        let result = try await MEvaluator(environment: MEnvironment()).evaluate(source: "List.Transform({1..3}, each DateTime.IsInCurrentSecond(#datetime(2000, 1, 1, 0, 0, 0)))")
        #expect(result == .list([.logical(false), .logical(false), .logical(false)]))
        let seen = try await MCancellation.run { (MClock.now, { Thread.sleep(forTimeInterval: 0.02); return MClock.now }()) }
        #expect(seen.0 == seen.1)
    }

    @Test(arguments: ["List.Sum", "List.Product"])
    func listAggregatesRaiseTheItemsOwnError(function: String) async {
        do {
            _ = try await value("\(function)({1, error \"hỏng ô\"})")
            Issue.record("không báo lỗi")
        } catch {
            #expect("\(error)".contains("hỏng ô"), "\(error)")
        }
    }

    /// Không ghim đồng hồ thì dùng giờ thật của máy.
    @Test func withoutAFixedClockTheSystemTimeIsUsed() async throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy"
        let year = try #require(Int(formatter.string(from: Date())))
        let result = try await MEvaluator(environment: MEnvironment()).evaluate(source: "Date.IsInCurrentYear(#date(\(year), 6, 15))")
        #expect(result == .logical(true))
    }
}
