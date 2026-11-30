import ColumnStore
import Foundation
import MEngine

/// Danh mục đầy đủ 12 kiểu dữ liệu Power Query theo đúng thứ tự quan sát trên Power BI Desktop (K2-B04).
enum MColumnTypeCatalog {
    static let orderedTypes: [MColumnType] = [
        .decimal,
        .fixedDecimal,
        .wholeNumber,
        .percentage,
        .dateTime,
        .date,
        .time,
        .dateTimeZone,
        .duration,
        .text,
        .logical,
        .binary,
    ]

    static func title(for type: MColumnType) -> Bilingual {
        switch type {
        case .decimal: Bilingual(vi: "Số thập phân", en: "Decimal Number")
        case .fixedDecimal: Bilingual(vi: "Số thập phân cố định", en: "Fixed decimal number")
        case .wholeNumber: Bilingual(vi: "Số nguyên", en: "Whole Number")
        case .percentage: Bilingual(vi: "Phần trăm", en: "Percentage")
        case .dateTime: Bilingual(vi: "Ngày giờ", en: "Date/Time")
        case .date: Bilingual(vi: "Ngày", en: "Date")
        case .time: Bilingual(vi: "Giờ", en: "Time")
        case .dateTimeZone: Bilingual(vi: "Ngày/Giờ/Múi giờ", en: "Date/Time/Timezone")
        case .duration: Bilingual(vi: "Khoảng thời gian", en: "Duration")
        case .text: Bilingual(vi: "Văn bản", en: "Text")
        case .logical: Bilingual(vi: "Đúng-Sai", en: "True/False")
        case .binary: Bilingual(vi: "Nhị phân", en: "Binary")
        case .any: Bilingual(vi: "Bất kỳ", en: "Any")
        }
    }

    static func idSuffix(for type: MColumnType) -> String {
        switch type {
        case .decimal: "decimal"
        case .fixedDecimal: "fixedDecimal"
        case .wholeNumber: "wholeNumber"
        case .percentage: "percentage"
        case .dateTime: "dateTime"
        case .date: "date"
        case .time: "time"
        case .dateTimeZone: "dateTimeZone"
        case .duration: "duration"
        case .text: "text"
        case .logical: "logical"
        case .binary: "binary"
        case .any: "any"
        }
    }

    static func ribbonCommand(for type: MColumnType) -> QueryRibbonCommand {
        switch type {
        case .decimal: .changeTypeDecimal
        case .fixedDecimal: .changeTypeFixedDecimal
        case .wholeNumber: .changeTypeWholeNumber
        case .percentage: .changeTypePercentage
        case .dateTime: .changeTypeDateTime
        case .date: .changeTypeDate
        case .time: .changeTypeTime
        case .dateTimeZone: .changeTypeDateTimeZone
        case .duration: .changeTypeDuration
        case .text: .changeTypeText
        case .logical: .changeTypeLogical
        case .binary: .changeTypeBinary
        case .any: .changeTypeText
        }
    }

    /// Kiểu mặc định cho hộp Change Type with Locale dựa trên kiểu hiện tại của cột.
    static func defaultType(for daxType: DAXType?, sourceType: MSourceType?) -> MColumnType {
        if let sourceType {
            switch sourceType {
            case .date: return .date
            case .dateTime: return .dateTime
            case .time: return .time
            case .dateTimeZone: return .dateTimeZone
            case .duration: return .duration
            case .binary: return .binary
            case .list, .record: return .text
            }
        }
        switch daxType {
        case .integer: return .wholeNumber
        case .double: return .decimal
        case .currency: return .fixedDecimal
        case .dateTime: return .dateTime
        case .boolean: return .logical
        case .string, nil: return .text
        }
    }

    /// Gợi ý định dạng mẫu theo kiểu dữ liệu trong hộp Change Type with Locale (khớp quan sát W0 cho Time).
    static func sampleInputs(for type: MColumnType, locale: String = "en-US") -> String? {
        switch type {
        case .decimal: return locale == "vi-VN" ? "1.234,56" : "1,234.56"
        case .fixedDecimal: return locale == "vi-VN" ? "1.234,56 ₫" : "$1,234.56"
        case .wholeNumber: return locale == "vi-VN" ? "1.234" : "1,234"
        case .percentage: return "12.5%"
        case .date: return locale == "vi-VN" ? "31/12/2025" : "12/31/2025"
        case .dateTime: return locale == "vi-VN" ? "31/12/2025 14:45:00" : "12/31/2025 2:45:00 PM"
        case .time: return "2:45 PM, 2:45:33 PM"
        case .dateTimeZone: return "2025-01-02T13:04:05+07:00"
        case .duration: return "1.02:03:04"
        case .logical: return "true, false"
        case .text, .binary, .any: return nil
        }
    }
}
