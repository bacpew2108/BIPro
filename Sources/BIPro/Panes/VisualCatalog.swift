import PBIXKit

/// Visual types, their gallery icons and field wells. Role keys are the PBIR `queryState` role names
/// observed in the user's reports (`Category`, `Y`, `Y2`, `Series`, `Values`, `Rows`, …).
enum VisualCatalog {
    struct Entry { let type: String; let name: String; let symbol: String }
    struct Well { let role: String; let label: String }

    static let gallery: [Entry] = [
        Entry(type: "barChart", name: "Biểu đồ thanh xếp chồng", symbol: "chart.bar.xaxis"),
        Entry(type: "columnChart", name: "Biểu đồ cột xếp chồng", symbol: "chart.bar.fill"),
        Entry(type: "clusteredBarChart", name: "Biểu đồ thanh nhóm", symbol: "text.alignleft"),
        Entry(type: "clusteredColumnChart", name: "Biểu đồ cột nhóm", symbol: "chart.bar"),
        Entry(type: "hundredPercentStackedBarChart", name: "Thanh xếp chồng 100%", symbol: "rectangle.split.3x1"),
        Entry(type: "hundredPercentStackedColumnChart", name: "Cột xếp chồng 100%", symbol: "rectangle.split.1x2"),
        Entry(type: "lineChart", name: "Biểu đồ đường", symbol: "chart.xyaxis.line"),
        Entry(type: "areaChart", name: "Biểu đồ vùng", symbol: "chart.line.uptrend.xyaxis"),
        Entry(type: "stackedAreaChart", name: "Vùng xếp chồng", symbol: "square.stack.3d.up"),
        Entry(type: "hundredPercentStackedAreaChart", name: "Vùng xếp chồng 100%", symbol: "square.stack.3d.up.fill"),
        Entry(type: "lineStackedColumnComboChart", name: "Đường và cột xếp chồng", symbol: "chart.bar.doc.horizontal"),
        Entry(type: "lineClusteredColumnComboChart", name: "Đường và cột nhóm", symbol: "chart.bar.xaxis.ascending"),
        Entry(type: "ribbonChart", name: "Biểu đồ ruy băng", symbol: "waveform.path"),
        Entry(type: "waterfallChart", name: "Biểu đồ thác nước", symbol: "chart.bar.xaxis.ascending.badge.clock"),
        Entry(type: "funnel", name: "Biểu đồ phễu", symbol: "line.3.horizontal.decrease"),
        Entry(type: "scatterChart", name: "Biểu đồ phân tán", symbol: "chart.dots.scatter"),
        Entry(type: "ganttChart", name: "Biểu đồ Gantt", symbol: "chart.bar.xaxis"),
        Entry(type: "heatMap", name: "Bản đồ nhiệt", symbol: "square.grid.3x3.topleft.filled"),
        Entry(type: "pieChart", name: "Biểu đồ tròn", symbol: "chart.pie.fill"),
        Entry(type: "donutChart", name: "Biểu đồ vành khuyên", symbol: "chart.pie"),
        Entry(type: "treemap", name: "Treemap", symbol: "square.grid.3x3.square"),
        Entry(type: "azureMap", name: "Bản đồ Azure", symbol: "mappin.and.ellipse"),
        Entry(type: "map", name: "Bản đồ", symbol: "map"),
        Entry(type: "filledMap", name: "Bản đồ tô màu", symbol: "map.fill"),
        Entry(type: "shapeMap", name: "Bản đồ hình", symbol: "globe.americas"),
        Entry(type: "esriVisual", name: "Bản đồ ArcGIS", symbol: "globe"),
        Entry(type: "gauge", name: "Đồng hồ đo", symbol: "gauge.with.dots.needle.33percent"),
        Entry(type: "cardVisual", name: "Thẻ", symbol: "rectangle.on.rectangle"),
        Entry(type: "card", name: "Thẻ (cũ)", symbol: "123.rectangle"),
        Entry(type: "animatedNumber", name: "Số động", symbol: "number.square"),
        Entry(type: "multiRowCard", name: "Thẻ nhiều hàng", symbol: "list.bullet.rectangle"),
        Entry(type: "kpi", name: "KPI", symbol: "arrow.up.right.square"),
        Entry(type: "scorecard", name: "Thẻ điểm (Scorecard)", symbol: "checklist.checked"),
        Entry(type: "slicer", name: "Slicer", symbol: "slider.horizontal.below.rectangle"),
        Entry(type: "advancedSlicerVisual", name: "Slicer nút", symbol: "square.grid.2x2"),
        Entry(type: "listSlicer", name: "Slicer danh sách", symbol: "checklist"),
        Entry(type: "textSlicer", name: "Slicer văn bản", symbol: "text.magnifyingglass"),
        Entry(type: "filterSlicer", name: "Slicer bộ lọc", symbol: "line.3.horizontal.decrease.circle"),
        Entry(type: "tableEx", name: "Bảng", symbol: "tablecells"),
        Entry(type: "accessibleTable", name: "Bảng trợ năng", symbol: "tablecells.badge.ellipsis"),
        Entry(type: "pivotTable", name: "Ma trận", symbol: "square.grid.4x3.fill"),
        Entry(type: "keyDriversVisual", name: "Nhân tố chính", symbol: "sparkles"),
        Entry(type: "decompositionTreeVisual", name: "Cây phân rã", symbol: "point.3.connected.trianglepath.dotted"),
        Entry(type: "qnaVisual", name: "Hỏi đáp Q&A", symbol: "bubble.left.and.text.bubble.right"),
        Entry(type: "aiNarratives", name: "Tường thuật thông minh", symbol: "text.alignleft"),
        Entry(type: "pythonVisual", name: "Visual Python", symbol: "p.square"),
        Entry(type: "scriptVisual", name: "Visual R", symbol: "r.square"),
        Entry(type: "realTimeLineChart", name: "Biểu đồ đường trực tiếp", symbol: "waveform.path.ecg"),
        Entry(type: "rdlVisual", name: "Báo cáo phân trang", symbol: "doc.plaintext"),
        Entry(type: "textbox", name: "Hộp văn bản", symbol: "textformat"),
        Entry(type: "image", name: "Ảnh", symbol: "photo"),
        Entry(type: "actionButton", name: "Nút", symbol: "rectangle.and.hand.point.up.left"),
        Entry(type: "pageNavigator", name: "Điều hướng trang", symbol: "rectangle.split.3x1.fill"),
        Entry(type: "bookmarkNavigator", name: "Điều hướng bookmark", symbol: "bookmark.square"),
        Entry(type: "shape", name: "Hình", symbol: "square.on.circle"),
        Entry(type: "basicShape", name: "Hình", symbol: "square.on.circle"),
    ]

