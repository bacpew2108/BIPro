import PBIXKit
import SwiftUI
import UniformTypeIdentifiers

/// One report page drawn at its native size (e.g. 1920×1080), scaled to fit or to an explicit zoom.
/// Ở chế độ Sửa (`editMode`), nội dung bên trong visual không nhận chuột và `EditCanvasOverlay` lo chọn, kéo, đổi cỡ.
struct ReportPageView: View {
    let workspace: Workspace
    let page: ReportPage
    var interaction: ReportInteraction?
    @Binding var selectedVisual: String?
    /// nil = fit page.
    var zoom: Double?
    /// Với `zoom == nil`: vừa chiều rộng thay vì vừa cả trang.
    var fitsWidth = false
    var onScale: (Double) -> Void = { _ in }
    /// Vùng trang đang nhìn thấy (toạ độ trang), báo mỗi khi cuộn hoặc đổi cỡ; nil = cả trang.
    var onViewport: (CGRect?) -> Void = { _ in }
    let navigate: (String) -> Void
    /// Bộ sửa bố cục và cờ chế độ Sửa (D1). Không có bộ sửa thì luôn là chế độ Xem.
    var editor: LayoutEditor?
    var editMode = false
    /// Gọi khi người dùng bấm "Xuất dữ liệu ra CSV…" trên menu chuột phải của một visual.
    var onExportCSV: ((ReportVisual, DataView) -> Void)? = nil
    /// Phase O (O1-03): Lưu annotation JSON cho visual (`Narrative`, `Scorecard`, `ScriptVisual`).
    var onSaveAnnotation: ((String, String, String?) -> Void)? = nil
    /// Phase O (O1-03): Chuyển visual Q&A thành visual chuẩn kèm các trường đã phân tích.
    var onConvertQnA: ((String, QnAParsedIntent) -> Void)? = nil

    /// Khung tạm của các visual đang bị kéo (chỉ chế độ Sửa).
    @State private var preview = CanvasPreview()
    @FocusState private var canvasFocused: Bool

    private var isEditing: Bool { editMode && editor != nil }

