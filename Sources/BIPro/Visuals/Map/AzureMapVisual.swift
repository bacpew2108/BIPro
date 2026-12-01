import DAXEngine
import Foundation
import MapKit
import PBIXKit
import SwiftUI

/// Chế độ nền bản đồ của Azure Map (Phase O — O3-02: Vector ngoại tuyến mặc định hoặc Apple MapKit native macOS).
enum AzureMapBaseStyle: String, CaseIterable, Codable, Hashable, Sendable {
    case offlineVector
    case appleMapKit
}

/// Chế độ lớp hiển thị của Azure Map (`azureMap` — REA Power BI Desktop 2.160.1151.0).
enum AzureMapLayerMode: String, CaseIterable, Hashable, Sendable {
    case bubble
    case filled
    case heatMap
    case columns3D

    @MainActor
    var label: String {
        switch self {
        case .bubble: bi("Bong bóng", "Bubbles")
        case .filled: bi("Tô vùng", "Filled")
        case .heatMap: bi("Bản đồ nhiệt", "Heat map")
        case .columns3D: bi("Cột 3D", "3D Columns")
        }
    }
}

struct AzureMapPoint: Identifiable, Sendable {
    let id: Int
    let pointID: DataPointID
    let label: String
    let lat: Double
    let lon: Double
    let sizeValue: Double
    let seriesIndex: Int
    let pathID: String?
    let pointOrder: Double
    let radius: CGFloat
    let tooltips: [TooltipRow]
}

/// Bố cục địa lý hỗ trợ cả tra cứu tên địa danh (`OfflineGeoAtlas`) lẫn toạ độ trực tiếp `Latitude (Y)` / `Longitude (X)` + đường dẫn `PathID`.
struct AzureMapLayout: Sendable {
    let points: [AzureMapPoint]
    let minLon: Double
    let maxLon: Double
    let minLat: Double
    let maxLat: Double
    let paths: [[AzureMapPoint]]

