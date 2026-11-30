// Phase L Đợt 5 (L5-07): Bộ phát hiện ngoại lai (Find anomalies) thuần Swift cho biểu đồ đường.
import Foundation
import PBIXKit

public struct AnomalyDetectionConfig: Codable, Hashable, Sendable {
    public static let pbirObjectName = "anomalies"
    public static let annotationName = "BIPro_Anomalies"

    public var isEnabled: Bool
    /// Độ nhạy `0...100` (mặc định `70`). Càng cao dải kỳ vọng càng hẹp, bắt nhiều điểm ngoại lai hơn.
    public var sensitivity: Double
    public var explainBy: [String]

    public init(isEnabled: Bool = false, sensitivity: Double = 70, explainBy: [String] = []) {
        self.isEnabled = isEnabled
        self.sensitivity = min(100, max(0, sensitivity))
        self.explainBy = explainBy
    }

    /// Đọc cấu hình Find anomalies từ `visual.annotations["BIPro_Anomalies"]` (chuẩn `visualContainer_2.15.0`), fallback `visual.objects.anomalies`.
    public static func load(from visual: ReportVisual) -> AnomalyDetectionConfig {
        if let raw = visual.annotations[annotationName],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(AnomalyDetectionConfig.self, from: data) {
            return decoded
        }
        return load(from: visual.objects)
    }

    /// Mã hoá cấu hình Find anomalies sang JSON chuẩn cho `visual.annotations["BIPro_Anomalies"]`.
    public static func encodeAnnotationJSON(_ config: AnomalyDetectionConfig) -> String? {
        guard config.isEnabled,
              let data = try? JSONEncoder().encode(config),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }

    public static func load(from objects: ObjectProperties) -> AnomalyDetectionConfig {
        guard case .array(let entries)? = objects.json[pbirObjectName],
              let props = entries.first?["properties"] else {
            return AnomalyDetectionConfig()
        }
        let show = ReportLiteral(expression: props["show"]?["expr"])?.bool ?? false
        let sens = ReportLiteral(expression: props["sensitivity"]?["expr"])?.number ?? 70
        return AnomalyDetectionConfig(isEnabled: show, sensitivity: sens)
    }

    public static func encodePBIRArrayJSON(_ config: AnomalyDetectionConfig) -> String? {
        guard config.isEnabled else { return nil }
        let s = Int(min(100, max(0, config.sensitivity)).rounded())
        return #"[{"properties":{"show":{"expr":{"Literal":{"Value":"true"}}},"sensitivity":{"expr":{"Literal":{"Value":"\#(s)D"}}}}}]"#
    }
}

public struct AnomalyExplanation: Hashable, Sendable {
    public let label: String
    public let detail: String
    public let strength: Double

    public init(label: String, detail: String, strength: Double) {
        self.label = label
        self.detail = detail
        self.strength = strength
    }
}

public struct AnomalyPoint: Identifiable, Hashable, Sendable {
    public var id: Int { index }
    public let index: Int
    public let actual: Double
    public let expected: Double
    public let lowerBound: Double
    public let upperBound: Double
    public let isAnomaly: Bool
    public let explanations: [AnomalyExplanation]

    public init(
        index: Int,
        actual: Double,
        expected: Double,
        lowerBound: Double,
        upperBound: Double,
        isAnomaly: Bool,
        explanations: [AnomalyExplanation] = []
    ) {
        self.index = index
        self.actual = actual
        self.expected = expected
        self.lowerBound = lowerBound
        self.upperBound = upperBound
        self.isAnomaly = isAnomaly
        self.explanations = explanations
    }
}