    var body: some View {
        GeometryReader { geo in
            let margin = DS.Space.lg
            let fit = max(0.05, min((geo.size.width - margin * 2) / page.width,
                                    (geo.size.height - margin * 2) / page.height))
            let fitW = max(0.05, (geo.size.width - margin * 2) / page.width)
            let scale = zoom ?? (fitsWidth ? fitW : fit)
            ScrollView([.horizontal, .vertical]) {
                canvas(scale: scale)
                    .padding(margin)
                    .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                    // Bấm ra ngoài trang: bỏ chọn visual và lựa chọn điểm dữ liệu.
                    .contentShape(Rectangle())
                    .onTapGesture { deselect() }   // biHover-exempt: nền trang, bấm để bỏ chọn
            }
            .scrollDisabled(zoom == nil && !fitsWidth)
            .onScrollGeometryChange(for: CGRect.self) { scroll in
                CGRect(origin: scroll.contentOffset, size: scroll.containerSize)
            } action: { _, visible in
                reportViewport(visible, scale: scale, margin: margin)
            }
            .onAppear { onScale(scale); reportViewport(nil, scale: scale, margin: margin, container: geo.size) }
            .onChange(of: scale) { _, value in onScale(value) }
            .overlay(alignment: .top) { lockedBanner }
        }
        .background(wallpaperLayer)
        .focusable(isEditing)
        .focused($canvasFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .escape], phases: [.down, .repeat]) { press in
            handleKey(press)
        }
        // Xoá, chép, dán qua menu Sửa chuẩn (⌫, ⌘C, ⌘V) khi canvas đang lấy tiêu điểm ở chế độ Sửa.
        .onDeleteCommand {
            guard isEditing, let editor else { return }
            editor.delete(editor.selection)
            selectedVisual = editor.primary
        }
        // NB-003: thiếu `onCutCommand` thì ⌘X bị mục Cut chuẩn (đang vô hiệu vì không có `NSText`) chiếm trước nút ⌘X của `EditCommands`.
        .onCutCommand {
            guard isEditing, let editor, !editor.selection.isEmpty else { return [] }
            editor.cut()
            selectedVisual = editor.primary
            return [NSItemProvider(object: "BI Pro: visual" as NSString)]
        }
        .onCopyCommand {
            guard isEditing, let editor, !editor.selection.isEmpty else { return [] }
            editor.copy()
            return [NSItemProvider(object: "BI Pro: visual" as NSString)]
        }
        .onPasteCommand(of: [.plainText]) { _ in
            guard isEditing, let editor else { return }
            editor.paste()
            selectedVisual = editor.primary
        }
        .onChange(of: editMode) { _, on in canvasFocused = on }
        .onAppear { canvasFocused = isEditing }
    }

    @ViewBuilder private var lockedBanner: some View {
        if isEditing, let message = editor?.lockedReason {
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(.regularMaterial))
                .overlay(Capsule().strokeBorder(Color.black.opacity(0.08)))
                .padding(.top, 8)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard isEditing, let editor else { return .ignored }
        let big = press.modifiers.contains(.shift)
        let step = big ? LayoutGeometry.nudgeBig : LayoutGeometry.nudge
        switch press.key {
        case .leftArrow: editor.move(editor.selection, dx: -step, dy: 0, snap: false, coalescing: true)
        case .rightArrow: editor.move(editor.selection, dx: step, dy: 0, snap: false, coalescing: true)
        case .upArrow: editor.move(editor.selection, dx: 0, dy: -step, snap: false, coalescing: true)
        case .downArrow: editor.move(editor.selection, dx: 0, dy: step, snap: false, coalescing: true)
        case .escape: deselect()
        default: return .ignored
        }
        return .handled
    }

    private func reportViewport(_ visible: CGRect?, scale: Double, margin: Double, container: CGSize? = nil) {
        guard zoom != nil else { onViewport(nil); return }   // vừa trang: nhìn thấy cả trang
        let size = visible?.size ?? container ?? .zero
        let rect = CanvasViewport.visibleRect(offset: visible?.origin ?? .zero, container: size,
                                              pageSize: CGSize(width: page.width, height: page.height), scale: scale, margin: margin)
        onViewport(rect)
    }

    private func deselect() {
        selectedVisual = nil
        editor?.clearSelection()
        interaction?.clearSelection(page: page)
    }

    private func isHidden(_ visual: ReportVisual) -> Bool { interaction?.isHidden(visual) ?? visual.isHidden }

    @ViewBuilder private func visualsLayer(scale: Double) -> some View {
        pageBackground
            .axID(AXID.canvasPage)
            .onTapGesture { deselect() }   // biHover-exempt: nền trang, bấm để bỏ chọn
        ForEach(page.visuals.filter { !isHidden($0) }) { visual in
            let a11y = VisualAccessibilitySummary.describe(
                visual: visual,
                data: interaction?.loadedDataViews[visual.id],
                slicerSelectedCount: interaction?.state(for: page).slicers[visual.id]?.selection.paths.count ?? 0,
                language: AppPreferences.shared.effectiveLanguage
            )
            // Container dựng một lần ở đây; `PositionedVisual` chỉ đọc khung tạm nên kéo/đổi cỡ không dựng lại các visual khác.
            let container = VisualContainerView(
                workspace: workspace, page: page, visual: visual, interaction: interaction,
                navigate: navigate,
                onExportCSV: onExportCSV.map { handler in { view in handler(visual, view) } },
                onSaveAnnotation: onSaveAnnotation.map { save in { name, val in save(visual.id, name, val) } },
                onConvertQnA: onConvertQnA.map { convert in { intent in convert(visual.id, intent) } }
            )
            PositionedVisual(
                preview: preview, id: visual.id, base: CGRect(x: visual.x, y: visual.y, width: visual.width, height: visual.height),
                blocksHits: isEditing && editor?.isFormatPainterActive == true, isEditing: isEditing,
                showHandles: !isEditing && selectedVisual == visual.id, scale: scale,
                label: a11y.label, value: a11y.value, hint: a11y.hint,
                onTap: {
                    if isEditing, let editor {
                        let extend = NSEvent.modifierFlags.contains(.shift)
                        editor.select(visual.id, extend: extend)
                        selectedVisual = editor.primary
                        canvasFocused = true
                    } else {
                        selectedVisual = visual.id
                    }
                },
                container: container,
                isSelected: selectedVisual == visual.id || (isEditing && editor?.selection.contains(visual.id) == true)
            )
        }
    }

    private func canvas(scale: Double) -> some View {
        ZStack(alignment: .topLeading) {
            if isEditing, let editor {
                // Lớp sửa bao các visual: cử chỉ kéo phải nằm trên cha của chúng mới nhận cú kéo thân visual.
                EditCanvasOverlay(editor: editor, page: page, scale: scale, isHidden: isHidden, preview: preview,
                                  onSelectionChange: { selectedVisual = editor.primary },
                                  onInteract: { canvasFocused = true }) {
                    visualsLayer(scale: scale)
                }
            } else {
                visualsLayer(scale: scale)
            }
            if isEditing && AppPreferences.shared.showGridlines {
                CanvasGridlinesOverlay(
                    pageSize: CGSize(width: page.width, height: page.height),
                    step: CGFloat(max(8, AppPreferences.shared.gridSize) * 2)
                )
                .allowsHitTesting(false)
            }
        }
        .frame(width: page.width, height: page.height, alignment: .topLeading)
        .clipped()
        // Reports are authored for a light canvas regardless of the app appearance.
        .environment(\.colorScheme, .light)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: page.width * scale, height: page.height * scale, alignment: .topLeading)
        .tileElevation()
    }

    private var wallpaperLayer: some View {
        let wpColor = workspace.theme.color(page.objects.color("outspace", "color"))
        let wpOpacity = page.objects.opacity("outspace")
        let wpImgName = page.objects.raw("outspace", "image")?["image"]?["url"]?["expr"]?["ResourcePackageItem"]?["ItemName"]?.string
        let wpScaling = page.objects.raw("outspace", "image")?["image"]?["scaling"]?["expr"]?["Literal"]?["Value"]?.string
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'")) } ?? "Fit"
        return ZStack {
            DS.Palette.canvasWell
            if let wpColor {
                wpColor.opacity(wpOpacity)
            }
            if let wpImgName, let img = workspace.image(named: wpImgName) {
                pageBackgroundImageView(img, scaling: wpScaling)
                    .opacity(wpOpacity)
            }
        }
    }

    private var pageBackground: some View {
        let color = workspace.theme.color(page.objects.color("background", "color"))
            ?? workspace.theme.background.flatMap(Color.init(hex:)) ?? DS.Palette.documentPaper
        let opacity = page.objects.opacity("background")
        let imgName = page.objects.raw("background", "image")?["image"]?["url"]?["expr"]?["ResourcePackageItem"]?["ItemName"]?.string
        let scaling = page.objects.raw("background", "image")?["image"]?["scaling"]?["expr"]?["Literal"]?["Value"]?.string
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'")) } ?? "Fit"
        return ZStack {
            Rectangle().fill(DS.Palette.documentPaper)
            Rectangle().fill(color.opacity(opacity))
            if let imgName, let img = workspace.image(named: imgName) {
                pageBackgroundImageView(img, scaling: scaling)
                    .opacity(opacity)
            }
        }
    }

    @ViewBuilder
    private func pageBackgroundImageView(_ image: NSImage, scaling: String) -> some View {
        switch scaling {
        case "Fill":
            Image(nsImage: image).resizable().scaledToFill()
        case "Fit":
            Image(nsImage: image).resizable().scaledToFit()
        default:
            Image(nsImage: image).resizable().scaledToFit()
                .frame(maxWidth: image.size.width, maxHeight: image.size.height)
        }
    }
}