    init(data: CategoricalData) {
        let sizeIdx = data.measureIndices(role: "Size").first
            ?? data.measureIndices(role: "Values").first
        let latMeasureIdx = data.measureIndices(role: "Y").first
        let lonMeasureIdx = data.measureIndices(role: "X").first
        let orderMeasureIdx = data.measureIndices(role: "PointOrder").first

        let latLevelIdx = data.categoryLevels.firstIndex(where: { $0.role == "Y" })
        let lonLevelIdx = data.categoryLevels.firstIndex(where: { $0.role == "X" })
        let locLevelIdx = data.categoryLevels.firstIndex(where: { $0.role == "Category" })
        let pathLevelIdx = data.categoryLevels.firstIndex(where: { $0.role == "PathID" })
        let orderLevelIdx = data.categoryLevels.firstIndex(where: { $0.role == "PointOrder" })

        let hasSeries = data.seriesField != nil && !data.series.isEmpty
        let seriesLimit = hasSeries ? data.series.count : 1

        struct RawPoint {
            var pointID: DataPointID
            var label: String
            var lat: Double
            var lon: Double
            var sizeVal: Double
            var seriesIdx: Int
            var pathID: String?
            var order: Double
            var tooltips: [TooltipRow]
        }

        var raw: [RawPoint] = []
        for (cIdx, cat) in data.categories.enumerated() {
            let locLabel: String = {
                if let idx = locLevelIdx, idx < cat.values.count {
                    return data.categoryLevels.text(cat.values[idx], at: idx)
                }
                return cat.values.enumerated().map { data.categoryLevels.text($1, at: $0) }.joined(separator: " ")
            }()
            let pathName = pathLevelIdx.flatMap { $0 < cat.values.count ? data.categoryLevels.text(cat.values[$0], at: $0) : nil }
            let lvlOrder = orderLevelIdx.flatMap { $0 < cat.values.count ? NumberDisplay.numericValue(cat.values[$0]) : nil }

            for sIdx in 0..<seriesLimit {
                let explicitLat = latLevelIdx.flatMap { $0 < cat.values.count ? NumberDisplay.numericValue(cat.values[$0]) : nil }
                    ?? latMeasureIdx.flatMap { NumberDisplay.numericValue(data.cell(measure: $0, series: sIdx, category: cIdx).value) }
                let explicitLon = lonLevelIdx.flatMap { $0 < cat.values.count ? NumberDisplay.numericValue(cat.values[$0]) : nil }
                    ?? lonMeasureIdx.flatMap { NumberDisplay.numericValue(data.cell(measure: $0, series: sIdx, category: cIdx).value) }

                let coord: (lat: Double, lon: Double)
                if let la = explicitLat, let lo = explicitLon, la >= -90, la <= 90, lo >= -180, lo <= 180 {
                    coord = (la, lo)
                } else if let found = OfflineGeoAtlas.lookup(locLabel) {
                    coord = (found.lat, found.lon)
                } else {
                    continue
                }

                let sizeCell = sizeIdx.map { data.cell(measure: $0, series: sIdx, category: cIdx) }
                let sizeVal = sizeCell.flatMap { NumberDisplay.numericValue($0.value) } ?? 1.0
                let orderVal = lvlOrder
                    ?? orderMeasureIdx.flatMap { NumberDisplay.numericValue(data.cell(measure: $0, series: sIdx, category: cIdx).value) }
                    ?? Double(cIdx)

                var ptDict: [String: Value] = [:]
                for (lIdx, lvl) in data.categoryLevels.enumerated() where lIdx < cat.values.count {
                    ptDict[lvl.queryRef] = cat.values[lIdx]
                }
                if let sf = data.seriesField, sIdx < data.series.count {
                    ptDict[sf.queryRef] = data.series[sIdx]
                }

                var tips = [TooltipRow(name: biN("Vị trí", "Location"), value: locLabel)]
                tips.append(TooltipRow(name: biN("Toạ độ", "Coords"), value: String(format: "%.2f, %.2f", coord.lat, coord.lon)))
                if let sIdxMeasure = sizeIdx, let sc = sizeCell {
                    tips.append(TooltipRow(name: data.measures[sIdxMeasure].displayName, value: NumberDisplay.plain(sc)))
                }

                raw.append(RawPoint(
                    pointID: DataPointID(ptDict),
                    label: locLabel,
                    lat: coord.lat,
                    lon: coord.lon,
                    sizeVal: sizeVal,
                    seriesIdx: sIdx,
                    pathID: pathName,
                    order: orderVal,
                    tooltips: tips
                ))
            }
        }

        let vals = raw.map { abs($0.sizeVal) }
        let minV = vals.min() ?? 0
        let maxV = vals.max() ?? 1
        let lons = raw.map(\.lon)
        let lats = raw.map(\.lat)
        let rMinLon = lons.min() ?? -125
        let rMaxLon = lons.max() ?? -66
        let rMinLat = lats.min() ?? 24
        let rMaxLat = lats.max() ?? 50
        let lonPad = max(8.0, (rMaxLon - rMinLon) * 0.16)
        let latPad = max(5.0, (rMaxLat - rMinLat) * 0.16)
        self.minLon = max(-180, rMinLon - lonPad)
        self.maxLon = min(180, rMaxLon + lonPad)
        self.minLat = max(-85, rMinLat - latPad)
        self.maxLat = min(85, rMaxLat + latPad)

        let builtPoints: [AzureMapPoint] = raw.enumerated().map { idx, item in
            let r: CGFloat
            if maxV > minV {
                let t = sqrt((abs(item.sizeVal) - minV) / (maxV - minV))
                r = CGFloat(6 + t * 18)
            } else {
                r = 9
            }
            return AzureMapPoint(
                id: idx,
                pointID: item.pointID,
                label: item.label,
                lat: item.lat,
                lon: item.lon,
                sizeValue: item.sizeVal,
                seriesIndex: item.seriesIdx,
                pathID: item.pathID,
                pointOrder: item.order,
                radius: r,
                tooltips: item.tooltips
            )
        }
        self.points = builtPoints

        // Gom tuyến theo PathID sắp theo PointOrder
        var groupedPaths: [String: [AzureMapPoint]] = [:]
        var pathOrder: [String] = []
        for pt in builtPoints {
            guard let pid = pt.pathID, !pid.isEmpty else { continue }
            if groupedPaths[pid] == nil {
                pathOrder.append(pid)
                groupedPaths[pid] = []
            }
            groupedPaths[pid]?.append(pt)
        }
        self.paths = pathOrder.compactMap { key in
            guard let pts = groupedPaths[key], pts.count >= 2 else { return nil }
            return pts.sorted { $0.pointOrder < $1.pointOrder }
        }
    }

