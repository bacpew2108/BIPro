// Phase L Đợt 5 (L5-05): Visual Key Influencers (biểu đồ bong bóng ảnh hưởng + cột phân khúc).
import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

struct KeyInfluencersVisualView: View {
    let workspace: Workspace
    let page: ReportPage
    let visual: ReportVisual
    let interaction: ReportInteraction

    @State private var direction: KeyInfluencerDirection = .increase
    @State private var observations: [KeyInfluencerAnalyzer.Observation] = []
    @State private var selectedFactorID: String?
    @State private var isLoading = false

    private var analyzeField: ReportField? {
        visual.fields.first(where: { $0.role == "Target" || $0.role == "Analyze" })
            ?? visual.fields.first(where: { $0.kind == .measure })
            ?? visual.fields.first
    }

    private var explainFields: [ReportField] {
        let explicit = visual.fields.filter { $0.role == "ExplainBy" }
        if !explicit.isEmpty { return explicit }
        return visual.fields.filter { $0.queryRef != analyzeField?.queryRef }
    }

    private var result: KeyInfluencerResult {
        KeyInfluencerAnalyzer.analyze(
            observations: observations,
            explainColumns: explainFields.map { $0.displayName ?? $0.property },
            direction: direction,
            targetDescription: analyzeField?.displayName ?? analyzeField?.property ?? "Value"
        )
    }

