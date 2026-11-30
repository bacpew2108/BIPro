import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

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