/// Phát hiện điểm bất thường trên chuỗi số (thuần Swift, an toàn với chuỗi ngắn `< 4` điểm và chuỗi phẳng `std == 0`).
public enum AnomalyDetector {
    public static func detect(values: [Double], sensitivity: Double = 70) -> [AnomalyPoint] {
        guard !values.isEmpty else { return [] }
        let safeValues = values.map { $0.isFinite ? $0 : 0 }
        let clampedSens = min(100.0, max(0.0, sensitivity))

        // Chuỗi ngắn (< 4 điểm): không đủ ngữ cảnh để kết luận ngoại lai.
        guard safeValues.count >= 4 else {
            return safeValues.enumerated().map { idx, v in
                AnomalyPoint(index: idx, actual: v, expected: v, lowerBound: v, upperBound: v, isAnomaly: false)
            }
        }

        // Tính đường cơ sở cục bộ (trung vị cửa sổ lân cận không gồm chính điểm đó) để điểm ngoại lai không tự kéo baseline.
        let n = safeValues.count
        let halfWin = max(1, min(3, n / 4))
        var expectedValues = [Double](repeating: 0, count: n)
        var residuals = [Double](repeating: 0, count: n)

        for i in 0..<n {
            let lo = max(0, i - halfWin)
            let hi = min(n - 1, i + halfWin)
            var neighbors: [Double] = []
            neighbors.reserveCapacity(hi - lo)
            for j in lo...hi where j != i {
                neighbors.append(safeValues[j])
            }
            let base = median(neighbors.isEmpty ? [safeValues[i]] : neighbors)
            expectedValues[i] = base
            residuals[i] = safeValues[i] - base
        }

        let absResiduals = residuals.map(abs)
        let mad = median(absResiduals)
        let robustSigma = 1.4826 * mad
        let meanRes = residuals.reduce(0, +) / Double(n)
        let variance = residuals.reduce(0) { $0 + ($1 - meanRes) * ($1 - meanRes) } / Double(n)
        let stdSigma = sqrt(max(0, variance))
        // Dùng MAD làm nền chính (kháng outlier mạnh); fallback nhẹ sang std chỉ khi MAD == 0 nhưng chuỗi không phẳng.
        let sigma: Double
        if robustSigma > 1e-12 {
            sigma = robustSigma
        } else if stdSigma > 1e-12 {
            sigma = stdSigma * 0.5
        } else {
            sigma = 0
        }

        // Chuỗi phẳng hoàn toàn (sigma == 0): không có ngoại lai, không chia 0, không NaN/Inf.
        guard sigma > 1e-12 else {
            return safeValues.enumerated().map { idx, v in
                let exp = expectedValues[idx]
                return AnomalyPoint(index: idx, actual: v, expected: exp, lowerBound: exp, upperBound: exp, isAnomaly: false)
            }
        }

        // Ánh xạ sensitivity (0..100) -> hệ số ngưỡng k: sens=100 => k=1.0 (nhạy nhất), sens=70 => k=2.05, sens=0 => k=4.5.
        let k = 4.5 - (clampedSens / 100.0) * 3.5

        return safeValues.enumerated().map { idx, actual in
            let exp = expectedValues[idx]
            let margin = k * sigma
            let lower = exp - margin
            let upper = exp + margin
            let isAnom = actual < lower || actual > upper
            var explanations: [AnomalyExplanation] = []
            if isAnom {
                let diff = actual - exp
                let pct = abs(exp) > 1e-9 ? abs(diff / exp) * 100.0 : 0
                let dirLabel = diff > 0
                    ? biN("Cao bất thường", "Unexpectedly high")
                    : biN("Thấp bất thường", "Unexpectedly low")
                let detail = diff > 0
                    ? biN("Vượt ngưỡng trên kỳ vọng (\(String(format: "%.2f", upper))) khoảng \(String(format: "%.1f%%", pct))", "Above expected upper bound (\(String(format: "%.2f", upper))) by \(String(format: "%.1f%%", pct))")
                    : biN("Dưới ngưỡng dưới kỳ vọng (\(String(format: "%.2f", lower))) khoảng \(String(format: "%.1f%%", pct))", "Below expected lower bound (\(String(format: "%.2f", lower))) by \(String(format: "%.1f%%", pct))")
                let strength = min(1.0, abs(diff) / max(1e-9, margin * 2.0))
                explanations.append(AnomalyExplanation(label: dirLabel, detail: detail, strength: strength))
            }
            return AnomalyPoint(
                index: idx,
                actual: actual,
                expected: exp,
                lowerBound: lower,
                upperBound: upper,
                isAnomaly: isAnom,
                explanations: explanations
            )
        }
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[mid] }
        return (sorted[mid - 1] + sorted[mid]) * 0.5
    }
}