    private var selectedFactor: KeyInfluencerFactor? {
        result.influencers.first(where: { $0.id == selectedFactorID }) ?? result.influencers.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if analyzeField == nil || explainFields.isEmpty {
                emptyPrompt
            } else {
                HStack(spacing: 8) {
                    Text(bi("Yếu tố khiến \(result.targetDescription)", "What influences \(result.targetDescription) to"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(DS.Palette.paperLabel)
                    Picker("", selection: $direction) {
                        Text(bi("Tăng", "Increase")).tag(KeyInfluencerDirection.increase)
                        Text(bi("Giảm", "Decrease")).tag(KeyInfluencerDirection.decrease)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 150)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)

                if isLoading {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if result.influencers.isEmpty {
                    Text(bi("Không tìm thấy yếu tố ảnh hưởng đáng kể cho hướng đã chọn.", "No significant influencers found for the selected direction."))
                        .font(.system(size: 11.5))
                        .foregroundStyle(DS.Palette.paperSecondaryLabel)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        // Trái: danh sách bong bóng ảnh hưởng
                        ScrollView {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(result.influencers) { factor in
                                    let active = selectedFactor?.id == factor.id
                                    Button {
                                        selectedFactorID = factor.id
                                    } label: {
                                        HStack(spacing: 8) {
                                            Circle()
                                                .fill(active ? workspace.theme.dataColor(0) : workspace.theme.dataColor(0).opacity(0.65))
                                                .frame(width: 34, height: 34)
                                                .overlay(
                                                    Text(deltaBadge(factor.impactDelta))
                                                        .font(.system(size: 9.5, weight: .bold))
                                                        .foregroundStyle(.white)
                                                        .lineLimit(1)
                                                )
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(factor.conditionLabel)
                                                    .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                                                    .foregroundStyle(DS.Palette.paperLabel)
                                                    .lineLimit(1)
                                                Text(bi("Trung bình \(NumberDisplay.text(DataCell(.double(factor.averageWhenTrue)))) (\(factor.sampleCount) mẫu)", "Avg \(NumberDisplay.text(DataCell(.double(factor.averageWhenTrue)))) (\(factor.sampleCount) samples)"))
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(DS.Palette.paperSecondaryLabel)
                                            }
                                            Spacer()
                                        }
                                        .padding(6)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(active ? workspace.theme.dataColor(0).opacity(0.1) : Color.clear))
                                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(active ? workspace.theme.dataColor(0) : DS.Palette.paperBorder, lineWidth: 0.7))
                                    }
                                    .buttonStyle(.plain).biHover()
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)

                        Divider()

                        // Phải: biểu đồ cột phân khúc so với trung bình tổng thể
                        if let factor = selectedFactor {
                            segmentChart(for: factor)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding([.horizontal, .bottom], 10)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
        .task(id: "\(visual.id)-\(visual.fields.count)-\(interaction.modelVersion)") {
            await loadObservations()
        }
    }

    private var emptyPrompt: some View {
        VStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 22))
                .foregroundStyle(DS.Palette.accentBrand)
            Text(bi("Nhân tố chính (Key influencers)", "Key influencers"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.Palette.paperLabel)
            Text(bi("Thêm chỉ số vào ô Analyze và các cột giải thích vào ô Explain by.", "Add a metric to Analyze and explanatory columns to Explain by."))
                .font(.system(size: 11))
                .foregroundStyle(DS.Palette.paperSecondaryLabel)
                .multilineTextAlignment(.center)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func segmentChart(for factor: KeyInfluencerFactor) -> some View {
        let maxVal = max(1e-9, factor.segments.map { abs($0.average) }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 6) {
            Text(factor.conditionLabel)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(DS.Palette.paperLabel)
            Text(bi("Trung bình chung: \(NumberDisplay.text(DataCell(.double(factor.overallAverage))))", "Overall average: \(NumberDisplay.text(DataCell(.double(factor.overallAverage))))"))
                .font(.system(size: 10.5))
                .foregroundStyle(DS.Palette.paperSecondaryLabel)
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(factor.segments.prefix(8)) { seg in
                        HStack(spacing: 6) {
                            Text(seg.label)
                                .font(.system(size: 10.5, weight: seg.isHighlighted ? .semibold : .regular))
                                .foregroundStyle(DS.Palette.paperLabel)
                                .frame(width: 72, alignment: .trailing)
                                .lineLimit(1)
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(seg.isHighlighted ? workspace.theme.dataColor(0) : Color(hex: "#CBD5E1") ?? .gray)
                                    .frame(width: max(4, geo.size.width * CGFloat(abs(seg.average) / maxVal)))
                            }
                            .frame(height: 14)
                            Text(NumberDisplay.text(DataCell(.double(seg.average))))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(DS.Palette.paperSecondaryLabel)
                                .frame(width: 48, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private func deltaBadge(_ delta: Double) -> String {
        let sign = delta >= 0 ? "+" : ""
        if abs(delta) >= 1000 {
            return "\(sign)\(String(format: "%.1fK", delta / 1000))"
        }
        return "\(sign)\(String(format: "%.1f", delta))"
    }

    private func loadObservations() async {
        guard let analyze = analyzeField, !explainFields.isEmpty else { return }
        isLoading = true
        let explains = explainFields
        let ws = workspace
        let loaded: [KeyInfluencerAnalyzer.Observation] = await Task.detached {
            guard let engine = try? ws.daxEngine() else { return [] }
            let valExpr = analyze.kind == .measure
                ? "[\(analyze.property)]"
                : "AVERAGE('\(analyze.entity)'[\(analyze.property)])"
            let dimArgs = explains.map { "'\($0.entity)'[\($0.property)]" }.joined(separator: ", ")
            let query = "EVALUATE TOPN(500, SUMMARIZECOLUMNS(\(dimArgs), \"__V\", \(valExpr)))"
            guard let res = try? await engine.execute(query), let table = res.tables.first else { return [] }
            var out: [KeyInfluencerAnalyzer.Observation] = []
            for r in table.rows where r.count == explains.count + 1 {
                guard let v = NumberDisplay.numericValue(r[explains.count]) else { continue }
                var feats: [String: String] = [:]
                for (i, f) in explains.enumerated() {
                    let key = f.displayName ?? f.property
                    switch r[i] {
                    case .string(let s): feats[key] = s
                    case .integer(let n): feats[key] = String(n)
                    case .double(let d): feats[key] = String(format: "%.4g", d)
                    case .boolean(let b): feats[key] = b ? "True" : "False"
                    default: feats[key] = "(Blank)"
                    }
                }
                out.append(.init(target: v, features: feats))
            }
            return out
        }.value
        await MainActor.run {
            observations = loaded
            isLoading = false
        }
    }
}
