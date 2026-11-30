import Foundation

/// Phím định dạng nhanh (`$`, `%`, `,`, `.00`) trên thanh Ribbon `Công cụ cột` (Column Tools).
enum ColumnFormatShortcut {
    /// Đặt định dạng tiền tệ (`\$#,0.00`), giữ độ chính xác thập phân nếu định dạng hiện tại đã đặt.
    static func currency(current: String?) -> String {
        guard let cur = current?.trimmingCharacters(in: .whitespacesAndNewlines), !cur.isEmpty else {
            return "\\$#,0.00"
        }
        if cur.contains("$") {
            return cur
        }
        if let dotIdx = cur.firstIndex(of: ".") {
            let afterDot = cur[cur.index(after: dotIdx)...].prefix { $0 == "0" || $0 == "#" }
            if !afterDot.isEmpty {
                return "\\$#,0.\(afterDot)"
            }
        }
        return "\\$#,0.00"
    }

    /// Đặt định dạng phần trăm (`0.00%`), giữ độ chính xác thập phân nếu đã có.
    static func percent(current: String?) -> String {
        guard let cur = current?.trimmingCharacters(in: .whitespacesAndNewlines), !cur.isEmpty else {
            return "0.00%"
        }
        if cur.hasSuffix("%") {
            return cur
        }
        if let dotIdx = cur.firstIndex(of: ".") {
            let afterDot = cur[cur.index(after: dotIdx)...].prefix { $0 == "0" || $0 == "#" }
            if !afterDot.isEmpty {
                return "0.\(afterDot)%"
            }
        }
        return "0.00%"
    }

    /// Bật / tắt dấu phân tách hàng nghìn (`#,`).
    static func toggleThousandsSeparator(current: String?) -> String {
        guard let cur = current?.trimmingCharacters(in: .whitespacesAndNewlines), !cur.isEmpty else {
            return "#,0"
        }
        if cur.contains("#,") {
            return cur.replacingOccurrences(of: "#,", with: "")
        }
        if cur.hasPrefix("\\$") {
            return "\\$#," + cur.dropFirst(2)
        }
        if cur.hasPrefix("$") {
            return "$#," + cur.dropFirst(1)
        }
        if cur.hasPrefix("0") {
            return "#," + cur
        }
        return "#,0"
    }

    /// Bật / tắt 2 chữ số thập phân (`.00`), bảo toàn tiền tố tiền tệ / hậu tố `%` / dấu phân tách hàng nghìn.
    static func toggleTwoDecimals(current: String?) -> String {
        guard let cur = current?.trimmingCharacters(in: .whitespacesAndNewlines), !cur.isEmpty else {
            return "#,0.00"
        }
        let isPct = cur.hasSuffix("%")
        let core = isPct ? String(cur.dropLast()) : cur
        if let dotIdx = core.firstIndex(of: ".") {
            let before = core[..<dotIdx]
            let rest = core[core.index(after: dotIdx)...]
            let digits = rest.prefix { $0 == "0" || $0 == "#" }
            let suffix = rest.dropFirst(digits.count)
            if digits.count == 2 {
                return String(before) + String(suffix) + (isPct ? "%" : "")
            } else {
                return String(before) + ".00" + String(suffix) + (isPct ? "%" : "")
            }
        }
        if core.contains("0") || core.contains("#") {
            return core + ".00" + (isPct ? "%" : "")
        }
        return "#,0.00"
    }

    /// Đọc số chữ số thập phân hiện tại từ chuỗi định dạng (`nil` nếu là Tự động / không chỉ rõ).
    static func currentDecimalPlaces(from formatString: String?) -> Int? {
        guard let cur = formatString?.trimmingCharacters(in: .whitespacesAndNewlines), !cur.isEmpty else {
            return nil
        }
        let isPct = cur.hasSuffix("%")
        let core = isPct ? String(cur.dropLast()) : cur
        guard let dotIdx = core.firstIndex(of: ".") else {
            if core.contains("0") || core.contains("#") { return 0 }
            return nil
        }
        let rest = core[core.index(after: dotIdx)...]
        let digits = rest.prefix { $0 == "0" || $0 == "#" }
        return digits.count
    }

    /// Đặt số chữ số thập phân cố định (`0...9`), hoặc `nil` để về Tự động (`formatString = nil`).
    static func setDecimalPlaces(_ count: Int?, current: String?) -> String? {
        guard let count else { return nil }
        let clamped = min(9, max(0, count))
        let frac = clamped == 0 ? "" : "." + String(repeating: "0", count: clamped)
        guard let cur = current?.trimmingCharacters(in: .whitespacesAndNewlines), !cur.isEmpty else {
            return "#,0" + frac
        }
        let isPct = cur.hasSuffix("%")
        let core = isPct ? String(cur.dropLast()) : cur
        if let dotIdx = core.firstIndex(of: ".") {
            let before = core[..<dotIdx]
            let rest = core[core.index(after: dotIdx)...]
            let digits = rest.prefix { $0 == "0" || $0 == "#" }
            let suffix = rest.dropFirst(digits.count)
            return String(before) + frac + String(suffix) + (isPct ? "%" : "")
        }
        if core.contains("0") || core.contains("#") {
            return core + frac + (isPct ? "%" : "")
        }
        return "#,0" + frac + (isPct ? "%" : "")
    }
}
