// Phase P Hướng A (P1-02): Chính sách Làm mới Gia tăng (Incremental Refresh — RangeStart / RangeEnd) chuẩn Power BI Desktop.
import Foundation

public enum IncrementalPeriodUnit: String, Codable, Equatable, Sendable, CaseIterable {
    case day
    case month
    case quarter
    case year

    public var localizedLabel: (vi: String, en: String) {
        switch self {
        case .day: ("Ngày", "Days")
        case .month: ("Tháng", "Months")
        case .quarter: ("Quý", "Quarters")
        case .year: ("Năm", "Years")
        }
    }
}

public struct IncrementalWindow: Equatable, Sendable {
    public let archiveStart: Date
    public let refreshStart: Date
    public let refreshEnd: Date

    public init(archiveStart: Date, refreshStart: Date, refreshEnd: Date) {
        self.archiveStart = archiveStart
        self.refreshStart = refreshStart
        self.refreshEnd = refreshEnd
    }
}

public struct IncrementalRefreshPolicy: Codable, Equatable, Sendable, Identifiable {
    public static let annotationKey = "BIPro_IncrementalRefresh"

    public var id: String { tableName }
    public var tableName: String
    public var dateColumn: String
    public var archivePeriods: Int
    public var archiveUnit: IncrementalPeriodUnit
    public var refreshPeriods: Int
    public var refreshUnit: IncrementalPeriodUnit
    public var onlyRefreshCompletePeriods: Bool
    public var detectDataChangesColumn: String?

    public init(
        tableName: String,
        dateColumn: String,
        archivePeriods: Int = 5,
        archiveUnit: IncrementalPeriodUnit = .year,
        refreshPeriods: Int = 10,
        refreshUnit: IncrementalPeriodUnit = .day,
        onlyRefreshCompletePeriods: Bool = false,
        detectDataChangesColumn: String? = nil
    ) {
        self.tableName = tableName
        self.dateColumn = dateColumn
        self.archivePeriods = max(1, archivePeriods)
        self.archiveUnit = archiveUnit
        self.refreshPeriods = max(1, refreshPeriods)
        self.refreshUnit = refreshUnit
        self.onlyRefreshCompletePeriods = onlyRefreshCompletePeriods
        self.detectDataChangesColumn = detectDataChangesColumn
    }

    /// Kiểm tra điều kiện hợp lệ chuẩn Power BI Desktop: cần đủ cặp tham số `RangeStart` và `RangeEnd`.
    public func validate(availableParameters: Set<String>) -> String? {
        guard availableParameters.contains("RangeStart") && availableParameters.contains("RangeEnd") else {
            return lt(
                "Làm mới gia tăng yêu cầu hai tham số Power Query tên `RangeStart` và `RangeEnd` (kiểu Date/Time).",
                "Incremental refresh requires two Power Query parameters named `RangeStart` and `RangeEnd` (Date/Time)."
            )
        }
        guard !dateColumn.trimmingCharacters(in: .whitespaces).isEmpty else {
            return lt("Cần chọn một cột ngày/giờ để phân vùng.", "Select a Date/Time column for partitioning.")
        }
        guard archivePeriods >= 1 && refreshPeriods >= 1 else {
            return lt("Số chu kỳ lưu trữ và làm mới phải lớn hơn 0.", "Archive and refresh period counts must be positive.")
        }
        return nil
    }

    /// Tính khoảng thời gian `[archiveStart, refreshStart, refreshEnd]` theo mốc `now` (UTC Calendar tất định).
    public func computeWindow(relativeTo now: Date = Date(), calendar: Calendar = Calendar(identifier: .gregorian)) -> IncrementalWindow {
        var cal = calendar
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let end: Date
        if onlyRefreshCompletePeriods {
            end = cal.startOfDay(for: now)
        } else {
            end = now
        }
        let refreshStart = subtract(refreshPeriods, unit: refreshUnit, from: end, calendar: cal)
        let archiveStart = subtract(archivePeriods, unit: archiveUnit, from: end, calendar: cal)
        return IncrementalWindow(archiveStart: min(archiveStart, refreshStart), refreshStart: refreshStart, refreshEnd: end)
    }

    private func subtract(_ count: Int, unit: IncrementalPeriodUnit, from date: Date, calendar: Calendar) -> Date {
        switch unit {
        case .day:
            return calendar.date(byAdding: .day, value: -count, to: date) ?? date
        case .month:
            return calendar.date(byAdding: .month, value: -count, to: date) ?? date
        case .quarter:
            return calendar.date(byAdding: .month, value: -(count * 3), to: date) ?? date
        case .year:
            return calendar.date(byAdding: .year, value: -count, to: date) ?? date
        }
    }

    public static func encodeMap(_ policies: [String: IncrementalRefreshPolicy]) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(policies) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeMap(from json: String?) -> [String: IncrementalRefreshPolicy] {
        guard let json, let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: IncrementalRefreshPolicy].self, from: data) else {
            return [:]
        }
        return decoded
    }
}