    func normalized(_ pt: AzureMapPoint) -> CGPoint {
        let x = (pt.lon - minLon) / max(1e-6, maxLon - minLon)
        let y = 1.0 - (pt.lat - minLat) / max(1e-6, maxLat - minLat)
        return CGPoint(x: x, y: y)
    }
}

/// Bản đồ Azure Map (`azureMap`) & tương thích ArcGIS (`esriVisual`) 100% ngoại tuyến, hỗ trợ 4 tầng hiển thị + đường dẫn PathID.
struct AzureMapVisualView: View {
    let visual: ReportVisual
    let data: CategoricalData
    let topoMap: TopoMap?
    let context: VisualRenderContext
    var interactive: Bool = true
    var isEsriFallback: Bool = false

    @State private var userLayerOverride: AzureMapLayerMode?
    @State private var baseStyle: AzureMapBaseStyle = .offlineVector
    @State private var hovered: AzureMapPoint?
    @State private var hoverLoc: CGPoint = .zero

    private var activeLayer: AzureMapLayerMode {
        if let userLayerOverride { return userLayerOverride }
        let o = visual.objects
        if o.bool("heatMapLayer", "show") == true { return .heatMap }
        if o.bool("barChart", "show") == true { return .columns3D }
        if o.bool("filledMap", "show") == true { return .filled }
        return .bubble
    }

