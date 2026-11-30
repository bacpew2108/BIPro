// Phase L Đợt 5 (L5-05): Bộ phân tích thống kê Key Influencers thuần Swift (100% ngoại tuyến).
import Foundation

public enum KeyInfluencerDirection: String, Codable, CaseIterable, Hashable, Sendable {
    case increase
    case decrease
}

public struct KeyInfluencerSegment: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let average: Double
    public let sampleCount: Int
    public let isHighlighted: Bool

    public init(id: String, label: String, average: Double, sampleCount: Int, isHighlighted: Bool) {
        self.id = id
        self.label = label
        self.average = average
        self.sampleCount = sampleCount
        self.isHighlighted = isHighlighted
    }
}

public struct KeyInfluencerFactor: Identifiable, Hashable, Sendable {
    public let id: String
    public let column: String
    public let conditionValue: String
    public let conditionLabel: String
    public let averageWhenTrue: Double
    public let overallAverage: Double
    public let impactDelta: Double
    public let impactRatio: Double
    public let sampleCount: Int
    public let segments: [KeyInfluencerSegment]

    public init(
        id: String,
        column: String,
        conditionValue: String,
        conditionLabel: String,
        averageWhenTrue: Double,
        overallAverage: Double,
        impactDelta: Double,
        impactRatio: Double,
        sampleCount: Int,
        segments: [KeyInfluencerSegment]
    ) {
        self.id = id
        self.column = column
        self.conditionValue = conditionValue
        self.conditionLabel = conditionLabel
        self.averageWhenTrue = averageWhenTrue
        self.overallAverage = overallAverage
        self.impactDelta = impactDelta
        self.impactRatio = impactRatio
        self.sampleCount = sampleCount
        self.segments = segments
    }
}

public struct KeyInfluencerResult: Hashable, Sendable {
    public let targetDescription: String
    public let direction: KeyInfluencerDirection
    public let overallAverage: Double
    public let totalSamples: Int
    public let influencers: [KeyInfluencerFactor]

    public init(
        targetDescription: String,
        direction: KeyInfluencerDirection,
        overallAverage: Double,
        totalSamples: Int,
        influencers: [KeyInfluencerFactor]
    ) {
        self.targetDescription = targetDescription
        self.direction = direction
        self.overallAverage = overallAverage
        self.totalSamples = totalSamples
        self.influencers = influencers
    }
}

/// Bộ phân tích thống kê tác động yếu tố (`KeyInfluencerAnalyzer`, không dùng ML đám mây).
public enum KeyInfluencerAnalyzer {
    public struct Observation: Hashable, Sendable {
        public var target: Double
        public var features: [String: String]

        public init(target: Double, features: [String: String]) {
            self.target = target
            self.features = features
        }
    }

    public static func analyze(
        observations: [Observation],
        explainColumns: [String],
        direction: KeyInfluencerDirection = .increase,
        targetDescription: String = "Target"
    ) -> KeyInfluencerResult {
        let valid = observations.filter { $0.target.isFinite }
        guard !valid.isEmpty else {
            return KeyInfluencerResult(targetDescription: targetDescription, direction: direction, overallAverage: 0, totalSamples: 0, influencers: [])
        }
        let overall = valid.map(\.target).reduce(0, +) / Double(valid.count)
        let minSupport = valid.count >= 10 ? 2 : 1

        var factors: [KeyInfluencerFactor] = []
        for col in explainColumns {
            var buckets: [String: (sum: Double, count: Int)] = [:]
            for obs in valid {
                let raw = obs.features[col]?.trimmingCharacters(in: .whitespacesAndNewlines)
                let label = (raw == nil || raw!.isEmpty) ? "(Blank)" : raw!
                var entry = buckets[label] ?? (0, 0)
                entry.sum += obs.target
                entry.count += 1
                buckets[label] = entry
            }
            // Cần ít nhất 2 giá trị phân biệt trong cột giải thích mới tạo được so sánh có ý nghĩa.
            guard buckets.count >= 2 else { continue }

            for (value, stats) in buckets where stats.count >= minSupport {
                let avg = stats.sum / Double(stats.count)
                let delta = avg - overall
                if direction == .increase && delta <= 1e-9 { continue }
                if direction == .decrease && delta >= -1e-9 { continue }

                let ratio = abs(overall) > 1e-12 ? (avg / overall) : 1.0
                var segments: [KeyInfluencerSegment] = []
                for (k, st) in buckets {
                    segments.append(KeyInfluencerSegment(
                        id: "\(col)::\(k)",
                        label: k,
                        average: st.sum / Double(st.count),
                        sampleCount: st.count,
                        isHighlighted: k == value
                    ))
                }
                segments.sort { lhs, rhs in
                    if lhs.average != rhs.average { return lhs.average > rhs.average }
                    return lhs.label < rhs.label
                }

                factors.append(KeyInfluencerFactor(
                    id: "\(col)=\(value)",
                    column: col,
                    conditionValue: value,
                    conditionLabel: "\(col) is \(value)",
                    averageWhenTrue: avg,
                    overallAverage: overall,
                    impactDelta: delta,
                    impactRatio: ratio,
                    sampleCount: stats.count,
                    segments: segments
                ))
            }
        }

        if direction == .increase {
            factors.sort { lhs, rhs in
                if abs(lhs.impactDelta - rhs.impactDelta) > 1e-9 { return lhs.impactDelta > rhs.impactDelta }
                return lhs.sampleCount > rhs.sampleCount
            }
        } else {
            factors.sort { lhs, rhs in
                if abs(lhs.impactDelta - rhs.impactDelta) > 1e-9 { return lhs.impactDelta < rhs.impactDelta }
                return lhs.sampleCount > rhs.sampleCount
            }
        }

        return KeyInfluencerResult(
            targetDescription: targetDescription,
            direction: direction,
            overallAverage: overall,
            totalSamples: valid.count,
            influencers: Array(factors.prefix(12))
        )
    }
}
