import Foundation
import PBIXKit

/// Cú pháp văn bản của Time, DateTimeZone và Duration (probe Đợt 1).
enum ColumnTypeFormats {
    static let secondsPerDay = 86_400.0

    static func converter(for kind: MType.Kind, locale: Locale?) -> (MValue) -> MValue? {
        let culture = locale ?? Locale(identifier: "en_US_POSIX")
        let formats: [DateFormatter.Style] = [.medium, .short, .none]
        let formatters: [DateFormatter] = kind == .time || kind == .datetimezone ? formats.map { timeStyle in
            let formatter = DateFormatter()
            formatter.locale = culture
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.defaultDate = Date(timeIntervalSinceReferenceDate: 0)
            formatter.dateStyle = kind == .time ? .none : .short
            formatter.timeStyle = timeStyle
            return formatter
        } : []
        func localized(_ text: String) -> Date? {
            formatters.lazy.compactMap { $0.date(from: text) }.first
        }
        return { value in
            if case .null = value { return .null }
            let text: String? = if case .text(let text) = value { text.trimmingCharacters(in: .whitespacesAndNewlines) } else { nil }
            switch kind {
            case .time:
                let serial: Double?
                // [SUY ĐOÁN] Dùng phần giờ với datetime và số ngày phân số.
                switch value {
                case .time(let days): serial = days
                case .dateTime(let days), .dateTimeZone(let days, _): serial = days - floor(days)
                case .text:
                    serial = text.flatMap { time($0) ?? localized($0).map { $0.timeIntervalSinceReferenceDate / secondsPerDay } }
                default: serial = MOperators.number(value)
                }
                guard let serial, (0..<1).contains(serial) else { return nil }
                return .time(serial)
            case .datetimezone:
                switch value {
                case .dateTimeZone: return value
                case .dateTime(let serial), .date(let serial): return zoned(serial)
                case .text:
                    return text.flatMap { text in
                        zone(text) { localized($0).map { $0.timeIntervalSince1970 / secondsPerDay + 25_569 } }
                    }
                default: return MOperators.number(value).flatMap { zoned($0) }
                }
            case .duration:
                let days: Double?
                if case .duration(let serial) = value { days = serial }
                else { days = text.flatMap(duration) ?? MOperators.number(value) }
                guard let days, validDuration(days) else { return nil }
                return .duration(days)
            case .binary:
                if case .binary = value { return value }
                return text.flatMap { Data(base64Encoded: $0) }.map(MValue.binary)
            default:
                return nil
            }
        }
    }

    static func conversionError(_ kind: MType.Kind) -> String {
        switch kind {
        case .time:
            return "Expression.Error: " + lt("Không đọc được đầu vào dưới dạng Time.", "We couldn't parse the input provided as a Time value.")
        case .datetimezone:
            return "DataFormat.Error: " + lt("Không đọc được đầu vào dưới dạng DateTimeZone.", "We couldn't parse the input provided as a DateTimeZone value.")
        case .duration:
            return "Expression.Error: " + lt("Không đọc được literal Duration.", "We couldn't parse the Duration literal.")
        default:
            return "DataFormat.Error: " + lt("Chuỗi Base64 không hợp lệ.", "The Base64 string is invalid.")
        }
    }

    static func time(_ text: String) -> Double? {
        let fields = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(fields.count), let hour = Int(fields[0]), (0..<24).contains(hour),
              let minute = Int(fields[1]), (0..<60).contains(minute) else { return nil }
        var second = 0.0
        if fields.count == 3 {
            let token = fields[2]
            guard !token.isEmpty, token.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
                  let parsed = Double(token), (0..<60).contains(parsed) else { return nil }
            second = parsed
        }
        return (Double(hour * 3600 + minute * 60) + second) / secondsPerDay
    }

    static func duration(_ text: String) -> Double? {
        let negative = text.hasPrefix("-")
        let body = negative || text.hasPrefix("+") ? text.dropFirst() : text[...]
        guard body.filter({ $0 == ":" }).count == 2, let colon = body.firstIndex(of: ":") else { return nil }
        let leading = body[..<colon].split(separator: ".", omittingEmptySubsequences: false)
        if leading.count == 1, let fraction = time(String(body)) { return negative ? -fraction : fraction }
        guard leading.count == 2, let days = Int(leading[0]), days >= 0,
              let fraction = time(String(leading[1]) + body[colon...]) else { return nil }
        let magnitude = Double(days) + fraction
        guard validDuration(magnitude) else { return nil }
        return negative ? -magnitude : magnitude
    }

    /// Đưa phần lẻ về một cách biểu diễn: làm tròn tới 100 ns (độ chính xác của M) rồi mới chia, nên giá trị nguồn lưu bằng phép
    /// chia khác (PostgreSQL), giá trị đọc từ chữ trên lưới và literal M ra cùng một số.
    static func normalizedSeconds(in serial: Double) -> Double {
        guard serial.isFinite else { return serial }
        let wholeDays = serial.rounded(.towardZero)
        let seconds = ((serial - wholeDays) * secondsPerDay * 10_000_000).rounded() / 10_000_000
        return wholeDays + seconds / secondsPerDay
    }

