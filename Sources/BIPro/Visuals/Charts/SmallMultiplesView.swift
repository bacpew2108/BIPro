import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

/// Cấu hình lưới Small Multiples lưu trong `visual.annotations["BIPro_SmallMultiples"]` (Phase N).
struct SmallMultiplesConfig: Codable, Hashable, Sendable {
    static let annotationName = "BIPro_SmallMultiples"

    var rowsPerGrid: Int
    var columnsPerGrid: Int
    var sharedYAxis: Bool
    var showGridlines: Bool
    var showTitle: Bool

    init(
        rowsPerGrid: Int = 2,
        columnsPerGrid: Int = 2,
        sharedYAxis: Bool = true,
        showGridlines: Bool = true,
        showTitle: Bool = true
    ) {
        self.rowsPerGrid = max(1, min(4, rowsPerGrid))
        self.columnsPerGrid = max(1, min(4, columnsPerGrid))
        self.sharedYAxis = sharedYAxis
        self.showGridlines = showGridlines
        self.showTitle = showTitle
    }

    var isDefault: Bool {
        rowsPerGrid == 2 && columnsPerGrid == 2 && sharedYAxis && showGridlines && showTitle
    }

    func encodedJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func load(from visual: ReportVisual) -> SmallMultiplesConfig {
        if let raw = visual.annotations[annotationName],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(SmallMultiplesConfig.self, from: data) {
            return SmallMultiplesConfig(
                rowsPerGrid: decoded.rowsPerGrid,
                columnsPerGrid: decoded.columnsPerGrid,
                sharedYAxis: decoded.sharedYAxis,
                showGridlines: decoded.showGridlines,
                showTitle: decoded.showTitle
            )
        }
        // Tương thích ngược từ `visual.objects` của Power BI Desktop (`layout` / `smallMultiple`).
        let o = visual.objects
        let rows = o.number("layout", "rowCount").map { Int($0) } ?? 2
        let cols = o.number("layout", "columnCount").map { Int($0) } ?? 2
        let shared = o.bool("valueAxis", "sharedAxis") ?? true
        let grid = o.bool("gridlines", "show") ?? true
        let title = o.bool("smallMultipleTitle", "show") ?? true
        return SmallMultiplesConfig(
            rowsPerGrid: rows,
            columnsPerGrid: cols,
            sharedYAxis: shared,
            showGridlines: grid,
            showTitle: title
        )
    }
}

/// Một ô biểu đồ con (facet) trong lưới Small Multiples.
struct SmallMultiplesFacet: Hashable, Sendable, Identifiable {
    var id: String { title }
    var title: String
    var data: CategoricalData
}

/// Bộ tách dữ liệu `CategoricalData` theo cột phân mặt (`Rows`) và tính trục Y chung (Phase N).
enum SmallMultiplesPartitioner {
    /// Tách `CategoricalData` dựa theo mảng tên facet ứng với từng danh mục (`facetValues.count == data.categories.count`).
    static func split(data: CategoricalData, facetValues: [String]) -> [SmallMultiplesFacet] {
        guard !data.categories.isEmpty, facetValues.count == data.categories.count else { return [] }
        var order: [String] = []
        var groupedIndices: [String: [Int]] = [:]
        for (idx, rawName) in facetValues.enumerated() {
            let name = rawName.isEmpty ? "(Blank)" : rawName
            if groupedIndices[name] == nil {
                order.append(name)
                groupedIndices[name] = []
            }
            groupedIndices[name]?.append(idx)
        }
        return order.map { facetName in
            let indices = groupedIndices[facetName] ?? []
            return SmallMultiplesFacet(
                title: facetName,
                data: slice(data: data, categoryIndices: indices, stripLeadingLevel: false)
            )
        }
    }

    /// Tách `CategoricalData` theo cấp đầu tiên (`categoryLevels[0]`, role `"Rows"`), bỏ cấp 0 khỏi trục danh mục từng ô con.
    static func splitByLeadingCategoryLevel(data: CategoricalData) -> [SmallMultiplesFacet] {
        guard data.categoryLevels.count >= 2, !data.categories.isEmpty else { return [] }
        let facetFormat = data.categoryLevels[0].formatString
        var order: [String] = []
        var groupedIndices: [String: [Int]] = [:]
        for (idx, cat) in data.categories.enumerated() {
            let val = cat.values.first ?? .blank
            let title = val == .blank
                ? "(Blank)"
                : NumberDisplay.plain(DataCell(val, formatString: facetFormat))
            if groupedIndices[title] == nil {
                order.append(title)
                groupedIndices[title] = []
            }
            groupedIndices[title]?.append(idx)
        }
        return order.map { facetName in
            let indices = groupedIndices[facetName] ?? []
            return SmallMultiplesFacet(
                title: facetName,
                data: slice(data: data, categoryIndices: indices, stripLeadingLevel: true)
            )
        }
    }

