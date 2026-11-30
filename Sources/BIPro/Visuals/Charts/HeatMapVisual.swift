import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

/// Ô giá trị của biểu đồ nhiệt ma trận (`heatMap` — REA Power BI Desktop 2.160.1151.0).
struct HeatMapCell: Identifiable, Sendable {
    let id: String
    let rowIndex: Int
    let colIndex: Int
    let pointID: DataPointID
    let rowLabel: String
    let colLabel: String
    let value: Double?
    let formattedValue: String
    let tooltips: [TooltipRow]
}

struct HeatMapLayout: Sendable {
    let rowLabels: [String]
    let colLabels: [String]
    let cells: [[HeatMapCell]]
    let minValue: Double
    let maxValue: Double

    init(data: CategoricalData) {
        let yIndices = data.measureIndices(role: "Y")
        let targetMeasures = yIndices.isEmpty ? Array(data.measures.indices) : yIndices
        let hasSeries = data.seriesField != nil && !data.series.isEmpty

        let rLabels: [String] = data.categories.map { cat in
            cat.values.enumerated().map { data.categoryLevels.text($1, at: $0) }.joined(separator: " ")
        }
        let cLabels: [String]
        if hasSeries {
            cLabels = data.series.map { data.seriesField?.text($0) ?? $0.asText() }
        } else {
            cLabels = targetMeasures.map { data.measures[$0].displayName }
        }

        var lo = Double.infinity
        var hi = -Double.infinity
        var matrix: [[HeatMapCell]] = []

        for (rIdx, cat) in data.categories.enumerated() {
            var rowCells: [HeatMapCell] = []
            for cIdx in cLabels.indices {
                let mIdx = hasSeries ? (targetMeasures.first ?? 0) : targetMeasures[cIdx]
                let sIdx = hasSeries ? cIdx : 0
                let cell = data.cell(measure: mIdx, series: sIdx, category: rIdx)
                let num = NumberDisplay.numericValue(cell.value)
                if let v = num {
                    lo = min(lo, v)
                    hi = max(hi, v)
                }

                var ptDict: [String: Value] = [:]
                for (lIdx, lvl) in data.categoryLevels.enumerated() where lIdx < cat.values.count {
                    ptDict[lvl.queryRef] = cat.values[lIdx]
                }
                if hasSeries, let sf = data.seriesField, sIdx < data.series.count {
                    ptDict[sf.queryRef] = data.series[sIdx]
                }

                let text = cell.value == .blank ? "" : NumberDisplay.plain(cell)
                let tips = [
                    TooltipRow(name: data.categoryLevels.first?.displayName ?? biN("Hàng", "Row"), value: rLabels[rIdx]),
                    TooltipRow(name: data.seriesField?.displayName ?? biN("Cột", "Column"), value: cLabels[cIdx]),
                    TooltipRow(name: mIdx < data.measures.count ? data.measures[mIdx].displayName : biN("Giá trị", "Value"), value: text.isEmpty ? "(Blank)" : text),
                ]
                rowCells.append(HeatMapCell(
                    id: "\(rIdx)-\(cIdx)",
                    rowIndex: rIdx,
                    colIndex: cIdx,
                    pointID: DataPointID(ptDict),
                    rowLabel: rLabels[rIdx],
                    colLabel: cLabels[cIdx],
                    value: num,
                    formattedValue: text,
                    tooltips: tips
                ))
            }
            matrix.append(rowCells)
        }

        self.rowLabels = rLabels
        self.colLabels = cLabels
        self.cells = matrix
        self.minValue = lo.isFinite ? lo : 0
        self.maxValue = hi.isFinite ? hi : 1
    }

    /// Tính độ sáng sRGB để chọn màu chữ trắng/đen có độ tương phản cao trên ô nhiệt.
    static func prefersLightText(forHex hex: String) -> Bool {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let n = UInt32(s, radix: 16) else { return false }
        let r = Double((n >> 16) & 0xFF) / 255.0
        let g = Double((n >> 8) & 0xFF) / 255.0
        let b = Double(n & 0xFF) / 255.0
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance < 0.52
    }
}

/// Biểu đồ nhiệt ma trận 2 chiều (`heatMap`) có thang màu liên tục, nhãn tương phản, lọc chéo và tooltip.
struct HeatMapVisualView: View {
    let data: CategoricalData
    let context: VisualRenderContext
    var interactive: Bool = true

    @State private var hovered: HeatMapCell?
    @State private var hoverLoc: CGPoint = .zero

