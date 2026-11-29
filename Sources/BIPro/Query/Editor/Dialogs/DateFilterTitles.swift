import MEngine

/// Chữ của bộ lọc ngày tương đối, dùng chung cho menu cột và hộp Filter Rows.
extension DateUnit {
    private var names: (vi: String, en: String) {
        switch self {
        case .year: ("năm", "year")
        case .quarter: ("quý", "quarter")
        case .month: ("tháng", "month")
        case .week: ("tuần", "week")
        case .day: ("ngày", "day")
        case .hour: ("giờ", "hour")
        case .minute: ("phút", "minute")
        case .second: ("giây", "second")
        }
    }

    /// Tên menu con (Year, Quarter…).
    var title: Bilingual { Bilingual(vi: names.vi.prefix(1).uppercased() + names.vi.dropFirst(), en: mName) }

    /// Đơn vị của `is in the next` (years, quarters…).
    var pluralTitle: Bilingual { Bilingual(vi: names.vi, en: names.en + "s") }

    /// Toán tử `is in year`….
    var operatorTitle: Bilingual { Bilingual(vi: "trong \(names.vi)", en: "is in \(names.en)") }

    fileprivate var vietnamese: String { names.vi }
}

extension DatePeriod {
    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
                                 "November", "December"]

    /// Chữ trong ô chọn của hộp Filter Rows.
    func title(for unit: DateUnit) -> Bilingual {
        if unit == .day {
            switch self {
            case .previous: return Bilingual(vi: "Hôm qua", en: "Yesterday")
            case .current: return Bilingual(vi: "Hôm nay", en: "Today")
            case .next: return Bilingual(vi: "Ngày mai", en: "Tomorrow")
            default: break
            }
        }
        let vi = unit.vietnamese, en = unit.mName
        switch self {
        case .previous: return Bilingual(vi: "\(vi.prefix(1).uppercased() + vi.dropFirst()) trước", en: "Last \(en)")
        case .current: return Bilingual(vi: "\(vi.prefix(1).uppercased() + vi.dropFirst()) này", en: "This \(en)")
        case .next: return Bilingual(vi: "\(vi.prefix(1).uppercased() + vi.dropFirst()) sau", en: "Next \(en)")
        case .yearToDate: return Bilingual(vi: "Từ đầu năm", en: "Year To Date")
        case .number(let number):
            if unit == .month, (1...12).contains(number) { return Bilingual(vi: "Tháng \(number)", en: Self.months[number - 1]) }
            return Bilingual(vi: "Quý \(number)", en: "Quarter \(number)")
        }
    }
}