    static func entry(_ type: String) -> Entry? {
        if let direct = gallery.first(where: { $0.type == type }) { return direct }
        switch type {
        case "keyInfluencers": return gallery.first { $0.type == "keyDriversVisual" }
        case "narrative": return gallery.first { $0.type == "aiNarratives" }
        case "stackedBarChart": return gallery.first { $0.type == "barChart" }
        case "stackedColumnChart": return gallery.first { $0.type == "columnChart" }
        case "table": return gallery.first { $0.type == "tableEx" }
        case "matrix": return gallery.first { $0.type == "pivotTable" }
        default: return nil
        }
    }
    @MainActor static func name(_ type: String) -> String { ui(entry(type)?.name ?? type) }
    static func symbol(_ type: String) -> String { entry(type)?.symbol ?? "square.dashed" }

    /// `shape`/`basicShape`, `barChart`/`stackedBarChart`, `columnChart`/`stackedColumnChart`, `keyDriversVisual`/`keyInfluencers`, `aiNarratives`/`narrative` share gallery slots.
    static func matches(_ visualType: String, _ galleryType: String) -> Bool {
        visualType == galleryType
            || (visualType == "basicShape" && galleryType == "shape")
            || (visualType == "stackedBarChart" && galleryType == "barChart")
            || (visualType == "stackedColumnChart" && galleryType == "columnChart")
            || ((visualType == "keyInfluencers" || visualType == "keyDriversVisual") && (galleryType == "keyInfluencers" || galleryType == "keyDriversVisual"))
            || ((visualType == "narrative" || visualType == "aiNarratives") && (galleryType == "narrative" || galleryType == "aiNarratives"))
    }

    @MainActor static func displayTitle(_ visual: ReportVisual) -> String {
        if let title = visual.containerObjects.string("title", "text"), !title.isEmpty { return title }
        if let text = visual.objects.raw("general", "paragraphs")?.array.first?["textRuns"]?.array.first?["value"]?.string, !text.isEmpty {
            return text
        }
        if !visual.fields.isEmpty { return visual.fields.prefix(2).map(\.label).joined(separator: ", ") }
        return name(visual.type)
    }

