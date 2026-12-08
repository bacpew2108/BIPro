// Gói G (Phase C, lead): visual dữ liệu chạy số thật.
//
// `LiveVisualView` nạp DataView của visual qua `ReportInteraction` rồi chọn renderer theo loại visual. Trong lúc nạp, hoặc khi
// visual chưa có renderer (bảng, multi-row card…), hiện bản giữ chỗ cũ (`DataPlaceholders`), nên canvas không bao giờ trống.
import DAXEngine
import PBIXKit
import SwiftUI

struct LiveVisualView: View {
    let workspace: Workspace
    let page: ReportPage
    let visual: ReportVisual
    let interaction: ReportInteraction
    let navigate: (String) -> Void
    /// Dữ liệu đã nạp sẵn (dùng cho kết xuất tĩnh PNG/PDF — Phase G). Khi khác `nil`, không chạy `.task` bất đồng bộ.
    var preloaded: LiveVisualData? = nil
    /// `true` khi kết xuất tĩnh: tắt overlay AppKit, nút drill, tooltip và menu ngữ cảnh.
    var isExporting: Bool = false
    /// Gọi khi người dùng chọn "Xuất dữ liệu ra CSV…" trong menu chuột phải của visual.
    var onExportCSV: ((DataView) -> Void)? = nil
    /// Phase O (O1-03): Lưu annotation JSON cho các visual có cấu hình cục bộ (`ScriptVisual`, v.v.).
    var onSaveAnnotation: ((String, String?) -> Void)? = nil

    private enum Phase {
        case loading
        case failed(String)
        case loaded(LiveVisualData)
    }

    @State private var phase: Phase = .loading
    @State private var lastAppliedOneShotToken = 0
    /// Chế độ drill: bấm vào điểm là drill down (thay cho lọc chéo), như nút mũi tên xuống của Power BI.
    private var drillMode: Bool { interaction.isDrillMode(visual) }
    @State private var menu: MenuTarget?
    @State private var hover: MenuTarget?

    private struct MenuTarget: Equatable { var point: DataPointID?; var location: CGPoint }
    private struct LoadKey: Hashable { var visualType: String; var query: JSONValue?; var state: FilterState; var depth: Int; var expansion: [Value]; var matrixExpansion: [[Value]]; var userFilters: [UserFilterKey: UserFilter]; var removed: Set<UserFilterKey>; var modelVersion: Int; var paused: Bool; var oneShotToken: Int }

    var body: some View {
        let state = interaction.state(for: page)
        if isAppSourceOnly {
            placeholder
        } else if let preloaded {
            rendered(preloaded, state: state)
        } else {
            let key = LoadKey(visualType: visual.type, query: visual.raw["visual"]?["query"], state: state, depth: interaction.depth(of: visual), expansion: interaction.slicerExpansion[visual.id] ?? [], matrixExpansion: interaction.matrixExpansion[visual.id] ?? [], userFilters: interaction.effectiveUserFilters.filter { ["", page.id, visual.id].contains($0.key.scope) },
                             removed: interaction.effectiveRemovedFilters.filter { ["", page.id, visual.id].contains($0.scope) }, modelVersion: interaction.modelVersion, paused: interaction.isVisualsPaused, oneShotToken: interaction.oneShotRefreshToken)
            ZStack {
                content(state: state)
            }
            .task(id: key) { await load(state) }
        }
    }

    @ViewBuilder
    private func content(state: FilterState) -> some View {
        switch phase {
        case .loading:
            placeholder
        case .failed(let message):
            placeholder.overlay(alignment: .bottomLeading) {
                Text(message).font(.system(size: 10)).foregroundStyle(.red).lineLimit(2).padding(4)
            }
        case .loaded(let data):
            rendered(data, state: state)
        }
    }

    /// Visual có cấu hình trường nhưng chưa còn trường nào để vẽ (vừa bỏ hết trường ở Build pane).
    private var needsFields: Bool {
        (visual.raw["visual"]?["query"]?["queryState"] != nil || !WellRules.rules(for: visual).isEmpty)
            && !visual.fields.contains { $0.role != "Tooltips" }
    }

