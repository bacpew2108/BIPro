import Foundation
import PBIXKit
import SwiftUI

/// Chế độ định dạng màu có điều kiện cho biểu đồ cột/thanh, Card và KPI (Phase N).
enum ChartCFMode: String, Codable, Hashable, Sendable, CaseIterable {
    case gradient
    case rules
    case fieldValue
}

enum ChartCFRuleOp: String, Codable, Hashable, Sendable, CaseIterable {
    case lessThan = "<"
    case lessOrEqual = "<="
    case greaterThan = ">"
    case greaterOrEqual = ">="
    case equal = "=="

    func matches(_ lhs: Double, _ rhs: Double) -> Bool {
        switch self {
        case .lessThan: lhs < rhs
        case .lessOrEqual: lhs <= rhs
        case .greaterThan: lhs > rhs
        case .greaterOrEqual: lhs >= rhs
        case .equal: abs(lhs - rhs) < 1e-9
        }
    }

    init(ruleComparisonOp: RuleComparisonOp) {
        switch ruleComparisonOp {
        case .equal: self = .equal
        case .greaterThan: self = .greaterThan
        case .greaterOrEqual: self = .greaterOrEqual
        case .lessThan: self = .lessThan
        case .lessOrEqual: self = .lessOrEqual
        }
    }

    var ruleComparisonOp: RuleComparisonOp {
        switch self {
        case .equal: .equal
        case .greaterThan: .greaterThan
        case .greaterOrEqual: .greaterOrEqual
        case .lessThan: .lessThan
        case .lessOrEqual: .lessOrEqual
        }
    }
}

struct ChartCFRule: Codable, Hashable, Sendable {
    var op: ChartCFRuleOp
    var threshold: Double
    var colorHex: String

    init(op: ChartCFRuleOp, threshold: Double, colorHex: String) {
        self.op = op
        self.threshold = threshold
        self.colorHex = colorHex
    }
}

/// Đặc tả định dạng màu có điều kiện lưu trong `visual.annotations["BIPro_ChartCF"]` (chuẩn `visualContainer_2.15.0`).
struct ChartCFSpec: Codable, Hashable, Sendable {
    static let annotationName = "BIPro_ChartCF"

    var mode: ChartCFMode
    var targetFieldQueryRef: String?
    var minHex: String
    var midHex: String?
    var maxHex: String
    var useMidColor: Bool
    var rules: [ChartCFRule]
    var fieldMeasureRef: String?
    var fieldColorHex: String?

    init(
        mode: ChartCFMode,
        targetFieldQueryRef: String? = nil,
        minHex: String = "#FFF5F0",
        midHex: String? = "#FC9272",
        maxHex: String = "#CB181D",
        useMidColor: Bool = false,
        rules: [ChartCFRule] = [],
        fieldMeasureRef: String? = nil,
        fieldColorHex: String? = nil
    ) {
        self.mode = mode
        self.targetFieldQueryRef = targetFieldQueryRef
        self.minHex = minHex
        self.midHex = midHex
        self.maxHex = maxHex
        self.useMidColor = useMidColor
        self.rules = rules
        self.fieldMeasureRef = fieldMeasureRef
        self.fieldColorHex = fieldColorHex
    }

    func encodedJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func load(from visual: ReportVisual) -> ChartCFSpec? {
        guard let raw = visual.annotations[annotationName],
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(ChartCFSpec.self, from: data) else {
            return nil
        }
        return decoded
    }
}

/// Bộ tính màu có điều kiện thuần sRGB cho biểu đồ cột/thanh, Card và KPI (Phase N).
enum ChartConditionalColorResolver {
    static let supportedVisualTypes: Set<String> = [
        "barChart", "stackedBarChart", "clusteredBarChart", "hundredPercentStackedBarChart",
        "columnChart", "stackedColumnChart", "clusteredColumnChart", "hundredPercentStackedColumnChart",
        "card", "cardVisual", "kpi",
    ]

    static func supportsChartCF(visualType: String) -> Bool {
        supportedVisualTypes.contains(visualType)
    }

    /// Trả về mã hex `#RRGGBB` theo giá trị và dải `[min, max]`, hoặc `nil` nếu không có quy tắc nào khớp.
    static func hexColor(for value: Double, min: Double, max: Double, spec: ChartCFSpec) -> String? {
        guard value.isFinite else { return nil }
        switch spec.mode {
        case .gradient:
            guard let loRGB = parseHex(spec.minHex), let hiRGB = parseHex(spec.maxHex) else { return nil }
            let t: Double
            if !min.isFinite || !max.isFinite || abs(max - min) < 1e-12 {
                t = 0.5
            } else {
                t = Swift.max(0.0, Swift.min(1.0, (value - min) / (max - min)))
            }
            if spec.useMidColor, let midHex = spec.midHex, let midRGB = parseHex(midHex) {
                if t <= 0.5 {
                    return formatHex(lerp(loRGB, midRGB, t: t * 2.0))
                } else {
                    return formatHex(lerp(midRGB, hiRGB, t: (t - 0.5) * 2.0))
                }
            }
            return formatHex(lerp(loRGB, hiRGB, t: t))

        case .rules:
            for rule in spec.rules where rule.op.matches(value, rule.threshold) {
                if parseHex(rule.colorHex) != nil {
                    return normalizeHex(rule.colorHex)
                }
            }
            return nil

        case .fieldValue:
            if let hex = spec.fieldColorHex, parseHex(hex) != nil {
                return normalizeHex(hex)
            }
            return nil
        }
    }

    static func color(for value: Double, min: Double, max: Double, spec: ChartCFSpec) -> Color? {
        guard let hex = hexColor(for: value, min: min, max: max, spec: spec) else { return nil }
        return Color(hex: hex)
    }

    // MARK: - sRGB Interpolation Helpers

    private struct RGB {
        var r: Double
        var g: Double
        var b: Double
    }

    private static func parseHex(_ raw: String) -> RGB? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let n = UInt32(s, radix: 16) else { return nil }
        return RGB(
            r: Double((n >> 16) & 0xFF) / 255.0,
            g: Double((n >> 8) & 0xFF) / 255.0,
            b: Double(n & 0xFF) / 255.0
        )
    }

    private static func normalizeHex(_ raw: String) -> String {
        guard let rgb = parseHex(raw) else { return raw }
        return formatHex(rgb)
    }

    private static func lerp(_ a: RGB, _ b: RGB, t: Double) -> RGB {
        let clamped = Swift.max(0.0, Swift.min(1.0, t))
        return RGB(
            r: a.r + (b.r - a.r) * clamped,
            g: a.g + (b.g - a.g) * clamped,
            b: a.b + (b.b - a.b) * clamped
        )
    }

    private static func formatHex(_ rgb: RGB) -> String {
        let r = Int((Swift.max(0, Swift.min(1, rgb.r)) * 255.0).rounded())
        let g = Int((Swift.max(0, Swift.min(1, rgb.g)) * 255.0).rounded())
        let b = Int((Swift.max(0, Swift.min(1, rgb.b)) * 255.0).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