    static func wells(for visual: ReportVisual) -> [Well] {
        let t = visual.type
        // Custom visual (đợt 022, T029): một ô cho mỗi `dataRoles` của gói, nhãn theo `displayName`; không thêm ô Tooltips
        // (gói không khai báo thì Desktop không có ô đó) `[SUY ĐOÁN]`.
        if let package = CustomVisualRegistry.package(t) {
            var wells = package.dataRoles.map { Well(role: $0.name, label: $0.displayName) }
            for role in visual.fields.map(\.role) where !wells.contains(where: { $0.role == role }) { wells.append(Well(role: role, label: role)) }
            return wells
        }
        var wells: [Well]
        switch t {
        case "decompositionTreeVisual":
            wells = [Well(role: "Analyze", label: biN("Phân tích", "Analyze")), Well(role: "ExplainBy", label: biN("Giải thích theo", "Explain by"))]
        case "keyDriversVisual", "keyInfluencers":
            wells = [Well(role: "Target", label: biN("Phân tích", "Analyze")),
                     Well(role: "ExplainBy", label: biN("Giải thích theo", "Explain by")),
                     Well(role: "Details", label: biN("Mở rộng theo", "Expand by"))]
        case "aiNarratives", "narrative":
            wells = [Well(role: "Values", label: biN("Giá trị", "Values"))]
        case "ganttChart":
            wells = [Well(role: "Task", label: biN("Tác vụ", "Task")),
                     Well(role: "StartDate", label: biN("Ngày bắt đầu", "Start date")),
                     Well(role: "EndDate", label: biN("Ngày kết thúc", "End date")),
                     Well(role: "Progress", label: biN("Tiến độ", "Progress")),
                     Well(role: "Category", label: biN("Danh mục", "Category")),
                     Well(role: "Columns", label: biN("Cột phụ", "Columns"))]
        case "heatMap":
            wells = [Well(role: "Category", label: biN("Hàng (Danh mục)", "Rows")),
                     Well(role: "Series", label: biN("Cột (Chuỗi)", "Columns")),
                     Well(role: "Y", label: biN("Giá trị màu", "Values"))]
        case "azureMap":
            wells = [Well(role: "Category", label: biN("Vị trí", "Location")),
                     Well(role: "Y", label: biN("Vĩ độ", "Latitude")),
                     Well(role: "X", label: biN("Kinh độ", "Longitude")),
                     Well(role: "Series", label: biN("Chú giải", "Legend")),
                     Well(role: "Size", label: biN("Kích thước", "Size")),
                     Well(role: "PathID", label: biN("Mã tuyến", "Path ID")),
                     Well(role: "PointOrder", label: biN("Thứ tự điểm", "Point order"))]
        case "esriVisual":
            wells = [Well(role: "Category", label: biN("Vị trí", "Location")),
                     Well(role: "Y", label: biN("Vĩ độ", "Latitude")),
                     Well(role: "X", label: biN("Kinh độ", "Longitude")),
                     Well(role: "Size", label: biN("Kích thước", "Size")),
                     Well(role: "Series", label: biN("Màu", "Color"))]
        case "qnaVisual", "scorecard":
            wells = []
        case "pythonVisual", "scriptVisual":
            wells = [Well(role: "Values", label: biN("Giá trị (dataset)", "Values"))]
        case "rdlVisual":
            wells = [Well(role: "parameterValues", label: biN("Tham số báo cáo", "Parameters"))]
        case "realTimeLineChart":
            wells = [Well(role: "Category", label: "Trục X"), Well(role: "Y", label: "Trục Y"), Well(role: "Series", label: "Chú giải")]
        case "animatedNumber":
            wells = [Well(role: "Values", label: "Field")]
        case "accessibleTable":
            wells = [Well(role: "Values", label: "Cột")]
        case "filterSlicer":
            wells = [Well(role: "Values", label: "Field")]
        case _ where t.contains("Combo"):
            wells = [Well(role: "Category", label: "Trục X"), Well(role: "Y", label: "Trục Y (cột)"),
                     Well(role: "Y2", label: "Trục Y (đường)"), Well(role: "Series", label: "Chú giải cột")]
        case _ where t.hasSuffix("BarChart") || t == "barChart":
            wells = [Well(role: "Category", label: "Trục Y"), Well(role: "Y", label: "Trục X"), Well(role: "Series", label: "Chú giải"),
                     Well(role: "Rows", label: biN("Biểu đồ chia nhỏ", "Small multiples"))]
        case "waterfallChart":
            wells = [Well(role: "Category", label: "Trục X"), Well(role: "Breakdown", label: "Chia nhỏ"), Well(role: "Y", label: "Trục Y")]
        case "funnel":
            wells = [Well(role: "Category", label: "Danh mục"), Well(role: "Y", label: "Giá trị")]
        case "ribbonChart":
            wells = [Well(role: "Category", label: "Trục X"), Well(role: "Y", label: "Trục Y"), Well(role: "Series", label: "Chú giải")]
        case _ where t.hasSuffix("ColumnChart") || t == "columnChart":
            wells = [Well(role: "Category", label: "Trục X"), Well(role: "Y", label: "Trục Y"), Well(role: "Series", label: "Chú giải"),
                     Well(role: "Rows", label: biN("Biểu đồ chia nhỏ", "Small multiples"))]
        case "lineChart", "areaChart", "stackedAreaChart", "hundredPercentStackedAreaChart":
            wells = [Well(role: "Category", label: "Trục X"), Well(role: "Y", label: "Trục Y"),
                     Well(role: "Y2", label: "Trục Y phụ"), Well(role: "Series", label: "Chú giải"),
                     Well(role: "Rows", label: biN("Biểu đồ chia nhỏ", "Small multiples"))]
        case "donutChart", "pieChart":
            wells = [Well(role: "Category", label: "Chú giải"), Well(role: "Y", label: "Giá trị"), Well(role: "Series", label: "Chi tiết")]
        case "treemap":
            wells = [Well(role: "Group", label: "Danh mục"), Well(role: "Details", label: "Chi tiết"), Well(role: "Values", label: "Giá trị")]
        case "cardVisual":
            wells = [Well(role: "Data", label: "Dữ liệu")]
        case "card", "multiRowCard":
            wells = [Well(role: visual.fields.first?.role ?? "Values", label: "Field")]
        case "slicer", "advancedSlicerVisual", "listSlicer", "textSlicer":
            wells = [Well(role: "Values", label: "Field")]
        case "tableEx":
            wells = [Well(role: "Values", label: "Cột")]
        case "pivotTable":
            wells = [Well(role: "Rows", label: "Hàng"), Well(role: "Columns", label: "Cột"), Well(role: "Values", label: "Giá trị")]
        case "shapeMap":
            wells = [Well(role: "Category", label: "Vị trí"), Well(role: "Series", label: "Chú giải"),
                     Well(role: "Value", label: "Độ bão hoà màu"), Well(role: "Tooltips", label: "Chú thích công cụ")]
        case "map":
            wells = [Well(role: "Category", label: "Vị trí"), Well(role: "Series", label: "Chú giải"), Well(role: "Size", label: "Kích thước bong bóng")]
        case "filledMap":
            wells = [Well(role: "Category", label: "Vị trí"), Well(role: "Series", label: "Chú giải"), Well(role: "Y", label: "Độ bão hoà màu")]
        case "scatterChart":
            wells = [Well(role: "Category", label: "Giá trị"), Well(role: "Series", label: "Chú giải"),
                     Well(role: "X", label: "Trục X"), Well(role: "Y", label: "Trục Y"), Well(role: "Size", label: "Kích thước")]
        case "kpi":
            wells = [Well(role: "Indicator", label: "Giá trị"), Well(role: "TrendLine", label: "Trục"), Well(role: "Goal", label: "Mục tiêu")]
        case "gauge":
            wells = [Well(role: "Y", label: "Giá trị"), Well(role: "MinValue", label: "Nhỏ nhất"),
                     Well(role: "MaxValue", label: "Lớn nhất"), Well(role: "TargetValue", label: "Mục tiêu")]
        default:
            wells = []
        }
        // Roles present on the visual but unknown to the table still get a well.
        for role in visual.fields.map(\.role) where role != "Tooltips" && !wells.contains(where: { $0.role == role }) {
            wells.append(Well(role: role, label: role))
        }
        if !wells.isEmpty, !wells.contains(where: { $0.role == "Tooltips" }) { wells.append(Well(role: "Tooltips", label: "Chú thích công cụ")) }
        return wells
    }
}