/// Toán học đổ bóng container chuẩn Power BI (`angle`, `shadowDistance`, `shadowBlur`, `transparency`).
struct VisualDropShadowGeometry: Equatable, Sendable {
    let enabled: Bool
    let color: Color
    let opacity: Double
    let radius: CGFloat
    let offsetX: CGFloat
    let offsetY: CGFloat

    static func compute(
        enabled: Bool,
        color: Color = .black,
        transparency: Double = 85,
        blur: Double = 8,
        spread: Double = 0,
        distance: Double = 2,
        angleDegrees: Double = 90
    ) -> VisualDropShadowGeometry {
        let clampedTrans = min(100, max(0, transparency))
        let rad = angleDegrees * .pi / 180.0
        return VisualDropShadowGeometry(
            enabled: enabled,
            color: color,
            opacity: max(0.0, 1.0 - clampedTrans / 100.0),
            radius: CGFloat(max(0, (blur + spread) * 0.5)),
            offsetX: CGFloat(cos(rad) * distance),
            offsetY: CGFloat(sin(rad) * distance)
        )
    }

    static func from(container: ObjectProperties, theme: ReportTheme) -> VisualDropShadowGeometry {
        let enabled = container.bool("dropShadow", "show") ?? false
        let color = theme.color(container.color("dropShadow", "color")) ?? .black
        let transparency = container.number("dropShadow", "transparency") ?? 85
        let blur = container.number("dropShadow", "shadowBlur") ?? 8
        let spread = container.number("dropShadow", "shadowSpread") ?? 0
        let distance = container.number("dropShadow", "shadowDistance") ?? 2
        let angle = container.number("dropShadow", "angle") ?? 90
        return compute(enabled: enabled, color: color, transparency: transparency, blur: blur, spread: spread, distance: distance, angleDegrees: angle)
    }
}

/// The container chrome Power BI draws around every visual: background, border, title, padding.
struct VisualContainerView: View {
    let workspace: Workspace
    let page: ReportPage
    let visual: ReportVisual
    var interaction: ReportInteraction?
    let navigate: (String) -> Void
    var preloaded: LiveVisualData? = nil
    var isExporting: Bool = false
    var onExportCSV: ((DataView) -> Void)? = nil
    var onSaveAnnotation: ((String, String?) -> Void)? = nil
    var onConvertQnA: ((QnAParsedIntent) -> Void)? = nil

    private var container: ObjectProperties { visual.containerObjects }
    private var theme: ReportTheme { workspace.theme }

    /// Decorative visuals default to no background/title; data visuals default to both.
    private var isDecorative: Bool {
        ["textbox", "image", "shape", "basicShape", "actionButton", "pageNavigator", "bookmarkNavigator"].contains(visual.type)
    }

