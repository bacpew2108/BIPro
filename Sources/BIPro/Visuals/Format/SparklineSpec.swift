// Phase L Đợt 5 (L5-01): Mô hình Sparkline, đọc/ghi PBIR (`objects.sparkline`) và mini chart cho Table/Matrix.
import Foundation
import PBIXKit
import SwiftUI

public enum SparklineChartType: String, Codable, CaseIterable, Hashable, Sendable {
    case line
    case column
}

public enum SparklineMarker: String, Codable, CaseIterable, Hashable, Sendable {
    case min
    case max
    case first
    case last
}

/// Cấu hình một sparkline gắn vào visual Table/Matrix (tối đa 5 sparkline/visual).
public struct SparklineSpec: Identifiable, Codable, Hashable, Sendable {
    public static let maxPerVisual = 5
    public static let pbirObjectName = "sparkline"
    public static let annotationName = "BIPro_Sparklines"

    public var id: String
    public var yTable: String
    public var yField: String
    public var yIsMeasure: Bool
    /// `sum`, `average`, `count`, `min`, `max`
    public var aggregation: String
    public var xTable: String
    public var xField: String
    public var chartType: SparklineChartType
    public var colorHex: String
    public var lineWidth: Double
    public var highlightPoints: [SparklineMarker]

    public init(
        id: String = UUID().uuidString.lowercased(),
        yTable: String,
        yField: String,
        yIsMeasure: Bool = false,
        aggregation: String = "sum",
        xTable: String,
        xField: String,
        chartType: SparklineChartType = .line,
        colorHex: String = "#118DFF",
        lineWidth: Double = 1.6,
        highlightPoints: [SparklineMarker] = [.min, .max]
    ) {
        self.id = id
        self.yTable = yTable
        self.yField = yField
        self.yIsMeasure = yIsMeasure
        self.aggregation = aggregation
        self.xTable = xTable
        self.xField = xField
        self.chartType = chartType
        self.colorHex = colorHex
        self.lineWidth = lineWidth
        self.highlightPoints = highlightPoints
    }

    public var displayTitle: String {
        "\(yField) by \(xField)"
    }

    /// Đọc danh sách sparkline từ `visual.annotations["BIPro_Sparklines"]` (chuẩn `visualContainer_2.15.0`), fallback `visual.objects.sparkline`.
    public static func loadAll(from visual: ReportVisual) -> [SparklineSpec] {
        if let raw = visual.annotations[annotationName],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([SparklineSpec].self, from: data) {
            return Array(decoded.prefix(maxPerVisual))
        }
        return loadAll(from: visual.objects)
    }

    /// Mã hoá danh sách sparkline sang JSON chuẩn cho `visual.annotations["BIPro_Sparklines"]`.
    public static func encodeAnnotationJSON(_ specs: [SparklineSpec]) -> String? {
        let clamped = Array(specs.prefix(maxPerVisual))
        guard !clamped.isEmpty,
              let data = try? JSONEncoder().encode(clamped),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }

    /// Đọc danh sách sparkline đã lưu trong `visual.objects.sparkline` (tương thích ngược).
    public static func loadAll(from objects: ObjectProperties) -> [SparklineSpec] {
        guard case .array(let entries)? = objects.json[pbirObjectName] else { return [] }
        var out: [SparklineSpec] = []
        for entry in entries {
            guard let props = entry["properties"],
                  let raw = props["spec"]?["expr"]?["Literal"]?["Value"]?.string else { continue }
            let unquoted = stripPBIRQuotes(raw)
            if let data = unquoted.data(using: .utf8),
               let spec = try? JSONDecoder().decode(SparklineSpec.self, from: data) {
                out.append(spec)
            }
        }
        return Array(out.prefix(maxPerVisual))
    }