/// Display names for formatting objects and properties.
enum FormatNames {
    @MainActor static func object(_ key: String) -> String {
        let names = [
            "categoryAxis": "Trục X", "valueAxis": "Trục Y", "legend": "Chú giải", "dataPoint": "Màu dữ liệu",
            "labels": "Nhãn dữ liệu", "categoryLabels": "Nhãn danh mục", "title": "Tiêu đề", "subTitle": "Tiêu đề phụ",
            "background": "Nền", "border": "Viền", "padding": "Khoảng đệm", "dropShadow": "Đổ bóng",
            "visualHeader": "Biểu tượng tiêu đề", "visualLink": "Hành động", "general": "Chung", "data": "Dữ liệu",
            "header": "Tiêu đề slicer", "items": "Mục", "fill": "Tô màu", "outline": "Viền ngoài", "text": "Văn bản",
            "icon": "Biểu tượng", "shape": "Hình dạng", "imageScaling": "Co giãn ảnh", "lineStyles": "Kiểu đường",
            "plotArea": "Vùng vẽ", "gridlines": "Đường lưới", "columnHeaders": "Tiêu đề cột", "values": "Giá trị",
            "total": "Tổng", "grid": "Lưới", "stylePreset": "Kiểu mẫu", "visualTooltip": "Chú thích công cụ",
            "selection": "Lựa chọn", "slider": "Thanh trượt", "date": "Ngày", "numericInputStyle": "Ô nhập số",
            "zoom": "Thanh thu phóng", "ySecondaryAxis": "Trục Y phụ", "lineStyle": "Kiểu đường", "markers": "Điểm đánh dấu",
        ]
        if AppPreferences.shared.effectiveLanguage == .en {
            let en = [
                "categoryAxis": "X axis", "valueAxis": "Y axis", "legend": "Legend", "dataPoint": "Data colors",
                "labels": "Data labels", "categoryLabels": "Category labels", "title": "Title", "subTitle": "Subtitle",
                "background": "Background", "border": "Border", "padding": "Padding", "dropShadow": "Shadow",
                "visualHeader": "Visual header", "visualLink": "Action", "general": "General", "data": "Data",
                "header": "Slicer header", "items": "Items", "fill": "Fill", "outline": "Outline", "text": "Text",
                "icon": "Icon", "shape": "Shape", "imageScaling": "Image scaling", "lineStyles": "Line styles",
                "plotArea": "Plot area", "gridlines": "Gridlines", "columnHeaders": "Column headers", "values": "Values",
                "total": "Totals", "grid": "Grid", "stylePreset": "Style presets", "visualTooltip": "Tooltips",
                "selection": "Selection", "slider": "Slider", "date": "Date", "numericInputStyle": "Numeric input",
                "zoom": "Zoom slider", "ySecondaryAxis": "Secondary Y axis", "lineStyle": "Line style", "markers": "Markers",
            ]
            return en[key] ?? humanize(key)
        }
        return names[key] ?? humanize(key)
    }