    var body: some View {
        let layer = activeLayer
        let layout = AzureMapLayout(data: data)

        ZStack(alignment: .topTrailing) {
            if layer == .filled, let topoMap, !data.categories.isEmpty {
                GeoMapView(data: data, isFilled: true, topoMap: topoMap, context: context, interactive: interactive)
            } else if baseStyle == .appleMapKit && !layout.points.isEmpty {
                appleMapKitView(layout: layout, layer: layer)
            } else if layout.points.isEmpty {
                ZStack {
                    Color(hex: "#EAF2F8") ?? Color.blue.opacity(0.06)
                    VStack(spacing: 6) {
                        Image(systemName: isEsriFallback ? "globe" : "mappin.and.ellipse")
                            .font(.system(size: 24))
                            .foregroundStyle(context.theme.dataColor(0))
                        Text(isEsriFallback
                             ? bi("Bản đồ ArcGIS (chế độ ngoại tuyến): thêm Vị trí hoặc Vĩ độ/Kinh độ.",
                                  "ArcGIS Map (offline mode): add Location or Latitude/Longitude.")
                             : bi("Bản đồ Azure: thêm Vị trí hoặc Vĩ độ / Kinh độ để vẽ.",
                                  "Azure Map: add Location or Latitude / Longitude to draw."))
                            .font(.system(size: 11.5))
                            .foregroundStyle(DS.Palette.paperTertiaryLabel)
                            .multilineTextAlignment(.center)
                    }
                    .padding(16)
                }
            } else {
                GeometryReader { geo in
                    let w = max(1, geo.size.width)
                    let h = max(1, geo.size.height)
                    let maxVal = max(1e-6, layout.points.map { abs($0.sizeValue) }.max() ?? 1)

                    ZStack(alignment: .topLeading) {
                        // Nền bản đồ vector kinh/vĩ tuyến sạch
                        Canvas { ctx, size in
                            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#EBF3F9") ?? Color.blue.opacity(0.06)))
                            let gridColor = Color(hex: "#C5D7E6")?.opacity(0.55) ?? Color.gray.opacity(0.2)
                            for i in 1..<6 {
                                let gx = size.width * CGFloat(i) / 6
                                let gy = size.height * CGFloat(i) / 6
                                var vLine = Path(); vLine.move(to: CGPoint(x: gx, y: 0)); vLine.addLine(to: CGPoint(x: gx, y: size.height))
                                var hLine = Path(); hLine.move(to: CGPoint(x: 0, y: gy)); hLine.addLine(to: CGPoint(x: size.width, y: gy))
                                ctx.stroke(vLine, with: .color(gridColor), lineWidth: 0.7)
                                ctx.stroke(hLine, with: .color(gridColor), lineWidth: 0.7)
                            }
                            // Đường tuyến PathID
                            for pathPoints in layout.paths {
                                var p = Path()
                                for (idx, pt) in pathPoints.enumerated() {
                                    let n = layout.normalized(pt)
                                    let cg = CGPoint(x: n.x * size.width, y: n.y * size.height)
                                    if idx == 0 { p.move(to: cg) } else { p.addLine(to: cg) }
                                }
                                ctx.stroke(p, with: .color(context.theme.dataColor(0).opacity(0.75)), lineWidth: 2.0)
                            }
                        }

                        // Các điểm theo tầng đang chọn
                        ForEach(layout.points) { pt in
                            let n = layout.normalized(pt)
                            let cx = n.x * w
                            let cy = n.y * h
                            let col = context.theme.dataColor(pt.seriesIndex)
                            let selected = context.selection.isEmpty || context.selection.contains(pt.pointID)

                            Group {
                                switch layer {
                                case .bubble, .filled:
                                    Circle()
                                        .fill(col.opacity(selected ? 0.65 : 0.22))
                                        .overlay(Circle().strokeBorder(col, lineWidth: 1.5))
                                        .frame(width: pt.radius * 2, height: pt.radius * 2)
                                        .position(x: cx, y: cy)
                                case .heatMap:
                                    let r = max(24, pt.radius * 2.8)
                                    Circle()
                                        .fill(RadialGradient(
                                            colors: [Color.red.opacity(0.65), Color.orange.opacity(0.35), Color.yellow.opacity(0.0)],
                                            center: .center, startRadius: 2, endRadius: r
                                        ))
                                        .frame(width: r * 2, height: r * 2)
                                        .position(x: cx, y: cy)
                                case .columns3D:
                                    let barH = max(10, CGFloat(abs(pt.sizeValue) / maxVal) * min(70, h * 0.28))
                                    ZStack(alignment: .bottom) {
                                        RoundedRectangle(cornerRadius: 2)
                                            .fill(LinearGradient(colors: [col, col.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                                            .frame(width: 10, height: barH)
                                            .shadow(color: .black.opacity(0.2), radius: 2, x: 1, y: 1)
                                    }
                                    .position(x: cx, y: cy - barH / 2)
                                }
                            }
                            .onTapGesture {   // biHover-exempt: điểm dữ liệu bản đồ dùng tương tác lọc chéo
                                guard interactive else { return }
                                context.actions.select(pt.pointID, false)
                            }
                            .onContinuousHover { phase in
                                guard interactive else { return }
                                switch phase {
                                case .active:
                                    hovered = pt
                                    hoverLoc = CGPoint(x: cx, y: cy)
                                case .ended:
                                    if hovered?.id == pt.id { hovered = nil }
                                }
                            }
                        }

                        if interactive, let hovered, !hovered.tooltips.isEmpty {
                            let left = hoverLoc.x > w * 0.6
                            VisualTooltipView(rows: hovered.tooltips, pointerOnRight: left)
                                .fixedSize()
                                .offset(
                                    x: max(4, min(w - 200, hoverLoc.x + (left ? -180 : 12))),
                                    y: max(4, min(h - 90, hoverLoc.y - 16))
                                )
                                .allowsHitTesting(false)
                        }
                    }
                }
            }

            // Bộ chuyển tầng & nền bản đồ góc trên phải (Phase O — O3-02: Vector ngoại tuyến ↔ Apple MapKit)
            if interactive {
                HStack(spacing: 4) {
                    HStack(spacing: 2) {
                        Button { baseStyle = .offlineVector } label: {
                            Text(bi("Vector", "Vector"))
                                .font(.system(size: 9.5, weight: baseStyle == .offlineVector ? .semibold : .regular))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 3).fill(baseStyle == .offlineVector ? DS.Palette.accentBrand : Color.white.opacity(0.9)))
                                .foregroundStyle(baseStyle == .offlineVector ? Color.white : Color(hex: "#252423") ?? .primary)
                        }
                        .buttonStyle(.plain).biHover()
                        .axID(AXID.azureMapBaseStyle("vector"))

                        Button { baseStyle = .appleMapKit } label: {
                            Text("MapKit")
                                .font(.system(size: 9.5, weight: baseStyle == .appleMapKit ? .semibold : .regular))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 3).fill(baseStyle == .appleMapKit ? DS.Palette.accentBrand : Color.white.opacity(0.9)))
                                .foregroundStyle(baseStyle == .appleMapKit ? Color.white : Color(hex: "#252423") ?? .primary)
                        }
                        .buttonStyle(.plain).biHover()
                        .axID(AXID.azureMapBaseStyle("mapkit"))
                    }

                    ForEach(AzureMapLayerMode.allCases, id: \.self) { mode in
                        Button { userLayerOverride = mode } label: {
                            Text(mode.label)
                                .font(.system(size: 10, weight: layer == mode ? .semibold : .regular))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(layer == mode ? context.theme.dataColor(0) : Color.white.opacity(0.9))
                                )
                                .foregroundStyle(layer == mode ? Color.white : Color(hex: "#252423") ?? .primary)
                        }
                        .buttonStyle(.plain).biHover()
                    }
                }
                .padding(6)
            }
        }
    }

    @ViewBuilder
    private func appleMapKitView(layout: AzureMapLayout, layer: AzureMapLayerMode) -> some View {
        let centerLat = (layout.minLat + layout.maxLat) * 0.5
        let centerLon = (layout.minLon + layout.maxLon) * 0.5
        let spanLat = max(2.0, min(140.0, layout.maxLat - layout.minLat))
        let spanLon = max(2.0, min(260.0, layout.maxLon - layout.minLon))
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: centerLat, longitude: centerLon),
            span: MKCoordinateSpan(latitudeDelta: spanLat, longitudeDelta: spanLon)
        )
        Map(initialPosition: .region(region)) {
            ForEach(Array(layout.paths.enumerated()), id: \.offset) { pIdx, pathPts in
                let coords = pathPts.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
                MapPolyline(coordinates: coords)
                    .stroke(context.theme.dataColor(pIdx), lineWidth: 2)
            }
            ForEach(layout.points) { pt in
                let color = context.theme.dataColor(pt.seriesIndex)
                Annotation(pt.label, coordinate: CLLocationCoordinate2D(latitude: pt.lat, longitude: pt.lon)) {
                    Group {
                        if layer == .heatMap {
                            Circle()
                                .fill(RadialGradient(colors: [Color.red.opacity(0.6), Color.orange.opacity(0.25), .clear], center: .center, startRadius: 2, endRadius: pt.radius * 1.4))
                                .frame(width: pt.radius * 2.8, height: pt.radius * 2.8)
                        } else if layer == .columns3D {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(color.opacity(0.9))
                                .frame(width: 10, height: max(12, pt.radius * 2.2))
                        } else {
                            Circle()
                                .fill(color.opacity(0.72))
                                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                                .frame(width: pt.radius * 1.6, height: pt.radius * 1.6)
                        }
                    }
                    .onTapGesture {   // biHover-exempt: điểm dữ liệu bản đồ MapKit dùng lọc chéo
                        guard interactive else { return }
                        context.actions.select(pt.pointID, false)
                    }
                }
            }
        }
    }
}