    /// Gói custom visual của visual này (nhúng trong tệp hoặc nhập trong phiên), đợt 022.
    private var customPackage: PBIVizPackage? { workspace.customVisuals[visual.type] ?? CustomVisualRegistry.package(visual.type) }
    /// Visual AppSource chỉ có tên (không nhúng gói): luôn hiện khung "chưa hỗ trợ", không truy vấn, không vẽ thay bằng biểu đồ thường (FR-009).
    private var isAppSourceOnly: Bool { customPackage == nil && workspace.publicCustomVisualGUIDs.contains(visual.type) }

    /// Khung custom visual: chưa có trường thì vẫn chạy visual với `dataViews` rỗng (như Desktop vẽ visual vừa thêm).
    private func customHost(_ package: PBIVizPackage, json: String?) -> some View {
        CustomVisualHostView(package: package, dataViewJSON: json, palette: workspace.theme.dataColors) { indices in
            guard !isExporting else { return }
            interaction.selectCustomVisualPoints(page: page, visual: visual, indices: indices)
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if let package = customPackage {
            customHost(package, json: needsFields ? "null" : nil)
        } else if workspace.publicCustomVisualGUIDs.contains(visual.type) {
            ZStack {
                Rectangle().fill(Color.white)
                Text(bi("Visual từ AppSource chưa hỗ trợ", "AppSource visuals aren't supported yet"))
                    .font(.system(size: 12)).foregroundStyle(DS.Palette.paperTertiaryLabel).multilineTextAlignment(.center).padding(8)
            }
        } else if visual.type == "pythonVisual" || visual.type == "scriptVisual" {
            ScriptVisualView(visual: visual, tableData: nil, theme: workspace.theme, interactive: !isExporting,
                             onSaveSpec: onSaveAnnotation.map { save in { spec in save(ScriptVisualSpec.annotationName, spec.encodedJSON()) } })
        } else if needsFields {
            ZStack {
                Rectangle().fill(Color.white)
                Text(bi("Thêm trường để vẽ", "Add fields to draw")).font(.system(size: 12)).foregroundStyle(DS.Palette.paperTertiaryLabel)
            }
        } else {
            typedPlaceholder
        }
    }

    @ViewBuilder
    private var typedPlaceholder: some View {
        switch visual.type {
        case "card", "cardVisual", "multiRowCard", "kpi", "animatedNumber":
            CardPlaceholder(visual: visual, theme: workspace.theme)
        case "slicer", "advancedSlicerVisual", "listSlicer", "textSlicer", "filterSlicer":
            SlicerPlaceholder(visual: visual, theme: workspace.theme)
        case "tableEx", "pivotTable", "matrix", "table", "accessibleTable", "ganttChart":
            TablePlaceholder(visual: visual, theme: workspace.theme)
        default:
            ChartPlaceholder(visual: visual, theme: workspace.theme)
        }
    }

    // MARK: - Renderer

    @ViewBuilder
    private func rendered(_ data: LiveVisualData, state: FilterState) -> some View {
        if let package = customPackage, let mapping = package.primaryMapping {
            customHost(package, json: PBIVizDataViewEncoder.encode(data.view, roles: CustomVisualQueryAdapter.roles(for: visual), mapping: mapping))
        } else {
            standardRendered(data, state: state)
        }
    }

    @ViewBuilder
    private func standardRendered(_ data: LiveVisualData, state: FilterState) -> some View {
        let context = renderContext(data, state: state)
        ZStack(alignment: .topLeading) {
            renderedBody(data.view, context: context)
            if !isExporting && data.spec.drillLevels.count > 1 { drillControls(data.spec) }
            if !isExporting && menu == nil, let hover, let point = hover.point, case .categorical(let categorical) = data.view {
                let tooltipConfig = ReportPageTooltipConfig.load(from: visual)
                let rows = VisualTooltip.rows(for: point, in: categorical)
                if tooltipConfig.isEnabled && !rows.isEmpty {
                    let tooltipPage = ReportPageTooltipResolver.resolvePage(for: visual, in: workspace.report.pages)
                    // Gần mép phải hoặc dưới thì tooltip lật sang trái hoặc lên trên để không bị cắt, như Power BI.
                    GeometryReader { geo in
                        let left = hover.location.x > geo.size.width * 0.6
                        let up = hover.location.y > geo.size.height * 0.7
                        Group {
                            if let tooltipPage {
                                ReportPageTooltipView(tooltipPage: tooltipPage, rows: rows, theme: workspace.theme, pointerOnRight: left)
                            } else {
                                VisualTooltipView(rows: rows, pointerOnRight: left)
                            }
                        }
                        .fixedSize()
                        .alignmentGuide(.leading) { d in left ? d.width : 0 }
                        .alignmentGuide(.top) { d in up ? d.height : 0 }
                        .offset(x: hover.location.x + (left ? -12 : 12), y: hover.location.y + (up ? -12 : 12))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    .allowsHitTesting(false)
                }
            }
            if !isExporting, let menu { contextMenu(menu, spec: data.spec, view: data.view) }
        }
    }

    @ViewBuilder
    private func renderedBody(_ view: DataView, context: VisualRenderContext) -> some View {
        switch view {
        case .empty(let reason):
            placeholder.overlay(alignment: .bottomLeading) {
                Text(reason).font(.system(size: 10)).foregroundStyle(.secondary).padding(4)
            }
        case .single(let single):
            CardVisualView(data: single, context: context, animated: visual.type == "animatedNumber")
        case .slicer(let slicer):
            slicerView(slicer, context: context)
        case .matrix(let matrix):
            MatrixVisualView(data: matrix, context: context, scrollable: !isExporting)
        case .categorical(let categorical):
            categoricalView(categorical, context: context)
        case .table(let table):
            if visual.type == "ganttChart" {
                GanttChartVisualView(data: table, context: context, interactive: !isExporting)
            } else if visual.type == "pythonVisual" || visual.type == "scriptVisual" {
                ScriptVisualView(visual: visual, tableData: table, theme: workspace.theme, interactive: !isExporting,
                                 onSaveSpec: onSaveAnnotation.map { save in { spec in save(ScriptVisualSpec.annotationName, spec.encodedJSON()) } })
            } else {
                TableVisualView(data: table, context: context, scrollable: !isExporting)
            }
        case .scatter(let scatter):
            ScatterChartView(data: scatter, context: context, interactive: !isExporting)
        case .gauge(let gauge):
            GaugeVisualView(data: gauge, context: context)
        case .kpi(let kpi):
            KPIVisualView(data: kpi, context: context)
        case .multiRowCard(let card):
            MultiRowCardView(data: card, context: context, scrollable: !isExporting)
        }
    }

    @ViewBuilder
    private func slicerView(_ data: SlicerData, context: VisualRenderContext) -> some View {
        switch visual.type {
        case "advancedSlicerVisual":
            TileSlicerView(data: data, context: context, scrollable: !isExporting)
        case "listSlicer":
            ListSlicerView(data: data, context: context, scrollable: !isExporting)
        case "textSlicer":
            TextSlicerView(data: data, context: context, interactive: !isExporting)
        default:
            let mode = visual.objects.string("data", "mode")
            if (mode == "Between" || (mode == nil && data.domainRange != nil)), data.domainRange != nil {
                RangeSlicerView(data: data, context: context, interactive: !isExporting)
            } else {
                DropdownSlicerView(data: data, title: nil, context: context)
            }
        }
    }

    @ViewBuilder
    private func categoricalView(_ data: CategoricalData, context: VisualRenderContext) -> some View {
        let interactive = !isExporting
        switch visual.type {
        case "donutChart", "pieChart":
            DonutChartView(data: data, context: context, interactive: interactive, isPie: visual.type == "pieChart")
        case "treemap":
            TreemapView(data: data, context: context, interactive: interactive)
        case "waterfallChart":
            WaterfallChartView(data: data, context: context, interactive: interactive)
        case "funnel":
            FunnelChartView(data: data, context: context, interactive: interactive)
        case "ribbonChart":
            RibbonChartView(data: data, context: context, interactive: interactive)
        case "shapeMap":
            if let map = interaction.shapeMap() {
                ShapeMapView(data: data, map: map, context: context, interactive: interactive)
            } else {
                placeholder
            }
        case "map":
            GeoMapView(data: data, isFilled: false, topoMap: interaction.shapeMap(), context: context, interactive: interactive)
        case "filledMap":
            GeoMapView(data: data, isFilled: true, topoMap: interaction.shapeMap(), context: context, interactive: interactive)
        case "azureMap":
            AzureMapVisualView(visual: visual, data: data, topoMap: interaction.shapeMap(), context: context, interactive: interactive, isEsriFallback: false)
        case "esriVisual":
            AzureMapVisualView(visual: visual, data: data, topoMap: interaction.shapeMap(), context: context, interactive: interactive, isEsriFallback: true)
        case "heatMap":
            HeatMapVisualView(data: data, context: context, interactive: interactive)
        case "realTimeLineChart":
            ZStack(alignment: .topTrailing) {
                CartesianChartView(data: data, kind: .line, context: context, interactive: interactive)
                Text("LIVE")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.red.opacity(0.85)))
                    .padding(6)
            }
        default:
            if let kind = CartesianKind(visualType: visual.type) {
                if data.categoryLevels.first?.role == "Rows", data.categoryLevels.count >= 2 {
                    let facets = SmallMultiplesPartitioner.splitByLeadingCategoryLevel(data: data)
                    if !facets.isEmpty {
                        SmallMultiplesGridView(
                            facets: facets,
                            kind: kind,
                            config: SmallMultiplesConfig.load(from: visual),
                            context: context,
                            interactive: interactive
                        )
                    } else {
                        CartesianChartView(data: data, kind: kind, context: context, interactive: interactive)
                    }
                } else {
                    CartesianChartView(data: data, kind: kind, context: context, interactive: interactive)
                }
            } else {
                placeholder
            }
        }
    }