    @MainActor static func property(_ key: String) -> String {
        let names = [
            "fontSize": "Cỡ chữ", "fontFamily": "Phông chữ", "fontColor": "Màu chữ", "color": "Màu", "bold": "Đậm",
            "italic": "Nghiêng", "transparency": "Độ trong suốt", "text": "Nội dung", "alignment": "Căn lề",
            "labelDisplayUnits": "Đơn vị hiển thị", "labelPrecision": "Số chữ số thập phân", "position": "Vị trí",
            "radius": "Bo góc", "width": "Độ dày", "top": "Trên", "bottom": "Dưới", "left": "Trái", "right": "Phải",
            "fill": "Màu tô", "fillColor": "Màu tô", "lineColor": "Màu đường", "weight": "Độ dày", "mode": "Kiểu",
            "type": "Loại", "bookmark": "Bookmark", "imageUrl": "Ảnh", "imageScalingType": "Co giãn",
            "verticalAlignment": "Căn dọc", "horizontalAlignment": "Căn ngang", "textSize": "Cỡ chữ",
            "showAxisTitle": "Tiêu đề trục", "labelColor": "Màu nhãn", "titleText": "Tiêu đề", "start": "Bắt đầu", "end": "Kết thúc",
        ]
        if AppPreferences.shared.effectiveLanguage == .en {
            let en = [
                "fontSize": "Text size", "fontFamily": "Font", "fontColor": "Font color", "color": "Color", "bold": "Bold",
                "italic": "Italic", "transparency": "Transparency", "text": "Text", "alignment": "Alignment",
                "labelDisplayUnits": "Display units", "labelPrecision": "Value decimal places", "position": "Position",
                "radius": "Rounded corners", "width": "Width", "top": "Top", "bottom": "Bottom", "left": "Left", "right": "Right",
                "fill": "Fill color", "fillColor": "Fill color", "lineColor": "Line color", "weight": "Weight", "mode": "Style",
                "type": "Type", "imageUrl": "Image", "imageScalingType": "Scaling",
                "verticalAlignment": "Vertical alignment", "horizontalAlignment": "Horizontal alignment", "textSize": "Text size",
                "showAxisTitle": "Axis title", "labelColor": "Label color", "titleText": "Title text", "start": "Start", "end": "End",
            ]
            if let v = en[key] { return v }
        }
        return names[key] ?? humanize(key)
    }

    static func humanize(_ key: String) -> String {
        var out = ""
        for ch in key {
            if ch.isUppercase, !out.isEmpty { out += " " }
            out.append(ch)
        }
        return out.prefix(1).uppercased() + out.dropFirst().lowercased()
    }
}