    static func validDuration(_ days: Double) -> Bool {
        Int64(exactly: (abs(days) * secondsPerDay * 10_000_000).rounded()) != nil
    }

    static func zone(_ text: String, parseLocal: (String) -> Double? = { _ in nil }) -> MValue? {
        let stamp: String
        let offset: Int?
        if text.hasSuffix("Z") {
            stamp = String(text.dropLast()).trimmingCharacters(in: .whitespaces)
            offset = 0
        } else {
            let suffix = Array(text.suffix(6))
            if suffix.count == 6, suffix[0] == "+" || suffix[0] == "-", suffix[3] == ":" {
                guard let hours = Int(String(suffix[1...2])), let minutes = Int(String(suffix[4...5])),
                      (0...14).contains(hours), (0..<60).contains(minutes), hours * 60 + minutes <= 840 else { return nil }
                stamp = String(text.dropLast(6)).trimmingCharacters(in: .whitespaces)
                offset = (suffix[0] == "-" ? -1 : 1) * (hours * 60 + minutes)
            } else {
                stamp = text
                offset = nil
            }
        }
        guard let serial = isoDateTime(stamp) ?? parseLocal(stamp) else { return nil }
        return zoned(serial, offset: offset)
    }

    static func zoned(_ serial: Double, offset: Int? = nil) -> MValue? {
        guard serial >= -693_593, serial < 2_958_466 else { return nil }
        // [SUY ĐOÁN] Đầu vào thiếu offset lấy múi giờ địa phương của máy.
        let seconds = (serial - 25_569) * secondsPerDay
        let minutes = offset ?? TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: seconds)) / 60
        guard (-840...840).contains(minutes) else { return nil }
        return .dateTimeZone(serial, offsetMinutes: minutes)
    }

    private static func isoDateTime(_ text: String) -> Double? {
        let parts = text.split(maxSplits: 1, whereSeparator: { $0 == "T" || $0 == " " })
        guard let date = parts.first else { return nil }
        let fields = date.split(separator: "-", omittingEmptySubsequences: false)
        guard fields.count == 3, fields[0].count == 4, fields[1].count == 2, fields[2].count == 2,
              let year = Int(fields[0]), let month = Int(fields[1]), let day = Int(fields[2]),
              let serial = MDates.serial(year: year, month: month, day: day) else { return nil }
        if parts.count == 1 { return serial }
        return time(String(parts[1])).map { serial + $0 }
    }

    static func zoneText(_ serial: Double, offset: Int) -> String? {
        guard serial >= -693_593, serial < 2_958_466, (-840...840).contains(offset) else { return nil }
        let wholeDay = floor(serial)
        let microsPerDay: Int64 = 86_400_000_000
        let micros = Int64(((serial - wholeDay) * Double(microsPerDay)).rounded())
        let civil = ValueDateHelper.civilFromSerial(wholeDay + Double(micros / microsPerDay))
        let date = String(format: "%04d-%02d-%02d", civil.year, civil.month, civil.day)
        return date + "T" + clockText(ticks: (micros % microsPerDay) * 10) + zoneOffsetText(offset)
    }

    static func zoneOffsetText(_ offset: Int) -> String {
        let sign = offset < 0 ? "-" : "+"
        let bounded = abs(min(max(offset, -840), 840))
        return sign + String(format: "%02d:%02d", bounded / 60, bounded % 60)
    }

    static func durationText(_ days: Double) -> String? {
        guard let ticks = Int64(exactly: (abs(days) * secondsPerDay * 10_000_000).rounded()) else { return nil }
        let whole = ticks / 864_000_000_000
        let clock = clockText(ticks: ticks % 864_000_000_000)
        return (days < 0 ? "-" : "") + (whole > 0 ? "\(whole)." : "") + clock
    }

    private static func clockText(ticks: Int64) -> String {
        let seconds = ticks / 10_000_000
        var time = String(format: "%02lld:%02lld:%02lld", seconds / 3600, seconds / 60 % 60, seconds % 60)
        if ticks % 10_000_000 != 0 {
            var digits = String(format: "%07lld", ticks % 10_000_000)
            while digits.hasSuffix("0") { digits.removeLast() }
            time += "." + digits
        }
        return time
    }
}

/// Phase K4-01: chuyển đổi giá trị DateTimeZone ở ranh giới nạp vào mô hình Tabular (lấy ngày giờ cục bộ ghi trong giá trị, bỏ offset).
public enum MTemporalModelConverter {
    public static func dateTimeZoneLocalSerial(_ text: String) -> Double? {
        guard case .dateTimeZone(let serial, _)? = ColumnTypeFormats.zone(text) else { return nil }
        return serial
    }
}