    private func renderContext(_ data: LiveVisualData, state: FilterState) -> VisualRenderContext {
        let page = page, visual = visual, interaction = interaction
        let spec = data.spec
        var actions = VisualActions()
        let drillMode = drillMode
        actions.select = { point, additive in
            MainActor.assumeIsolated {
                menu = nil
                if drillMode, let point {
                    interaction.drillDown(page: page, visual: visual, spec: spec, point: point)
                } else {
                    interaction.select(page: page, visual: visual, spec: spec, point: point, additive: additive)
                }
            }
        }
        actions.hover = { point, location in
            MainActor.assumeIsolated { hover = point.map { MenuTarget(point: $0, location: location) } }
        }
        actions.contextMenu = { point, location in
            MainActor.assumeIsolated { menu = MenuTarget(point: point, location: location) }
        }
        actions.drill = { request in
            MainActor.assumeIsolated {
                switch request {
                case .down(let point): interaction.drillDown(page: page, visual: visual, spec: spec, point: point)
                case .up: interaction.drillUp(page: page, visual: visual)
                case .nextLevel, .expandAll: interaction.nextLevel(visual: visual, spec: spec)
                case .toggle(let axis, let path):
                    if spec.shape == .matrix && axis == .rows {
                        interaction.expandMatrixRow(visual: visual, spec: spec, path: path)
                    } else {
                        interaction.expandSlicer(visual: visual, spec: spec, path: path)
                    }
                }
            }
        }
        actions.slicerChanged = { selection in
            MainActor.assumeIsolated {
                interaction.setSlicer(page: page, visualID: visual.id, columns: spec.primary.map(\.column), selection: selection)
            }
        }
        return VisualRenderContext(
            theme: workspace.theme,
            format: VisualFormat(visual: visual),
            selection: isExporting ? [] : state.selection.points(forVisual: visual.id),
            slicerSelection: state.slicers[visual.id]?.selection ?? SlicerSelection(),
            actions: isExporting ? .none : actions,
            visualSize: CGSize(width: visual.width, height: visual.height),
            isExporting: isExporting)
    }