    /// Mã hoá danh sách sparkline (giới hạn tối đa 5) sang chuỗi JSON mảng cho `PBIRVisualPatch` / `setRawObjectArray`.
    public static func encodePBIRArrayJSON(_ specs: [SparklineSpec]) -> String? {
        let clamped = Array(specs.prefix(maxPerVisual))
        guard !clamped.isEmpty else { return nil }
        let entries: [[String: Any]] = clamped.compactMap { spec in
            guard let data = try? JSONEncoder().encode(spec),
                  let json = String(data: data, encoding: .utf8) else { return nil }
            let escaped = json.replacingOccurrences(of: "'", with: "''")
            return [
                "properties": [
                    "spec": ["expr": ["Literal": ["Value": "'\(escaped)'"]]],
                ],
                "selector": ["id": spec.id],
            ]
        }
        guard !entries.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: entries, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }

    /// Trích chuỗi số từng hàng cho sparkline (lọc NaN/Inf thành `nil`).
    public static func sanitizedSeries(_ raw: [Double?]) -> [Double?] {
        raw.map { v in
            guard let v, v.isFinite else { return nil }
            return v
        }
    }

    private static func stripPBIRQuotes(_ raw: String) -> String {
        var s = raw
        if s.hasPrefix("'"), s.hasSuffix("'"), s.count >= 2 {
            s = String(s.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        return s
    }
}

/// Vẽ mini line/column sparkline trong ô bảng / ma trận.
struct SparklineMiniChartView: View {
    let values: [Double?]
    let spec: SparklineSpec

    var body: some View {
        let series = SparklineSpec.sanitizedSeries(values)
        let finite = series.compactMap { $0 }
        let tint = Color(hex: spec.colorHex) ?? DS.Palette.accentBrand
        Canvas { ctx, size in
            guard finite.count >= 1, size.width > 4, size.height > 4 else { return }
            let pad: CGFloat = 3
            let w = size.width - pad * 2
            let h = size.height - pad * 2
            let lo = finite.min() ?? 0
            let hi = finite.max() ?? lo
            let span = hi - lo

            func point(at idx: Int, val: Double) -> CGPoint {
                let x = series.count <= 1 ? pad + w * 0.5 : pad + w * CGFloat(idx) / CGFloat(series.count - 1)
                let norm = span > 1e-12 ? CGFloat((val - lo) / span) : 0.5
                let y = pad + h * (1 - norm)
                return CGPoint(x: x, y: y)
            }

            switch spec.chartType {
            case .line:
                var path = Path()
                var started = false
                for (i, val) in series.enumerated() {
                    guard let val else { started = false; continue }
                    let p = point(at: i, val: val)
                    if !started { path.move(to: p); started = true } else { path.addLine(to: p) }
                }
                ctx.stroke(path, with: .color(tint), lineWidth: max(1, CGFloat(spec.lineWidth)))

            case .column:
                let barW = max(2, w / CGFloat(max(1, series.count)) * 0.7)
                let baseY = pad + h
                for (i, val) in series.enumerated() {
                    guard let val else { continue }
                    let p = point(at: i, val: val)
                    let rect = CGRect(x: p.x - barW * 0.5, y: min(p.y, baseY - 1), width: barW, height: max(1, baseY - p.y))
                    ctx.fill(Path(rect), with: .color(tint))
                }
            }

            // Đánh dấu các điểm nổi bật (min, max, first, last)
            let indexed = series.enumerated().compactMap { i, v -> (Int, Double)? in v.map { (i, $0) } }
            var highlightIndices: Set<Int> = []
            if spec.highlightPoints.contains(.first), let f = indexed.first { highlightIndices.insert(f.0) }
            if spec.highlightPoints.contains(.last), let l = indexed.last { highlightIndices.insert(l.0) }
            if spec.highlightPoints.contains(.min), let m = indexed.min(by: { $0.1 < $1.1 }) { highlightIndices.insert(m.0) }
            if spec.highlightPoints.contains(.max), let m = indexed.max(by: { $0.1 < $1.1 }) { highlightIndices.insert(m.0) }
            for idx in highlightIndices {
                guard let v = series[idx] else { continue }
                let p = point(at: idx, val: v)
                let dot = CGRect(x: p.x - 2.3, y: p.y - 2.3, width: 4.6, height: 4.6)
                ctx.fill(Path(ellipseIn: dot), with: .color(DS.Palette.danger))
            }
        }
        .frame(width: 84, height: 22)
    }
}