    var body: some View {
        let radius = CGFloat(container.number("border", "radius") ?? 0)
        let shadow = VisualDropShadowGeometry.from(container: container, theme: theme)
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title.text)
                    .font(title.font)
                    .foregroundStyle(title.color)
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: title.alignment, vertical: .center))
                    .lineLimit(title.wrap ? nil : 1)
                    .multilineTextAlignment(title.alignment == .center ? .center : (title.alignment == .trailing ? .trailing : .leading))
            }
            if let subTitle {
                Text(subTitle.text)
                    .font(.system(size: subTitle.size))
                    .foregroundStyle(subTitle.color)
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: title?.alignment ?? .leading, vertical: .center))
                    .lineLimit(2)
            }
            if container.bool("divider", "show") == true {
                Rectangle()
                    .fill(theme.color(container.color("divider", "color")) ?? Color.gray.opacity(0.28))
                    .frame(height: 1)
                    .padding(.vertical, 2)
            }
            VisualContentView(workspace: workspace, page: page, visual: visual, interaction: interaction,
                              navigate: navigate, preloaded: preloaded, isExporting: isExporting,
                              onExportCSV: onExportCSV, onSaveAnnotation: onSaveAnnotation, onConvertQnA: onConvertQnA)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(padding)
        .background {
            if container.bool("background", "show") ?? !isDecorative {
                RoundedRectangle(cornerRadius: radius)
                    .fill((theme.color(container.color("background", "color")) ?? .white)
                        .opacity(container.opacity("background")))
            }
        }
        .overlay {
            if container.bool("border", "show") ?? false {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(theme.color(container.color("border", "color")) ?? Color.gray.opacity(0.4),
                                  lineWidth: CGFloat(container.number("border", "width") ?? 1))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .shadow(
            color: shadow.enabled ? shadow.color.opacity(shadow.opacity) : .clear,
            radius: shadow.radius,
            x: shadow.offsetX,
            y: shadow.offsetY
        )
    }

    private var padding: EdgeInsets {
        let fallback: CGFloat = isDecorative ? 0 : 6
        func edge(_ name: String) -> CGFloat { container.number("padding", name).map { CGFloat($0) } ?? fallback }
        return EdgeInsets(top: edge("top"), leading: edge("left"), bottom: edge("bottom"), trailing: edge("right"))
    }

    private struct Title {
        var text: String
        var size: CGFloat
        var color: Color
        var bold: Bool
        var fontFamily: String?
        var wrap: Bool
        var alignment: HorizontalAlignment

        var font: Font {
            if let family = fontFamily?.trimmingCharacters(in: CharacterSet(charactersIn: "'\" ")), !family.isEmpty {
                let first = family.split(separator: ",").first.map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "'\" ")) } ?? family
                if first.lowercased().contains("georgia") {
                    return .custom("Georgia", size: size).weight(bold ? .bold : .semibold)
                }
            }
            return .system(size: size, weight: bold ? .bold : .semibold)
        }
    }

    private struct SubTitle {
        var text: String
        var size: CGFloat
        var color: Color
    }

    private var subTitle: SubTitle? {
        guard container.bool("subTitle", "show") == true,
              let text = container.string("subTitle", "text"), !text.isEmpty else { return nil }
        return SubTitle(
            text: text,
            size: ReportUnits.pixels(fromPoints: container.number("subTitle", "fontSize") ?? 10),
            color: theme.color(container.color("subTitle", "fontColor")) ?? DS.Palette.paperSecondaryLabel
        )
    }

    private var title: Title? {
        let show = container.bool("title", "show") ?? (!isDecorative && !["card", "cardVisual", "slicer", "multiRowCard", "kpi"].contains(visual.type))
        guard show else { return nil }
        let text = container.string("title", "text") ?? defaultTitle
        guard !text.isEmpty else { return nil }
        return Title(text: text,
                     size: ReportUnits.pixels(fromPoints: container.number("title", "fontSize") ?? 12),
                     color: theme.color(container.color("title", "fontColor")) ?? theme.foregroundColor,
                     bold: container.bool("title", "bold") ?? false,
                     fontFamily: container.string("title", "fontFamily"),
                     wrap: container.bool("title", "titleWrap") ?? true,
                     alignment: HorizontalAlignment(reportAlignment: container.string("title", "alignment")))
    }

    private var defaultTitle: String { Self.defaultTitle(visual.fields) }

    /// Power BI's automatic title: "<values> theo <categories>". Trường danh mục có cờ `active` (phân cấp, drill) thì chỉ kể cấp đang
    /// hiện, như Desktop ghi "Sum of Amount by Year" cho phân cấp ngày vừa thả (VM-F11b, ảnh b6; T038).
    static func defaultTitle(_ fields: [ReportField]) -> String {
        let categoryRoles: Set = ["Category", "Rows", "Axis", "Legend", "Series", "Group"]
        let values = fields.filter { !categoryRoles.contains($0.role) && $0.role != "Tooltips" }.map(\.label)
        var categories = fields.filter { categoryRoles.contains($0.role) }
        for role in Set(categories.map(\.role)) where categories.contains(where: { $0.role == role && $0.active != nil }) {
            categories.removeAll { $0.role == role && $0.active != true }
        }
        let v = values.joined(separator: biN(" và ", " and "))
        return categories.isEmpty ? v : "\(v)\(biN(" theo ", " by "))\(categories.map(\.label).joined(separator: biN(" và ", " and ")))"
    }
}