    private var colorSpec: ChartCFSpec {
        if let cf = context.format.chartCF { return cf }
        let accentHex = context.theme.dataColors.first ?? "#118DFF"
        return ChartCFSpec(mode: .gradient, minHex: "#EDF5FC", maxHex: accentHex, useMidColor: false)
    }

    var body: some View {
        let layout = HeatMapLayout(data: data)
        if layout.rowLabels.isEmpty || layout.colLabels.isEmpty {
            ZStack {
                Color.white
                Text(bi("Thêm Hàng (Category), Cột (Series) và Giá trị (Y) để vẽ Bản đồ nhiệt.",
                        "Add Rows (Category), Columns (Series), and Values (Y) to draw the Heat map."))
                    .font(.system(size: 12))
                    .foregroundStyle(DS.Palette.paperTertiaryLabel)
                    .multilineTextAlignment(.center)
                    .padding(16)
            }
        } else {
            let showLabels = context.format.dataLabels.show ?? true
            let spec = colorSpec
            GeometryReader { geo in
                let rowHeaderW = min(max(86, geo.size.width * 0.22), 160)
                let colCount = max(1, layout.colLabels.count)
                let cellW = max(56, (geo.size.width - rowHeaderW - 8) / CGFloat(colCount))
                let cellH: CGFloat = max(26, min(42, (geo.size.height - 34) / CGFloat(max(1, layout.rowLabels.count))))

                ZStack(alignment: .topLeading) {
                    ScrollView([.horizontal, .vertical], showsIndicators: interactive) {
                        VStack(alignment: .leading, spacing: 2) {
                            // Hàng tiêu đề cột
                            HStack(spacing: 2) {
                                Color.clear.frame(width: rowHeaderW, height: 24)
                                ForEach(Array(layout.colLabels.enumerated()), id: \.offset) { _, col in
                                    Text(col)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(Color(hex: "#323130") ?? .primary)
                                        .lineLimit(1)
                                        .frame(width: cellW, height: 24)
                                }
                            }

                            // Các hàng dữ liệu
                            ForEach(Array(layout.cells.enumerated()), id: \.offset) { rIdx, row in
                                HStack(spacing: 2) {
                                    Text(layout.rowLabels[rIdx])
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(Color(hex: "#323130") ?? .primary)
                                        .lineLimit(1)
                                        .frame(width: rowHeaderW, height: cellH, alignment: .trailing)
                                        .padding(.trailing, 4)

                                    ForEach(row) { cell in
                                        let hex = cell.value.flatMap {
                                            ChartConditionalColorResolver.hexColor(for: $0, min: layout.minValue, max: layout.maxValue, spec: spec)
                                        } ?? "#F3F2F1"
                                        let fill = Color(hex: hex) ?? Color.gray.opacity(0.12)
                                        let lightText = HeatMapLayout.prefersLightText(forHex: hex)
                                        let selected = context.selection.isEmpty || context.selection.contains(cell.pointID)

                                        ZStack {
                                            RoundedRectangle(cornerRadius: 2).fill(fill)
                                            if showLabels, !cell.formattedValue.isEmpty {
                                                Text(cell.formattedValue)
                                                    .font(.system(size: 10.5, weight: .medium))
                                                    .foregroundStyle(lightText ? Color.white : (Color(hex: "#252423") ?? .primary))
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.6)
                                                    .padding(.horizontal, 3)
                                            }
                                        }
                                        .frame(width: cellW, height: cellH)
                                        .opacity(selected ? 1.0 : 0.35)
                                        .contentShape(Rectangle())
                                        .onTapGesture {   // biHover-exempt: ô dữ liệu bản đồ nhiệt dùng tương tác lọc chéo
                                            guard interactive else { return }
                                            context.actions.select(cell.pointID, false)
                                        }
                                        .onContinuousHover { phase in
                                            guard interactive else { return }
                                            switch phase {
                                            case .active:
                                                hovered = cell
                                                hoverLoc = CGPoint(
                                                    x: rowHeaderW + CGFloat(cell.colIndex) * cellW + cellW / 2,
                                                    y: 26 + CGFloat(cell.rowIndex) * cellH + cellH / 2
                                                )
                                            case .ended:
                                                if hovered?.id == cell.id { hovered = nil }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(4)
                    }
                    .background(Color.white)

                    if interactive, let hovered, !hovered.tooltips.isEmpty {
                        let left = hoverLoc.x > geo.size.width * 0.6
                        VisualTooltipView(rows: hovered.tooltips, pointerOnRight: left)
                            .fixedSize()
                            .offset(
                                x: max(4, min(geo.size.width - 200, hoverLoc.x + (left ? -185 : 12))),
                                y: max(4, min(geo.size.height - 90, hoverLoc.y - 12))
                            )
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }
}
