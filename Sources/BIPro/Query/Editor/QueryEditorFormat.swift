import Foundation
import ColumnStore

public enum QueryEditorFormat {
    /// "93%": làm tròn gần nhất; total == 0 → "0%"
    public static func percent(_ part: Int, of total: Int) -> String {
        guard total > 0 else { return "0%" }
        let p = (Double(part) / Double(total) * 100.0).rounded()
        return "\(Int(p))%"
    }

    /// rows ≤ 999: "9 cột · 500 dòng"; rows ≥ 1000: "9 cột · 999+ dòng"
    public static func statusSummary(columns: Int, rows: Int, language: ResolvedLanguage = .vi) -> String {
        if language == .en {
            return rows <= 999 ? "\(columns) columns · \(rows) rows" : "\(columns) columns · 999+ rows"
        }
        if rows <= 999 {
            return biN("\(columns) cột · \(rows) dòng", "\(columns) columns · \(rows) rows")
        } else {
            return biN("\(columns) cột · 999+ dòng", "\(columns) columns · 999+ rows")
        }
    }

    /// "Dựa trên 1000 dòng đầu" (rowsProfiled là số dòng của preview; < 1000 thì "Dựa trên 500 dòng")
    public static func profileCaption(rowsProfiled: Int, language: ResolvedLanguage = .vi) -> String {
        if language == .en {
            return rowsProfiled >= 1000 ? "Based on top 1000 rows" : "Based on \(rowsProfiled) rows"
        }
        if rowsProfiled >= 1000 {
            return biN("Dựa trên 1000 dòng đầu", "Based on the first 1000 rows")
        } else {
            return biN("Dựa trên \(rowsProfiled) dòng", "Based on \(rowsProfiled) rows")
        }
    }

    /// integer, double, currency → "123"; string → "ABC"; dateTime → "Ngày"; boolean → "T/F"
    public static func typeBadge(_ type: DAXType) -> String {
        switch type {
        case .integer, .double, .currency:
            return "123"
        case .string:
            return "ABC"
        case .dateTime:
            return biN("Ngày", "Date")
        case .boolean:
            return "T/F"
        }
    }

    /// Nhãn kiểu có xét kiểu Power Query của nguồn (VM-F15): Time → "Giờ", Duration → "TG", Binary → "Bin", DateTimeZone → "TZ".
    public static func typeBadge(_ type: DAXType, source: MSourceType?) -> String {
        switch source {
        case .time: biN("Giờ", "Time")
        case .duration: "TG"
        case .binary: "Bin"
        case .dateTimeZone: "TZ"
        default: typeBadge(type)
        }
    }

    /// Đầu trái thanh trạng thái (Phase J): "14 COLUMNS, 999+ ROWS" như Power BI.
    public static func statusLeft(columns: Int, rows: Int, language: ResolvedLanguage) -> String {
        let count = rows <= 999 ? "\(rows)" : "999+"
        return language == .en ? "\(columns) COLUMNS, \(count) ROWS" : "\(columns) CỘT, \(count) DÒNG"
    }

    /// Đầu phải thanh trạng thái (Phase J): "PREVIEW DOWNLOADED AT 3:43 PM" như Power BI.
    public static func previewStamp(_ date: Date, language: ResolvedLanguage) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = language == .en ? "h:mm a" : "HH:mm"
        let time = formatter.string(from: date)
        return language == .en ? "PREVIEW DOWNLOADED AT \(time)" : "BẢN XEM TRƯỚC TẢI LÚC \(time)"
    }

    /// Biểu tượng kiểu ở tiêu đề cột lưới xem trước (Phase J), như Power BI: `1²₃`, `1.2`, `Aᴮc`, lịch.
    public enum TypeGlyph: Equatable, Sendable { case text(String), symbol(String) }

    public static func typeGlyph(_ type: DAXType) -> TypeGlyph {
        switch type {
        case .integer: .text("1²₃")
        case .double: .text("1.2")
        case .currency: .text("$")
        case .string: .text("Aᴮc")
        case .dateTime: .symbol("calendar")
        case .boolean: .text("T/F")
        }
    }

    /// valid + error + empty
    public static func countLine(_ profile: ColumnProfile) -> Int {
        profile.valid + profile.error + profile.empty
    }
}