/// The inside of a visual.
struct VisualContentView: View {
    let workspace: Workspace
    let page: ReportPage
    let visual: ReportVisual
    var interaction: ReportInteraction?
    let navigate: (String) -> Void
    var preloaded: LiveVisualData? = nil
    var isExporting: Bool = false
    var onExportCSV: ((DataView) -> Void)? = nil
    var onSaveAnnotation: ((String, String?) -> Void)? = nil
    var onConvertQnA: ((QnAParsedIntent) -> Void)? = nil

    /// Loại visual có renderer số thật (gói G). Còn lại giữ bản giữ chỗ.
    static let liveTypes: Set<String> = [
        "card", "cardVisual", "multiRowCard", "kpi", "gauge",
        "slicer", "advancedSlicerVisual", "listSlicer", "textSlicer",
        "pivotTable", "matrix", "tableEx", "table",
        "clusteredBarChart", "barChart", "stackedBarChart", "hundredPercentStackedBarChart",
        "clusteredColumnChart", "stackedColumnChart", "columnChart", "hundredPercentStackedColumnChart",
        "lineChart", "lineClusteredColumnComboChart", "lineStackedColumnComboChart",
        "scatterChart", "donutChart", "pieChart", "treemap", "shapeMap", "map", "filledMap",
        "azureMap", "esriVisual", "ganttChart", "heatMap",
        "accessibleTable", "animatedNumber", "realTimeLineChart", "filterSlicer",
        "pythonVisual", "scriptVisual",
        "areaChart", "stackedAreaChart", "hundredPercentStackedAreaChart", "ribbonChart", "waterfallChart", "funnel",
    ]

    var body: some View {
        // Custom visual (gói nhúng, nhập trong phiên, hoặc chỉ tên AppSource) đi đường visual dữ liệu (đợt 022).
        let isCustom = workspace.customVisuals[visual.type] != nil || CustomVisualRegistry.package(visual.type) != nil
            || workspace.publicCustomVisualGUIDs.contains(visual.type)
        if isCustom, !(interaction?.isAvailable ?? false),
           let package = workspace.customVisuals[visual.type] ?? CustomVisualRegistry.package(visual.type) {
            // Báo cáo chưa có mô hình (báo cáo trống): visual vẫn chạy, với `dataViews` rỗng.
            CustomVisualHostView(package: package, dataViewJSON: "null", palette: workspace.theme.dataColors)
        } else if let interaction, interaction.isAvailable, Self.liveTypes.contains(visual.type) || isCustom {
            LiveVisualView(workspace: workspace, page: page, visual: visual, interaction: interaction,
                           navigate: navigate, preloaded: preloaded, isExporting: isExporting,
                           onExportCSV: onExportCSV, onSaveAnnotation: onSaveAnnotation)
        } else {
            staticContent
        }
    }

