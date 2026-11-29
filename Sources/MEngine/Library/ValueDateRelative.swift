// Lọc ngày tương đối: `Date.IsInCurrent…`, `IsInNext…`, `IsInPrevious…`, `IsInYearToDate` và `DateTime.IsIn…` cho giờ, phút, giây.
// Ngữ nghĩa đo trên Power BI Desktop 2.160 (docs/phase-k-evidence/dot1/lead/desktop/QUAN-SAT-UI.md, lượt 3).

import Foundation
import PBIXKit

/// Đồng hồ của các hàm M phụ thuộc thời điểm hiện tại.
public enum MClock {
    public struct Instant: Sendable, Equatable {
        /// Giờ máy, số ngày kể từ 1899-12-30.
        public var serial: Double
        /// Độ lệch giờ máy so với UTC lúc đó, phút.
        public var offsetMinutes: Int
        /// Múi giờ máy, để đổi giá trị ở thời điểm khác (giờ mùa hè); `nil` thì độ lệch không đổi.
        public var timeZone: TimeZone?

        public init(serial: Double, offsetMinutes: Int, timeZone: TimeZone? = nil) {
            self.serial = serial
            self.offsetMinutes = offsetMinutes
            self.timeZone = timeZone
        }

        /// Độ lệch giờ máy tại một thời điểm UTC (serial M).
        func offsetMinutes(atUTC utc: Double) -> Int {
            guard let timeZone else { return offsetMinutes }
            return timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: (utc - 25_569) * 86_400)) / 60
        }
    }

    /// Test ghim thời điểm; `nil` thì dùng giờ hệ thống.
    @TaskLocal public static var fixed: Instant?

    /// Bộ thông dịch chạy trên hàng đợi riêng, nơi không thấy `fixed` của Task gọi: `MCancellation.run` chép sang luồng.
    static let threadKey = "BIPro.MClock"

    public static var now: Instant {
        fixed ?? Thread.current.threadDictionary[threadKey] as? Instant ?? system()
    }

    static func system() -> Instant {
        let date = Date(), zone = TimeZone.current
        let offset = zone.secondsFromGMT(for: date)
        return Instant(serial: (date.timeIntervalSince1970 + Double(offset)) / 86_400 + 25_569, offsetMinutes: offset / 60, timeZone: zone)
    }
}

enum ValueDateRelative {
    private typealias Unit = DateUnit

    private enum Window {
        case current, next, previous
    }

    /// Khoảng ngày hợp lệ của M: 0001-01-01 tới hết 9999-12-31.
    private static let serialRange = -693_593.0...2_958_465.999_988

    /// Giờ máy của giá trị; `nil` cho kiểu mà Desktop trả `false` (số).
    private static func localSerial(_ value: MValue, now: MClock.Instant) throws -> Double? {
        switch value {
        case .date(let serial), .dateTime(let serial): return serial
        case .dateTimeZone(let serial, let offset):
            let utc = serial - Double(offset) / 1_440
            guard serialRange.contains(utc) else { return utc }   // `matches` báo lỗi ngoài phạm vi
            return utc + Double(now.offsetMinutes(atUTC: utc)) / 1_440
        case .number, .currency: return nil
        case .text(let text):
            if let serial = serial(of: text) { return serial }
        default: break
        }
        throw MError.expression(lt("DataFormat.Error: Không chuyển được giá trị sang Date.", "DataFormat.Error: We couldn't convert to Date."))
    }

