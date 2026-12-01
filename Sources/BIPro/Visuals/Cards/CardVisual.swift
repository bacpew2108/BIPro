import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

/// Nhãn tham chiếu & Mini Sparkline cho New Card Visual v2 (Phase O — O3-02).
struct CardReferenceLabelSpec: Equatable, Sendable {
    var title: String
    var valueText: String
    var deltaPercent: Double?
    var sparklinePoints: [Double]

    static func from(format: VisualFormat) -> CardReferenceLabelSpec? {
        let c = format.cardV2
        let hasText = (c.referenceLabelTitle?.isEmpty == false) || (c.referenceLabelValue?.isEmpty == false) || c.referenceDeltaPercent != nil
        guard hasText else { return nil }
        return CardReferenceLabelSpec(
            title: c.referenceLabelTitle ?? biN("So với mục tiêu", "vs Target"),
            valueText: c.referenceLabelValue ?? "",
            deltaPercent: c.referenceDeltaPercent,
            sparklinePoints: c.showSparkline == true ? [0.42, 0.58, 0.51, 0.72, 0.69, 0.88] : []
        )
    }
}

struct CardMiniSparklineView: View {
    let points: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let lo = points.min() ?? 0
            let hi = points.max() ?? 1
            let span = max(1e-6, hi - lo)
            Path { path in
                for (idx, val) in points.enumerated() {
                    let x = points.count > 1 ? geo.size.width * CGFloat(idx) / CGFloat(points.count - 1) : geo.size.width / 2
                    let y = geo.size.height * (1 - CGFloat((val - lo) / span))
                    if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 16)
    }
}

enum CardVisual {
    /// Văn bản hiển thị của card:
    /// - Giá trị BLANK hiện "(Trống)" như Power BI hiện "(Blank)";
    /// - Số đi qua `NumberDisplay.text` với đơn vị và độ chính xác từ `format.dataLabels`;
    /// - Chuỗi/khác giữ nguyên văn.
    static func text(for data: SingleValueData, format: VisualFormat) -> String {
        if case .blank = data.cell.value {
            return biN("(Trống)", "(Blank)")
        }
        return NumberDisplay.text(
            data.cell,
            units: format.dataLabels.displayUnits,
            precision: format.dataLabels.precision
        )
    }

    /// Màu chữ của giá trị theo thứ tự ưu tiên:
    /// 1. `DataCell.fontColor` (lấy từ measure);
    /// 2. `dataLabels.color` (giải qua theme);
    /// 3. `theme.foregroundColor`.
    static func valueColor(
        for data: SingleValueData,
        format: VisualFormat,
        theme: ReportTheme = .fallback
    ) -> Color {
        if let fontHex = data.cell.fontColor, let c = Color(hex: fontHex) {
            return c
        }
        if let cf = format.chartCF,
           let num = NumberDisplay.numericValue(data.cell.value),
           let cfColor = ChartConditionalColorResolver.color(for: num, min: num, max: num, spec: cf) {
            return cfColor
        }
        if let labelColor = theme.color(format.dataLabels.color) {
            return labelColor
        }
        return theme.foregroundColor
    }
}

struct CardVisualView: View {
    let data: SingleValueData
    let context: VisualRenderContext
    var animated: Bool = false

    init(data: SingleValueData, context: VisualRenderContext, animated: Bool = false) {
        self.data = data
        self.context = context
        self.animated = animated
    }

    var body: some View {
        let cards = [data] + data.extraCards
        if cards.count == 1 {
            singleCard(data, index: 0, showAccentBar: false)
        } else {
            // New Card Visual v2 (REA Desktop 2.160): lưới đa thẻ kèm thanh nhấn màu và nhãn tham chiếu
            let cols = cards.count <= 3 ? cards.count : Int(ceil(sqrt(Double(cards.count))))
            let gridItems = Array(repeating: GridItem(.flexible(), spacing: 8), count: max(1, cols))
            LazyVGrid(columns: gridItems, spacing: 8) {
                ForEach(Array(cards.enumerated()), id: \.offset) { idx, item in
                    singleCard(item, index: idx, showAccentBar: true)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.white)
                                .shadow(color: Color.black.opacity(0.05), radius: 2, y: 1)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                        )
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func singleCard(_ item: SingleValueData, index: Int, showAccentBar: Bool) -> some View {
        let valueStr = CardVisual.text(for: item, format: context.format)
        let valueColor = CardVisual.valueColor(for: item, format: context.format, theme: context.theme)
        let baseFontSize = ReportUnits.pixels(fromPoints: context.format.dataLabels.fontSize ?? (showAccentBar ? 20 : 27))
        let categoryFontSize = ReportUnits.pixels(fromPoints: context.format.categoryLabels.fontSize ?? (showAccentBar ? 11 : 12))
        let categoryColor = context.theme.color(context.format.categoryLabels.color) ?? Color(hex: "#6A7179") ?? .secondary
        let showCategory = context.format.categoryLabels.show ?? true

        return HStack(spacing: 8) {
            if showAccentBar {
                RoundedRectangle(cornerRadius: 2)
                    .fill(context.theme.dataColor(index))
                    .frame(width: 3.5)
                    .padding(.vertical, 2)
            }
            VStack(alignment: showAccentBar ? .leading : .center, spacing: 4) {
                Text(valueStr)
                    .font(.system(
                        size: baseFontSize,
                        weight: context.format.dataLabels.bold == true ? .bold : .medium
                    ))
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.2)
                    .modifier(AnimatedNumericTextModifier(enabled: animated, trigger: valueStr))

                if showCategory {
                    Text(item.measure.displayName)
                        .font(.system(size: categoryFontSize))
                        .foregroundStyle(categoryColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                }

                if let ref = CardReferenceLabelSpec.from(format: context.format) {
                    HStack(spacing: 6) {
                        Text(ref.title)
                            .font(.system(size: 10))
                            .foregroundStyle(DS.Palette.paperSecondaryLabel)
                            .lineLimit(1)
                        if !ref.valueText.isEmpty {
                            Text(ref.valueText)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(DS.Palette.paperLabel)
                                .lineLimit(1)
                        }
                        if let delta = ref.deltaPercent {
                            let positive = delta >= 0
                            Text(String(format: "%@%.1f%%", positive ? "+" : "", delta))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(positive ? DS.Palette.success : DS.Palette.danger)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill((positive ? DS.Palette.success : DS.Palette.danger).opacity(0.14)))
                        }
                    }
                    if !ref.sparklinePoints.isEmpty {
                        CardMiniSparklineView(points: ref.sparklinePoints, tint: context.theme.dataColor(index))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: showAccentBar ? .leading : .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

private struct AnimatedNumericTextModifier: ViewModifier {
    let enabled: Bool
    let trigger: String

    func body(content: Content) -> some View {
        if enabled {
            content
                .contentTransition(.numericText())
                .animation(.easeInOut(duration: 0.35), value: trigger)
        } else {
            content
        }
    }
}