    @ViewBuilder
    private var staticContent: some View {
        switch visual.type {
        case "textbox":
            TextboxVisual(visual: visual, theme: workspace.theme)
        case "image":
            ImageVisual(workspace: workspace, visual: visual)
        case "shape", "basicShape":
            ShapeVisual(visual: visual, theme: workspace.theme)
        case "actionButton":
            ActionButtonVisual(workspace: workspace, page: page, visual: visual, interaction: interaction, navigate: navigate)
        case "pageNavigator":
            PageNavigatorVisual(workspace: workspace, pages: interaction?.visiblePages, currentPage: page.id, navigate: navigate)
        case "bookmarkNavigator":
            BookmarkNavigatorVisual(workspace: workspace, interaction: interaction, navigate: navigate)
        case "decompositionTreeVisual":
            if let interaction {
                DecompositionTreeVisualView(workspace: workspace, page: page, visual: visual, interaction: interaction)
            } else {
                ChartPlaceholder(visual: visual, theme: workspace.theme)
            }
        case "aiNarratives", "narrative":
            if let interaction {
                NarrativeVisualView(
                    workspace: workspace, page: page, visual: visual, interaction: interaction,
                    onSaveSpec: onSaveAnnotation.map { save in { spec in save(NarrativeSpec.annotationName, spec.encodedJSON()) } }
                )
            } else {
                TextboxVisual(visual: visual, theme: workspace.theme)
            }
        case "keyDriversVisual", "keyInfluencers":
            if let interaction {
                KeyInfluencersVisualView(workspace: workspace, page: page, visual: visual, interaction: interaction)
            } else {
                ChartPlaceholder(visual: visual, theme: workspace.theme)
            }
        case "qnaVisual":
            if let interaction {
                QnAVisualView(workspace: workspace, visual: visual, interaction: interaction, onConvertToVisual: onConvertQnA)
            } else {
                ChartPlaceholder(visual: visual, theme: workspace.theme)
            }
        case "scorecard":
            ScorecardVisualView(
                visual: visual, theme: workspace.theme,
                onSaveSpec: onSaveAnnotation.map { save in { spec in save(ScorecardSpec.annotationName, spec.encodedJSON()) } }
            )
        case "rdlVisual":
            RdlCompatibilityView(visual: visual, theme: workspace.theme)
        case "pythonVisual", "scriptVisual":
            ScriptVisualView(
                visual: visual, tableData: nil, theme: workspace.theme, interactive: !isExporting,
                onSaveSpec: onSaveAnnotation.map { save in { spec in save(ScriptVisualSpec.annotationName, spec.encodedJSON()) } }
            )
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
}

// MARK: - Static visuals (fully rendered)

struct TextboxVisual: View {
    let visual: ReportVisual
    let theme: ReportTheme

    var body: some View {
        let paragraphs = visual.objects.raw("general", "paragraphs")?.array ?? []
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                let alignment = paragraph["horizontalTextAlignment"]?.string
                Text(attributed(paragraph))
                    .multilineTextAlignment(TextAlignment(reportAlignment: alignment))
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: HorizontalAlignment(reportAlignment: alignment), vertical: .top))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func attributed(_ paragraph: JSONValue) -> AttributedString {
        var result = AttributedString()
        for run in paragraph["textRuns"]?.array ?? [] {
            var piece = AttributedString(run["value"]?.string ?? "")
            let style = run["textStyle"]
            let size = ReportUnits.fontSize(style?["fontSize"]?.string) ?? ReportUnits.pixels(fromPoints: 11)
            let weight: Font.Weight = (style?["fontWeight"]?.string).map { $0 == "bold" || (Int($0) ?? 400) >= 600 ? .bold : .regular } ?? .regular
            var font = Font.system(size: size, weight: weight)
            if style?["fontStyle"]?.string == "italic" { font = font.italic() }
            piece.font = font
            piece.foregroundColor = style?["color"]?.string.flatMap(Color.init(hex:)) ?? theme.foregroundColor
            if style?["textDecoration"]?.string == "underline" { piece.underlineStyle = .single }
            if let link = run["url"]?.string, let url = URL(string: link) { piece.link = url }
            result += piece
        }
        return result
    }
}

struct ImageVisual: View {
    let workspace: Workspace
    let visual: ReportVisual

    var body: some View {
        if let (name, scaling) = source, let image = workspace.image(named: name) {
            switch scaling {
            case "Fill":
                Image(nsImage: image).resizable().scaledToFill()
            case "Fit":
                Image(nsImage: image).resizable().scaledToFit()
            default:
                // "Normal": natural size, shrunk only if it does not fit.
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: image.size.width, maxHeight: image.size.height)
            }
        } else {
            Image(systemName: "photo").font(.largeTitle).foregroundStyle(.tertiary)
        }
    }

    /// Classic image visual: `general.imageUrl`; newer one: `image.sourceFile.image.url`.
    private var source: (String, String)? {
        let o = visual.objects
        if case .resource(let name)? = o.literal("general", "imageUrl") {
            return (name, o.string("imageScaling", "imageScalingType") ?? "Normal")
        }
        let file = o.raw("image", "sourceFile")?["image"]
        if let name = file?["url"]?["expr"]?["ResourcePackageItem"]?["ItemName"]?.string {
            return (name, file?["scaling"]?["expr"]?["Literal"]?["Value"]?.string.map { ReportLiteral(literal: $0).string ?? "Normal" } ?? "Normal")
        }
        return nil
    }
}

struct ShapeVisual: View {
    let visual: ReportVisual
    let theme: ReportTheme

    var body: some View {
        let o = visual.objects
        let fill = (theme.color(o.color("fill", "fillColor")) ?? theme.dataColor(0))
            .opacity((o.bool("fill", "show") ?? true) ? o.opacity("fill") : 0)
        let lineShow = o.bool("outline", "show") ?? o.bool("line", "show") ?? true
        let line = theme.color(o.color("outline", "lineColor") ?? o.color("line", "lineColor")) ?? theme.dataColor(0)
        let weight = CGFloat(max(1, o.number("outline", "weight") ?? o.number("line", "weight") ?? (kindIsLine(o) ? 2 : 1)))
        let kind = (o.string("shape", "tileShape") ?? o.string("general", "shapeType") ?? "rectangle")
        let round = CGFloat(o.number("shape", "roundEdge") ?? o.number("line", "roundEdge") ?? (kind.lowercased().contains("round") ? 10 : 0))
        let angle = o.number("rotation", "shapeAngle") ?? 0
        let shape = ReportGeometryShape(kind: kind, cornerRadius: round)

        Group {
            if kind.lowercased().contains("line") {
                shape.stroke(lineShow ? line : .clear, lineWidth: weight)
            } else {
                shape.fill(fill)
                    .overlay(shape.stroke(lineShow ? line : .clear, lineWidth: weight))
            }
        }
        .rotationEffect(.degrees(angle))
    }

