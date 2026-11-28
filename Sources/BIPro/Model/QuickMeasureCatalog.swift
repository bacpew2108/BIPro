// Wave 4B (T007): Thư viện 8 mẫu Quick Measures chuẩn Power BI sinh công thức DAX hợp lệ.
import DAXEngine
import Foundation
import PBIXKit

enum QuickMeasureTemplate: String, CaseIterable, Identifiable, Sendable {
    case ytdTotal
    case runningTotal
    case rollingAverage
    case percentOfGrandTotal
    case filteredValue
    case weightedAverage
    case yoyPercentChange
    case safeDivision

    var id: String { rawValue }

    @MainActor
    var title: String {
        switch self {
        case .ytdTotal: bi("Tổng luỹ kế năm (YTD)", "Year-to-date total")
        case .runningTotal: bi("Tổng luỹ kế (Running total)", "Running total")
        case .rollingAverage: bi("Trung bình trượt (Rolling average)", "Rolling average")
        case .percentOfGrandTotal: bi("Tỷ trọng % tổng (% of grand total)", "% of grand total")
        case .filteredValue: bi("Giá trị có bộ lọc (Filtered value)", "Filtered value")
        case .weightedAverage: bi("Trung bình có trọng số (Weighted average)", "Weighted average")
        case .yoyPercentChange: bi("Tăng trưởng YoY % (Year-over-year %)", "Year-over-year % change")
        case .safeDivision: bi("Phép chia an toàn (Division)", "Division")
        }
    }

    var needsDateColumn: Bool {
        switch self {
        case .ytdTotal, .rollingAverage, .yoyPercentChange: true
        default: false
        }
    }

    var needsCategoryColumn: Bool {
        switch self {
        case .runningTotal, .percentOfGrandTotal, .filteredValue, .weightedAverage: true
        default: false
        }
    }

    var needsSecondMeasureOrColumn: Bool {
        switch self {
        case .weightedAverage, .safeDivision: true
        default: false
        }
    }

    var needsFilterLiteral: Bool { self == .filteredValue }
    var needsWindowLength: Bool { self == .rollingAverage }

    static func filterLiteral(_ input: String, type: ModelMetadata.DataType) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        switch type {
        case .string:
            return "\"\(input.replacingOccurrences(of: "\"", with: "\"\""))\""
        case .int64:
            return Int64(trimmed).map { String($0) }
        case .double, .decimal:
            guard let value = Double(trimmed), value.isFinite else { return nil }
            return String(value)
        case .boolean:
            switch trimmed.lowercased() {
            case "true": return "TRUE()"
            case "false": return "FALSE()"
            default: return nil
            }
        case .dateTime:
            let format = Date.ISO8601FormatStyle().year().month().day().dateSeparator(.dash)
            guard let date = try? format.parse(trimmed), date.formatted(format) == trimmed else { return nil }
            let parts = trimmed.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            return "DATE(\(parts[0]), \(parts[1]), \(parts[2]))"
        default:
            return nil
        }
    }

    static func supportsFilter(type: ModelMetadata.DataType) -> Bool {
        switch type {
        case .string, .int64, .double, .decimal, .boolean, .dateTime: true
        default: false
        }
    }

    /// Sinh tên gợi ý và biểu thức DAX chuẩn cho mẫu hiện tại.
    func generate(
        baseMeasure: String,
        secondaryRef: String = "",
        dateTable: String = "",
        dateColumn: String = "",
        categoryTable: String = "",
        categoryColumn: String = "",
        filterValue: String = "",
        filterType: ModelMetadata.DataType = .string,
        rollingDays: Int = 30
    ) -> (suggestedName: String, expression: String) {
        let baseRef = DAXEngine.formatBracketIdentifier(baseMeasure)
        let dateRef = "\(DAXEngine.formatTableIdentifier(dateTable))\(DAXEngine.formatBracketIdentifier(dateColumn))"
        let catRef = "\(DAXEngine.formatTableIdentifier(categoryTable))\(DAXEngine.formatBracketIdentifier(categoryColumn))"
        let secRef = secondaryRef.contains("[") ? secondaryRef : DAXEngine.formatBracketIdentifier(secondaryRef)

        switch self {
        case .ytdTotal:
            return (
                "\(baseMeasure) YTD",
                "TOTALYTD(\(baseRef), \(dateRef))"
            )
        case .runningTotal:
            return (
                "\(baseMeasure) Running Total",
                """
                VAR __last = MAX(\(catRef))
                RETURN
                CALCULATE(
                    \(baseRef),
                    FILTER(
                        ALLSELECTED(\(catRef)),
                        \(catRef) <= __last
                    )
                )
                """
            )
        case .rollingAverage:
            let n = max(1, rollingDays)
            return (
                "\(baseMeasure) Rolling Avg \(n)D",
                """
                AVERAGEX(
                    DATESINPERIOD(\(dateRef), MAX(\(dateRef)), -\(n), DAY),
                    \(baseRef)
                )
                """
            )
        case .percentOfGrandTotal:
            return (
                "\(baseMeasure) % of Total",
                "DIVIDE(\(baseRef), CALCULATE(\(baseRef), ALLSELECTED(\(catRef))))"
            )
        case .filteredValue:
            let literal = Self.filterLiteral(filterValue, type: filterType)
            return (
                "\(baseMeasure) for \(filterValue.isEmpty ? "Filter" : filterValue)",
                literal.map { "CALCULATE(\(baseRef), \(catRef) = \($0))" } ?? ""
            )
        case .weightedAverage:
            return (
                "\(baseMeasure) Weighted Avg",
                "DIVIDE(SUMX(VALUES(\(catRef)), \(baseRef) * \(secRef)), SUMX(VALUES(\(catRef)), \(secRef)))"
            )
        case .yoyPercentChange:
            return (
                "\(baseMeasure) YoY %",
                """
                VAR __curr = \(baseRef)
                VAR __prev = CALCULATE(\(baseRef), SAMEPERIODLASTYEAR(\(dateRef)))
                RETURN
                    DIVIDE(__curr - __prev, __prev)
                """
            )
        case .safeDivision:
            return (
                "\(baseMeasure) Ratio",
                "DIVIDE(\(baseRef), \(secRef), 0)"
            )
        }
    }
}