    /// Chỉ nhận `yyyy-MM-dd`, có thể kèm `HH:mm[:ss]`. [SUY ĐOÁN] Dạng khác báo lỗi chứ không đoán (mới đo dạng này).
    private static func serial(of text: String) -> Double? {
        let pattern = /(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}(?:\.\d+)?))?)?/
        guard let match = text.wholeMatch(of: pattern), let year = Int(match.1), let month = Int(match.2), let day = Int(match.3),
              let serial = MDates.serial(year: year, month: month, day: day) else { return nil }
        let hour = match.4.flatMap { Double($0) } ?? 0, minute = match.5.flatMap { Double($0) } ?? 0
        let second = match.6.flatMap { Double($0) } ?? 0
        guard hour < 24, minute < 60, second < 60 else { return nil }
        return serial + (hour * 3_600 + minute * 60 + second) / 86_400
    }

    private static var outOfRange: MError {
        MError.expression(lt("Phép tính ngày giờ cho kết quả ngoài phạm vi cho phép.",
                             "The DateTime operation failed because the resulting value falls outside the range of allowed values."))
    }

    private static func count(_ value: MValue) throws -> Int {
        if case .null = value {
            throw MError.expression(lt("Không chuyển được null sang Number.", "We cannot convert the value null to type Number."))
        }
        guard let number = MOperators.number(value), number == number.rounded(), abs(number) <= Double(Int32.max) else {
            throw MError.expression(lt("Số nằm ngoài phạm vi số nguyên 32 bit.", "The number is out of range of a 32 bit integer value."))
        }
        return Int(number)
    }

    private static func matches(_ value: MValue, unit: Unit, window: Window, count: Int) throws -> MValue {
        if case .null = value { return .null }
        let now = MClock.now
        guard let serial = try localSerial(value, now: now) else { return .logical(false) }
        guard serialRange.contains(serial) else { throw outOfRange }
        guard count > 0 else { return .logical(false) }
        let current = unit.index(now.serial), index = unit.index(serial)
        switch window {
        case .current:
            return .logical(index == current)
        case .next, .previous:
            let edge = window == .next ? current + count : current - count
            guard (unit.index(serialRange.lowerBound)...unit.index(serialRange.upperBound)).contains(edge) else {
                throw outOfRange
            }
            return .logical(window == .next ? index > current && index <= edge : index < current && index >= edge)
        }
    }

    static let functions: [MFunction] = Unit.allCases.flatMap { unit in
        let relative: [(String, Window)] = [("Current", .current), ("Next", .next), ("Previous", .previous)]
        let single = relative.map { prefix, window in
            MFunction(name: "\(unit.namespace).IsIn\(prefix)\(unit.mName)", parameters: [MParameter(name: "dateTime")], observed: true) {
                try matches($0[0], unit: unit, window: window, count: 1)
            }
        }
        let several = relative.dropFirst().map { prefix, window in
            let name = "\(unit.namespace).IsIn\(prefix)N\(unit.mName)s"
            return MFunction(name: name, parameters: [MParameter(name: "dateTime"), MParameter(name: "number")], observed: true) {
                if case .null = $0[0] { return .null }
                return try matches($0[0], unit: unit, window: window, count: count($0[1]))
            }
        }
        return single + several
    } + [
        MFunction(name: "Date.IsInYearToDate", parameters: [MParameter(name: "dateTime")], observed: true) { args in
            if case .null = args[0] { return .null }
            let now = MClock.now
            guard let serial = try localSerial(args[0], now: now) else { return .logical(false) }
            guard serialRange.contains(serial) else { throw outOfRange }
            return .logical(Unit.year.index(serial) == Unit.year.index(now.serial) && Unit.day.index(serial) <= Unit.day.index(now.serial))
        },
    ]
}

private extension DateUnit {
    /// Số thứ tự của kỳ chứa `serial`; hai thời điểm cùng kỳ thì cùng số.
    func index(_ serial: Double) -> Int {
        let milliseconds = Int((serial * 86_400_000).rounded())
        func floored(_ value: Int, _ size: Int) -> Int { value >= 0 ? value / size : (value - size + 1) / size }
        let day = floored(milliseconds, 86_400_000)
        switch self {
        case .year: return ValueDateHelper.civilFromSerial(Double(day)).year
        case .quarter, .month:
            let civil = ValueDateHelper.civilFromSerial(Double(day))
            return civil.year * (self == .month ? 12 : 4) + (civil.month - 1) / (self == .month ? 1 : 3)
        // Tuần bắt đầu Chủ nhật (đo ở `en-US`); serial 1 (1899-12-31) là Chủ nhật. [SUY ĐOÁN] cho ngôn ngữ khác.
        case .week: return floored(day - 1, 7)
        case .day: return day
        case .hour: return floored(milliseconds, 3_600_000)
        case .minute: return floored(milliseconds, 60_000)
        case .second: return floored(milliseconds, 1_000)
        }
    }
}