    // MARK: - Drill và menu chuột phải

    /// Ba nút ở góc trên phải: lên một cấp, chế độ drill (bấm điểm để xuống), xuống một cấp cho cả trục.
    private func drillControls(_ spec: VisualQuerySpec) -> some View {
        let depth = interaction.depth(of: visual)
        func button(_ symbol: String, _ help: String, on: Bool = false, enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
            Button(action: action) {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 4).fill(on ? Color.accentColor.opacity(0.25) : Color.black.opacity(0.06)))
            }
            .buttonStyle(.plain).biHover().disabled(!enabled).opacity(enabled ? 1 : 0.35).help(help)
        }
        return HStack(spacing: 3) {
            button("arrow.up.left", biN("Lên một cấp", "Drill up one level"), enabled: depth > 0) { interaction.drillUp(page: page, visual: visual) }
            button("arrow.down", biN("Chế độ drill: bấm điểm để xuống cấp", "Drill mode: click a point to drill down"), on: drillMode, enabled: depth + 1 < spec.drillLevels.count) { interaction.toggleDrillMode(visual) }
            button("arrow.down.to.line", biN("Xuống một cấp cho cả trục", "Expand all down one level"), enabled: depth + 1 < spec.drillLevels.count) { interaction.nextLevel(visual: visual, spec: spec) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .padding(2)
    }

    private func contextMenu(_ target: MenuTarget, spec: VisualQuerySpec, view: DataView) -> some View {
        let depth = interaction.depth(of: visual)
        let through = target.point.map { interaction.drillthroughTargets(from: page, point: $0) } ?? []
        let canExportCSV: Bool = {
            if case .empty = view { return false }
            return onExportCSV != nil
        }()
        return ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle()).onTapGesture { menu = nil }   // biHover-exempt: lớp nền bấm ra ngoài để đóng menu
            VStack(alignment: .leading, spacing: 0) {
                if spec.drillLevels.count > 1 {
                    if let point = target.point, depth + 1 < spec.drillLevels.count {
                        menuItem("Drill down") { interaction.drillDown(page: page, visual: visual, spec: spec, point: point) }
                    }
                    if depth > 0 { menuItem("Drill up") { interaction.drillUp(page: page, visual: visual) } }
                }
                ForEach(Array(through.enumerated()), id: \.offset) { _, entry in
                    menuItem("Drillthrough › \(entry.page.displayName)") {
                        interaction.applyDrillthrough(to: entry.page, values: entry.values)
                        navigate(entry.page.id)
                    }
                }
                if target.point != nil, InteractionRules.canSelect(visualType: visual.type) {
                    menuItem(biN("Bỏ chọn", "Deselect")) { interaction.select(page: page, visual: visual, spec: spec, point: nil, additive: false) }
                }
                if canExportCSV, let onExportCSV {
                    Divider().padding(.vertical, 2)
                    menuItem(tr(.exportCSVContextMenu)) { onExportCSV(view) }
                }
            }
            .padding(4)
            .frame(width: 200, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white).shadow(color: .black.opacity(0.25), radius: 6, y: 2))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.black.opacity(0.12)))
            .offset(x: target.location.x, y: target.location.y)
        }
    }

    private func menuItem(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button {
            menu = nil
            action()
        } label: {
            Text(title).font(.system(size: 12)).foregroundStyle(.black)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 5).contentShape(Rectangle())
        }
        .buttonStyle(.plain).biHover()
    }

    // MARK: - Nạp

    private func load(_ state: FilterState) async {
        guard interaction.isAvailable else { return }
        if interaction.isVisualsPaused {
            let token = interaction.oneShotRefreshToken
            guard token != lastAppliedOneShotToken else { return }
            lastAppliedOneShotToken = token
        } else {
            lastAppliedOneShotToken = interaction.oneShotRefreshToken
        }
        if needsFields || isAppSourceOnly { phase = .loading; return }
        do {
            let data = try await interaction.load(page: page, visual: visual, state: state)
            phase = .loaded(data)
        } catch is CancellationError {
            return
        } catch let error as DAXError where error.kind == .cancelled {
            return
        } catch let error as VisualQuerySpecReader.ReadError {
            // Không phải visual dữ liệu (không có queryState): giữ bản giữ chỗ, không báo lỗi. Custom visual có mapping chưa hỗ trợ
            // thì báo trong khung (đợt 022).
            if customPackage != nil, case .unsupported(let reason) = error { phase = .failed(reason); return }
            phase = .loading
        } catch {
            phase = .failed(String(describing: error))
        }
    }
}