    /// Tính khoảng trục Y chung `[minY, maxY]` xuyên suốt tất cả các ô con để so sánh trực tiếp tỷ lệ.
    static func sharedYBounds(for facets: [SmallMultiplesFacet], isStacked: Bool = false) -> ClosedRange<Double>? {
        var minVal = Double.infinity
        var maxVal = -Double.infinity
        var found = false

        for facet in facets {
            let data = facet.data
            let yIndices = data.measureIndices(role: "Y")
            let targetMeasures = yIndices.isEmpty ? Array(data.measures.indices) : yIndices
            guard !targetMeasures.isEmpty else { continue }

            if isStacked {
                for c in data.categories.indices {
                    var posSum = 0.0
                    var negSum = 0.0
                    var hasAny = false
                    for m in targetMeasures {
                        guard m < data.values.count else { continue }
                        for s in data.values[m].indices {
                            guard c < data.values[m][s].count,
                                  let v = NumberDisplay.numericValue(data.values[m][s][c].value) else { continue }
                            hasAny = true
                            if v >= 0 { posSum += v } else { negSum += v }
                        }
                    }
                    if hasAny {
                        found = true
                        minVal = min(minVal, negSum)
                        maxVal = max(maxVal, posSum)
                    }
                }
            } else {
                for m in targetMeasures {
                    guard m < data.values.count else { continue }
                    for s in data.values[m].indices {
                        for c in data.values[m][s].indices {
                            guard let v = NumberDisplay.numericValue(data.values[m][s][c].value) else { continue }
                            found = true
                            minVal = min(minVal, v)
                            maxVal = max(maxVal, v)
                        }
                    }
                }
            }
        }

        guard found, minVal.isFinite, maxVal.isFinite else { return nil }
        let lo = min(0, minVal)
        let hi = max(0, maxVal)
        if lo == hi {
            return lo...(hi + 1)
        }
        return lo...hi
    }

    private static func slice(data: CategoricalData, categoryIndices: [Int], stripLeadingLevel: Bool) -> CategoricalData {
        let levels = stripLeadingLevel ? Array(data.categoryLevels.dropFirst()) : data.categoryLevels
        let categories = categoryIndices.map { idx -> CategoryKey in
            let vals = data.categories[idx].values
            return CategoryKey(values: stripLeadingLevel ? Array(vals.dropFirst()) : vals)
        }
        let values: [[[DataCell]]] = data.values.map { measureSlices in
            measureSlices.map { seriesRow in
                categoryIndices.map { idx in
                    idx < seriesRow.count ? seriesRow[idx] : .blank
                }
            }
        }
        let highlights: [[[DataCell]]]? = data.highlights.map { hlMeasures in
            hlMeasures.map { measureSlices in
                measureSlices.map { seriesRow in
                    categoryIndices.map { idx in
                        idx < seriesRow.count ? seriesRow[idx] : .blank
                    }
                }
            }
        }
        return CategoricalData(
            categoryLevels: levels,
            categories: categories,
            seriesField: data.seriesField,
            series: data.series,
            measures: data.measures,
            values: values,
            highlights: highlights,
            isReduced: data.isReduced
        )
    }
}

/// Lưới hiển thị nhiều biểu đồ con (Small Multiples) chia trục Y chung (Phase N).
struct SmallMultiplesGridView: View {
    let facets: [SmallMultiplesFacet]
    let kind: CartesianKind
    let config: SmallMultiplesConfig
    let context: VisualRenderContext
    var interactive: Bool = true

    var body: some View {
        let sharedBounds: ClosedRange<Double>? = config.sharedYAxis
            ? SmallMultiplesPartitioner.sharedYBounds(for: facets, isStacked: kind.isStackedBar || kind.isStackedArea)
            : nil

        GeometryReader { geo in
            let cols = max(1, min(4, config.columnsPerGrid))
            let rows = max(1, min(4, config.rowsPerGrid))
            let spacing: CGFloat = 8
            let cellWidth = max(120, (geo.size.width - spacing * CGFloat(cols - 1)) / CGFloat(cols))
            let cellHeight = max(110, (geo.size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows))
            let gridColumns = Array(repeating: GridItem(.flexible(), spacing: spacing), count: cols)

            ScrollView(.vertical, showsIndicators: interactive) {
                LazyVGrid(columns: gridColumns, spacing: spacing) {
                    ForEach(facets) { facet in
                        facetCell(
                            facet,
                            width: cellWidth,
                            height: cellHeight,
                            sharedBounds: sharedBounds
                        )
                    }
                }
                .padding(2)
            }
        }
    }

    private func facetCell(
        _ facet: SmallMultiplesFacet,
        width: CGFloat,
        height: CGFloat,
        sharedBounds: ClosedRange<Double>?
    ) -> some View {
        var panelContext = context
        panelContext.visualSize = CGSize(width: width, height: max(80, height - (config.showTitle ? 22 : 0)))
        // Giấu legend lặp lại trên từng ô nhỏ để giữ khung thoáng.
        panelContext.format.legend.show = false
        if let bounds = sharedBounds {
            if panelContext.format.valueAxis.start == nil {
                panelContext.format.valueAxis.start = bounds.lowerBound
            }
            if panelContext.format.valueAxis.end == nil {
                panelContext.format.valueAxis.end = bounds.upperBound
            }
        }

        return VStack(alignment: .leading, spacing: 2) {
            if config.showTitle {
                Text(facet.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(hex: "#252423") ?? .primary)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
            }
            CartesianChartView(data: facet.data, kind: kind, context: panelContext, interactive: interactive)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: height)
        .background(Color.white)
        .overlay {
            if config.showGridlines {
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(Color.black.opacity(0.09), lineWidth: 1)
            }
        }
    }
}