    private func kindIsLine(_ o: ObjectProperties) -> Bool {
        (o.string("shape", "tileShape") ?? o.string("general", "shapeType") ?? "").lowercased().contains("line")
    }
}

struct ActionButtonVisual: View {
    let workspace: Workspace
    let page: ReportPage
    let visual: ReportVisual
    var interaction: ReportInteraction?
    let navigate: (String) -> Void

    var body: some View {
        let o = visual.objects
        let theme = workspace.theme
        let fill = (theme.color(o.color("fill", "fillColor")) ?? Color.gray.opacity(0.15))
            .opacity((o.bool("fill", "show") ?? true) ? o.opacity("fill") : 0)
        let outline = theme.color(o.color("outline", "lineColor")) ?? .gray
        let showOutline = o.bool("outline", "show") ?? true
        let radius = CGFloat(o.number("shape", "roundEdge") ?? 4)
        let label = (o.bool("text", "show") ?? false) ? (o.string("text", "text") ?? "") : ""
        let iconKind = (o.string("icon", "shapeType") ?? "blank").lowercased()
        let iconSymbol = Self.symbol(for: iconKind)
        let fg = theme.color(o.color("text", "fontColor")) ?? theme.foregroundColor

        Button(action: performAction) {
            HStack(spacing: 5) {
                if let iconSymbol {
                    Image(systemName: iconSymbol)
                        .font(.system(size: ReportUnits.pixels(fromPoints: o.number("text", "fontSize") ?? 12), weight: .medium))
                        .foregroundStyle(fg)
                }
                if !label.isEmpty {
                    Text(label)
                        .font(.system(size: ReportUnits.pixels(fromPoints: o.number("text", "fontSize") ?? 10),
                                      weight: (o.bool("text", "bold") ?? false) ? .bold : .regular))
                        .foregroundStyle(fg)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: radius).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius)
                .strokeBorder(showOutline ? outline : .clear, lineWidth: CGFloat(o.number("outline", "weight") ?? 1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).biHover()
        .help(actionDescription)
    }

    static func symbol(for shapeType: String) -> String? {
        switch shapeType.lowercased() {
        case "rightarrow": "arrow.right"
        case "leftarrow": "arrow.left"
        case "reset": "arrow.uturn.left"
        case "back": "arrow.left.circle"
        case "information": "info.circle"
        case "help": "questionmark.circle"
        case "bookmark": "bookmark"
        case "applyallslicers": "line.3.horizontal.decrease.circle"
        case "clearallslicers": "eraser"
        default: nil
        }
    }

    private var link: (type: String, target: String?) {
        let c = visual.containerObjects
        return (c.string("visualLink", "type") ?? "", c.string("visualLink", "navigationSection") ?? c.string("visualLink", "bookmark"))
    }

    private var actionDescription: String {
        switch link.type {
        case "PageNavigation": biN("Chuyển trang", "Switch page")
        case "Back": biN("Quay lại trang trước", "Back to previous page")
        case "Reset": biN("Đặt lại bộ lọc trang", "Reset page filters")
        case "ApplyAllSlicers": biN("Áp dụng mọi slicer", "Apply all slicers")
        case "ClearAllSlicers": biN("Xoá mọi slicer", "Clear all slicers")
        case "Bookmark": workspace.bookmarks.first { $0.id == link.target }?.displayName ?? "Bookmark"
        default: link.type
        }
    }

    private func performAction() {
        switch link.type {
        case "PageNavigation":
            if let target = link.target { navigate(target) }
        case "Back":
            if let interaction, let previous = interaction.popPreviousPage(current: page.id) {
                navigate(previous)
            }
        case "Reset":
            interaction?.resetPageInteractions(on: page)
        case "ApplyAllSlicers":
            interaction?.applyAllPendingSlicers(on: page)
        case "ClearAllSlicers":
            interaction?.clearAllSlicers(on: page)
        case "Bookmark":
            if let target = link.target, let interaction, let targetPage = interaction.applyAnyBookmark(id: target) {
                navigate(targetPage)
            }
        default:
            break
        }
    }
}

struct PageNavigatorVisual: View {
    let workspace: Workspace
    /// Trang hiện (đã sửa); nil: trang của file.
    var pages: [ReportPage]?
    let currentPage: String
    let navigate: (String) -> Void

    var body: some View {
        let accent = workspace.theme.dataColor(0)
        HStack(spacing: 6) {
            ForEach(pages ?? workspace.visiblePages) { page in
                let selected = page.id == currentPage
                Button { navigate(page.id) } label: {
                    Text(page.displayName)
                        .font(.system(size: 14, weight: selected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(selected ? Color.white : accent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? accent : Color.white.opacity(0.9)))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(accent.opacity(0.6)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).biHover()
            }
        }
    }
}

struct BookmarkNavigatorVisual: View {
    let workspace: Workspace
    var interaction: ReportInteraction?
    let navigate: (String) -> Void

    private struct Item: Identifiable {
        let id: String
        let name: String
    }

    private var items: [Item] {
        if let interaction {
            return interaction.bookmarkRows.map { Item(id: $0.id, name: $0.name) }
        }
        return workspace.bookmarks.map { Item(id: $0.id, name: $0.displayName) }
    }

    var body: some View {
        let accent = workspace.theme.dataColor(0)
        let activeID = interaction?.visibility.activeBookmarkID
        if items.isEmpty {
            HStack {
                Text(bi("Chưa có dấu trang", "No bookmarks"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.9)))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.gray.opacity(0.3)))
        } else {
            HStack(spacing: 6) {
                ForEach(items) { item in
                    let selected = item.id == activeID
                    Button {
                        if let page = interaction?.applyAnyBookmark(id: item.id) {
                            navigate(page)
                        }
                    } label: {
                        Text(item.name)
                            .font(.system(size: 13, weight: selected ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(selected ? Color.white : accent)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(RoundedRectangle(cornerRadius: 6).fill(selected ? accent : Color.white.opacity(0.9)))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(accent.opacity(0.6)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).biHover()
                }
            }
        }
    }
}

/// Selected-visual outline: 1.5 px accent with eight resize anchors (sized in screen points).
struct SelectionHandles: View {
    let scale: Double

    var body: some View {
        let line = 1.5 / scale
        let knob = 7 / scale
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Rectangle().strokeBorder(DS.Palette.accent, lineWidth: line)
                ForEach(Array([CGPoint(x: 0, y: 0), CGPoint(x: w / 2, y: 0), CGPoint(x: w, y: 0),
                               CGPoint(x: 0, y: h / 2), CGPoint(x: w, y: h / 2),
                               CGPoint(x: 0, y: h), CGPoint(x: w / 2, y: h), CGPoint(x: w, y: h)].enumerated()), id: \.offset) { _, p in
                    Circle().fill(Color.white)
                        .overlay(Circle().strokeBorder(DS.Palette.accent, lineWidth: line))
                        .frame(width: knob, height: knob)
                        .position(p)
                }
            }
        }
        .allowsHitTesting(false)
    }
}


/// Đặt một visual theo khung của nó hoặc khung tạm (kéo/đổi cỡ). View này là chỗ duy nhất của mỗi visual đọc
/// `CanvasPreview`, nên mỗi sự kiện chuột chỉ cập nhật phần khung/vị trí, không dựng lại nội dung các visual.
private struct PositionedVisual: View {
    let preview: CanvasPreview
    let id: String
    let base: CGRect
    let blocksHits: Bool
    let isEditing: Bool
    let showHandles: Bool
    let scale: Double
    let label: String
    let value: String
    let hint: String
    let onTap: () -> Void
    let container: VisualContainerView
    /// Phase J (FR-011): visual đang chọn đã có khung chọn riêng nên không vẽ viền rê chuột.
    let isSelected: Bool
    @State private var hovering = false

    var body: some View {
        let frame = preview.frames[id]
        let _ = frame == nil ? () : PerfSignpost.redraw()
        container
            .frame(width: frame.map { CGFloat($0.width) } ?? base.width, height: frame.map { CGFloat($0.height) } ?? base.height)
            .allowsHitTesting(!(isEditing && (blocksHits || !preview.frames.isEmpty)))
            .overlay {
                if showHandles { SelectionHandles(scale: scale) }
            }
            .overlay {
                // Rê chuột lên visual chưa chọn: viền xám mảnh 1 pt trên màn hình (Power BI, ảnh `06`).
                if hovering && !isSelected {
                    Rectangle().strokeBorder(DS.Palette.hoverStroke, lineWidth: 1 / max(scale, 0.1)).allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .simultaneousGesture(TapGesture().onEnded(onTap))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityHint(hint)
            .axID(AXID.canvasVisual(id))
            .offset(x: frame.map { CGFloat($0.x) } ?? base.minX, y: frame.map { CGFloat($0.y) } ?? base.minY)
    }
}

/// Lớp lưới chấm mảnh phủ lên canvas khi bật `Xem ▸ Đường lưới` (không ảnh hưởng PBIX hay xuất PDF/PNG).
private struct CanvasGridlinesOverlay: View {
    let pageSize: CGSize
    let step: CGFloat

    var body: some View {
        Canvas { context, size in
            let s = max(8, step)
            var path = Path()
            var y: CGFloat = s
            while y < size.height {
                var x: CGFloat = s
                while x < size.width {
                    path.addRect(CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5))
                    x += s
                }
                y += s
            }
            context.fill(path, with: .color(Color.black.opacity(0.18)))
        }
        .frame(width: pageSize.width, height: pageSize.height)
    }
}
