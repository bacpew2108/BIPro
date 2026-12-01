// Hợp đồng Phase C (đợt 0, lead): định dạng của visual, đọc một lần từ `objects` thành struct có kiểu.
//
// Chỉ có những thuộc tính Nhom6 thật sự dùng (đếm ở PHASE_C_PLAN §1.2). Giá trị nil nghĩa là visual không ghi,
// renderer dùng mặc định của Power BI (ghi [SUY ĐOÁN] tại chỗ dùng nếu chưa quan sát).
//
// Màu giữ ở dạng `ReportLiteral` để renderer tự giải theo theme: `theme.color(literal)` (Formatting.swift).
// Màu lấy từ measure KHÔNG nằm ở đây theo từng điểm: mapper đã đưa vào `DataCell.fillColor/fontColor/backColor`.
// Ở đây chỉ ghi lại "thuộc tính nào lấy từ measure nào" (`measureDriven`) để bộ đọc truy vấn thêm cột IGNORE.
import Foundation
import PBIXKit

/// Đơn vị hiển thị (`labelDisplayUnits`): 0 = Tự động, 1 = Không, 1000 = K, 1e6 = M, 1e9 = bn, 1e12 = T.
enum DisplayUnits: Hashable, Sendable {
    case auto, none, thousands, millions, billions, trillions

    init(code: Double?) {
        switch code {
        case 1: self = .none
        case 1_000: self = .thousands
        case 1_000_000: self = .millions
        case 1_000_000_000: self = .billions
        case 1_000_000_000_000: self = .trillions
        default: self = .auto
        }
    }
}

/// Thuộc tính định dạng lấy giá trị từ một measure (`{"solid":{"color":{"expr":{"Measure":…}}}}` hoặc icon).
struct MeasureDrivenProperty: Hashable, Sendable {
    var object: String            // "dataPoint", "labels", "values"
    var property: String          // "fill", "color", "fontColor", "backColor", "icon"
    /// Measure mà thuộc tính áp vào (selector.metadata), ví dụ "Fact_Loan.Bad_Debt_Ratio_Count". nil = mọi giá trị.
    var target: String?
    /// Measure nguồn, ví dụ ("Fact_Loan", "NPL Group Color").
    var sourceTable: String
    var sourceMeasure: String
}

/// Thang màu (`FillRule.linearGradient2/3`) cho tô nền/chữ theo giá trị.
struct GradientRule: Hashable, Sendable {
    var property: String          // "backColor" hoặc "fontColor"
    var target: String?           // selector.metadata
    var inputTable: String
    var inputMeasure: String
    var minColor: ReportLiteral
    var midColor: ReportLiteral?
    var maxColor: ReportLiteral
    /// `nullColoringStrategy`: "asZero", "asBlank"…
    var nullStrategy: String?
}

struct DataLabelsFormat: Hashable, Sendable {
    var show: Bool?
    var fontSize: Double?
    var color: ReportLiteral?
    var bold: Bool?
    var displayUnits: DisplayUnits = .auto
    var precision: Int?
    /// Donut: `labelStyle` ("Category", "Data value", "Percent of total", "Category, data value"…).
    var labelStyle: String?
}

struct CategoryLabelsFormat: Hashable, Sendable {
    var show: Bool?
    var fontSize: Double?
    var color: ReportLiteral?
}

struct LegendFormat: Hashable, Sendable {
    var show: Bool?
    /// "Top", "Bottom", "Left", "Right", "TopCenter", "BottomCenter"…
    var position: String?
    var fontSize: Double?
}

struct ValueAxisFormat: Hashable, Sendable {
    var show: Bool?
    var showAxisTitle: Bool?
    var invertAxis: Bool?
    var start: Double?
    var end: Double?
    var displayUnits: DisplayUnits = .auto
    var precision: Int?
    var secondaryStart: Double?
    var secondaryEnd: Double?
    var secondaryDisplayUnits: DisplayUnits = .auto
    var secondaryPrecision: Int?
    /// `valueAxis.logAxisScale` (Desktop: Y-axis > Range > Logarithmic scale, VM-D17).
    var logScale: Bool?
    /// `valueAxis.roundRange` (Desktop: Y-axis > Range > Round range, mặc định bật; tắt thì trục lấy đúng miền dữ liệu, VM-D18).
    var roundRange: Bool?
}

struct CategoryAxisFormat: Hashable, Sendable {
    var show: Bool?
    var showAxisTitle: Bool?
    var fontSize: Double?
    /// "Categorical" hoặc "Scalar" (trục liên tục; line chart D1 dùng Scalar).
    var axisType: String?
}

struct ZoomFormat: Hashable, Sendable {
    var show: Bool?
}

struct LineStylesFormat: Hashable, Sendable {
    var areaShow: Bool?
}

struct DataPointFormat: Hashable, Sendable {
    /// Màu mặc định của mọi điểm (dataPoint.fill không có selector).
    var defaultFill: ReportLiteral?
    /// Độ trong suốt chung của cột/thanh/vùng (`dataPoint.fillTransparency`, 0...100).
    var fillTransparency: Double?
    /// Màu theo measure (selector chỉ có `metadata`), khoá là queryRef measure.
    var fillByMeasure: [String: ReportLiteral] = [:]
    /// Màu theo giá trị danh mục/series (selector `scopeId` = Comparison), khoá là (queryRef cột, giá trị).
    var fillByValue: [ScopedValue: ReportLiteral] = [:]
}

enum MatrixLayoutMode: String, Hashable, Sendable, CaseIterable {
    case compact = "Compact"
    case outline = "Outline"
    case tabular = "Tabular"

    init(rawLayout: String?) {
        switch rawLayout?.trimmingCharacters(in: CharacterSet(charactersIn: "'\" ")).lowercased() {
        case "outline": self = .outline
        case "tabular": self = .tabular
        default: self = .compact
        }
    }
}

struct MatrixFormat: Hashable, Sendable {
    var columnHeaderFontSize: Double?
    var rowHeaderFontSize: Double?
    var valuesFontSize: Double?
    var rowPadding: Double?
    var autoSizeColumnWidth: Bool?
    /// Độ rộng cột theo queryRef (`columnWidth` với selector.metadata).
    var columnWidths: [String: Double] = [:]
    var rowSubtotals: Bool?
    var columnSubtotals: Bool?
    /// Phase O (O3-01): đường kẻ lưới, tiêu đề hàng không cố định & 3 chế độ bố cục.
    var gridHorizontal: Bool?
    var gridVertical: Bool?
    var rowHeadersUnfrozen: Bool?
    var layoutMode: MatrixLayoutMode = .compact
}

struct SlicerFormat: Hashable, Sendable {
    /// "Dropdown", "Basic" (danh sách), "Tile"…
    var mode: String?
    var headerShow: Bool?
    var headerFontColor: ReportLiteral?
    var headerTextSize: Double?
    var itemPadding: Double?
}

/// Quy tắc định dạng có điều kiện (Rules — `expr.Conditional.Cases`, VM-V11B).
enum RuleComparisonOp: Int, Hashable, Sendable, CaseIterable {
    case equal = 0
    case greaterThan = 1
    case greaterOrEqual = 2
    case lessThan = 3
    case lessOrEqual = 4

    var symbol: String {
        switch self {
        case .equal: "="
        case .greaterThan: ">"
        case .greaterOrEqual: ">="
        case .lessThan: "<"
        case .lessOrEqual: "<="
        }
    }

    func matches(_ lhs: Double, _ rhs: Double) -> Bool {
        switch self {
        case .equal: abs(lhs - rhs) < 1e-9
        case .greaterThan: lhs > rhs
        case .greaterOrEqual: lhs >= rhs
        case .lessThan: lhs < rhs
        case .lessOrEqual: lhs <= rhs
        }
    }
}

struct ConditionalRuleCase: Hashable, Sendable {
    var minOp: RuleComparisonOp?
    var minValue: Double?
    var minIsPercent: Bool = false
    var maxOp: RuleComparisonOp?
    var maxValue: Double?
    var maxIsPercent: Bool = false
    var color: ReportLiteral
}

struct ConditionalColorRule: Hashable, Sendable {
    var property: String          // "backColor" hoặc "fontColor"
    var target: String?           // selector.metadata
    var sourceTable: String
    var sourceMeasure: String
    var cases: [ConditionalRuleCase]
    var matchingOption: Int = 1   // 1 = Values only, 2 = Values & totals, 3 = Totals only
}

/// Thanh dữ liệu (`objects.columnFormatting[].properties.dataBars`, VM-V11B).
struct DataBarRule: Hashable, Sendable {
    var target: String            // selector.metadata
    var positiveColor: ReportLiteral
    var negativeColor: ReportLiteral
    var axisColor: ReportLiteral
    var reverseDirection: Bool = false
    var hideText: Bool = false
    var totalMatchingOption: Int = 1
    var minValue: Double? = nil
    var maxValue: Double? = nil
}

enum AnalyticsLineStyle: String, Hashable, Sendable, CaseIterable {
    case dashed, solid, dotted
}

/// Đường hằng số trục Y (`objects.y1AxisReferenceLine`, VM-V11B `b2-q11.visual.json`).
struct ConstantReferenceLine: Hashable, Sendable, Identifiable {
    var id: String
    var displayName: String
    var show: Bool = true
    var value: Double
    var color: ReportLiteral? = nil
    var style: AnalyticsLineStyle = .dashed
    var transparency: Double = 0
}

/// Đường tham chiếu động (`objects.referenceLine`, `Aggregation.Function`: 1 = Average, 3 = Min, 4 = Max — VM-V11B).
enum DynamicReferenceKind: Int, Hashable, Sendable, CaseIterable {
    case average = 1
    case min = 3
    case max = 4

    var defaultDisplayName: String {
        switch self {
        case .average: "Average"
        case .min: "Min"
        case .max: "Max"
        }
    }

    @MainActor
    var title: String {
        switch self {
        case .average: bi("Trung bình", "Average")
        case .min: bi("Nhỏ nhất", "Min")
        case .max: bi("Lớn nhất", "Max")
        }
    }
}

struct DynamicReferenceLine: Hashable, Sendable, Identifiable {
    var id: String
    var displayName: String
    var show: Bool = true
    var kind: DynamicReferenceKind
    var target: String? = nil
    var color: ReportLiteral? = nil
    var style: AnalyticsLineStyle = .dashed
}

struct AnalyticsFormat: Hashable, Sendable {
    var trendShow: Bool?
    var forecastShow: Bool?
    var forecastDisplayName: String?
    /// Tham số `transform.parameters` của forecast: "Unit", "ForecastLength", "IgnoreLast", "ConfidenceLevel".
    var forecastParameters: [String: Double] = [:]
    var constantLines: [ConstantReferenceLine] = []
    var dynamicLines: [DynamicReferenceLine] = []
    /// Cấu hình Find Anomalies (`objects.anomalies`, Phase L5-07).
    var anomalies: AnomalyDetectionConfig = AnomalyDetectionConfig()
}

struct ShapeMapFormat: Hashable, Sendable {
    /// Tên tài nguyên bản đồ, ví dụ "usa.states.topo" (nằm trong `Report/StaticResources/SharedResources/Shapemaps/`).
    var mapResource: String?
    /// "albersUsa", "mercator"…
    var projection: String?
    var defaultColor: ReportLiteral?
    var defaultShow: Bool?
}

struct ScopedValue: Hashable, Sendable {
    /// "Bảng.cột", ví dụ "Dim_Loan_Profile.status_vn".
    var column: String
    var value: ReportLiteral
}

struct CardV2Format: Hashable, Sendable {
    var showImage: Bool?
    var referenceLabelTitle: String?
    var referenceLabelValue: String?
    var referenceDeltaPercent: Double?
    var showSparkline: Bool?
}

struct VisualFormat: Hashable, Sendable {
    var dataLabels = DataLabelsFormat()
    var categoryLabels = CategoryLabelsFormat()
    var legend = LegendFormat()
    var valueAxis = ValueAxisFormat()
    var categoryAxis = CategoryAxisFormat()
    var zoom = ZoomFormat()
    var lineStyles = LineStylesFormat()
    var dataPoint = DataPointFormat()
    var matrix = MatrixFormat()
    var slicer = SlicerFormat()
    var cardV2 = CardV2Format()
    var analytics = AnalyticsFormat()
    var shapeMap = ShapeMapFormat()
    var measureDriven: [MeasureDrivenProperty] = []
    var gradients: [GradientRule] = []
    var conditionalRules: [ConditionalColorRule] = []
    var dataBars: [DataBarRule] = []
    var sparklines: [SparklineSpec] = []
    var visualCalculations: [VisualCalculationSpec] = []
    var chartCF: ChartCFSpec? = nil

    init() {}

    /// Đọc từ `visual.objects`.
    init(objects o: ObjectProperties) {
        dataLabels = DataLabelsFormat(
            show: o.bool("labels", "show"), fontSize: o.number("labels", "fontSize"), color: o.color("labels", "color"),
            bold: o.bool("labels", "bold"), displayUnits: DisplayUnits(code: o.number("labels", "labelDisplayUnits")),
            precision: o.number("labels", "labelPrecision").map { Int($0) }, labelStyle: o.string("labels", "labelStyle"))
        // Donut ghi đơn vị/độ chính xác của giá trị ở object "value".
        if o.has("value") {
            dataLabels.displayUnits = DisplayUnits(code: o.number("value", "labelDisplayUnits"))
            dataLabels.precision = o.number("value", "labelPrecision").map { Int($0) } ?? dataLabels.precision
        }
        categoryLabels = CategoryLabelsFormat(
            show: o.bool("categoryLabels", "show"), fontSize: o.number("categoryLabels", "fontSize"),
            color: o.color("categoryLabels", "color"))
        legend = LegendFormat(show: o.bool("legend", "show"), position: o.string("legend", "position"),
                              fontSize: o.number("legend", "fontSize"))
        valueAxis = ValueAxisFormat(
            show: o.bool("valueAxis", "show"),
            showAxisTitle: o.bool("valueAxis", "showAxisTitle"),
            invertAxis: o.bool("valueAxis", "invertAxis"),
            start: o.number("valueAxis", "start"), end: o.number("valueAxis", "end"),
            displayUnits: DisplayUnits(code: o.number("valueAxis", "labelDisplayUnits")),
            precision: o.number("valueAxis", "labelPrecision").map { Int($0) },
            secondaryStart: o.number("valueAxis", "secStart"), secondaryEnd: o.number("valueAxis", "secEnd"),
            secondaryDisplayUnits: DisplayUnits(code: o.number("valueAxis", "secLabelDisplayUnits")),
            secondaryPrecision: o.number("valueAxis", "secLabelPrecision").map { Int($0) },
            logScale: o.bool("valueAxis", "logAxisScale"), roundRange: o.bool("valueAxis", "roundRange"))
        categoryAxis = CategoryAxisFormat(show: o.bool("categoryAxis", "show"),
                                          showAxisTitle: o.bool("categoryAxis", "showAxisTitle"),
                                          fontSize: o.number("categoryAxis", "fontSize"),
                                          axisType: o.string("categoryAxis", "axisType"))
        zoom = ZoomFormat(show: o.bool("zoom", "show"))
        lineStyles = LineStylesFormat(areaShow: o.bool("lineStyles", "areaShow"))
        matrix = MatrixFormat(
            columnHeaderFontSize: o.number("columnHeaders", "fontSize"), rowHeaderFontSize: o.number("rowHeaders", "fontSize"),
            valuesFontSize: Self.firstNumber(o, "values", "fontSize"), rowPadding: o.number("grid", "rowPadding"),
            autoSizeColumnWidth: o.bool("columnHeaders", "autoSizeColumnWidth"),
            columnWidths: Self.columnWidths(o), rowSubtotals: o.bool("subTotals", "rowSubtotals"),
            columnSubtotals: o.bool("subTotals", "columnSubtotals"),
            gridHorizontal: o.bool("grid", "gridHorizontal"),
            gridVertical: o.bool("grid", "gridVertical"),
            rowHeadersUnfrozen: o.bool("rowHeaders", "unfrozen"),
            layoutMode: MatrixLayoutMode(rawLayout: o.string("general", "layout")))
        slicer = SlicerFormat(mode: o.string("data", "mode"), headerShow: o.bool("header", "show"),
                              headerFontColor: o.color("header", "fontColor"), headerTextSize: o.number("header", "textSize"),
                              itemPadding: o.number("items", "padding"))
        cardV2 = CardV2Format(
            showImage: o.bool("cardImage", "show"),
            referenceLabelTitle: o.string("referenceLabel", "title"),
            referenceLabelValue: o.string("referenceLabel", "value"),
            referenceDeltaPercent: o.number("referenceLabel", "deltaPercent"),
            showSparkline: o.bool("referenceLabel", "showSparkline")
        )
        analytics = AnalyticsFormat(trendShow: o.bool("trend", "show"), forecastShow: o.bool("forecast", "show"),
                                    forecastDisplayName: o.string("forecast", "displayName"),
                                    forecastParameters: Self.forecastParameters(o),
                                    constantLines: Self.constantLines(o),
                                    dynamicLines: Self.dynamicLines(o),
                                    anomalies: AnomalyDetectionConfig.load(from: o))
        shapeMap = ShapeMapFormat(
            mapResource: o.raw("shape", "map")?["geoJson"]?["name"]?["expr"].flatMap { ReportLiteral(expression: $0)?.string },
            projection: o.string("shape", "projectionEnum"), defaultColor: o.color("defaultColors", "defaultColor"),
            defaultShow: o.bool("defaultColors", "defaultShow"))
        dataPoint = Self.dataPoints(o)
        dataPoint.fillTransparency = o.number("dataPoint", "fillTransparency")
        let parsedCond = Self.conditional(o)
        measureDriven = parsedCond.driven
        gradients = parsedCond.gradients
        conditionalRules = parsedCond.rules
        dataBars = Self.dataBarRules(o)
        sparklines = SparklineSpec.loadAll(from: o)
        visualCalculations = VisualCalculationSpec.loadAll(from: o)
    }

    /// Đọc đầy đủ từ `visual.objects` và `visual.annotations` chuẩn `visualContainer_2.15.0` (Sparklines, Visual Calculations, Anomalies, Chart CF).
    init(visual: ReportVisual) {
        self.init(objects: visual.objects)
        analytics.anomalies = AnomalyDetectionConfig.load(from: visual)
        sparklines = SparklineSpec.loadAll(from: visual)
        visualCalculations = VisualCalculationSpec.loadAll(from: visual)
        chartCF = ChartCFSpec.load(from: visual)
    }

    // MARK: - Đọc chi tiết

    private static func instances(_ o: ObjectProperties, _ object: String) -> [JSONValue] {
        o.json[object]?.array ?? []
    }

    /// Giá trị đầu tiên có trong mọi instance (matrix ghi fontSize của values ở instance không selector, sau instance có selector).
    private static func firstNumber(_ o: ObjectProperties, _ object: String, _ property: String) -> Double? {
        for item in instances(o, object) {
            if let n = ReportLiteral(expression: item["properties"]?[property]?["expr"])?.number { return n }
        }
        return nil
    }

    private static func columnWidths(_ o: ObjectProperties) -> [String: Double] {
        var result: [String: Double] = [:]
        for item in instances(o, "columnWidth") {
            guard let key = item["selector"]?["metadata"]?.string,
                  let n = ReportLiteral(expression: item["properties"]?["value"]?["expr"])?.number else { continue }
            result[key] = n
        }
        return result
    }

    private static func forecastParameters(_ o: ObjectProperties) -> [String: Double] {
        var result: [String: Double] = [:]
        for item in instances(o, "forecast") {
            for p in item["properties"]?["transform"]?["parameters"]?.array ?? [] {
                if let name = p["Name"]?.string, let n = ReportLiteral(expression: p)?.number { result[name] = n }
            }
        }
        return result
    }

    private static func dataPoints(_ o: ObjectProperties) -> DataPointFormat {
        var f = DataPointFormat()
        for item in instances(o, "dataPoint") {
            guard let expr = item["properties"]?["fill"]?["solid"]?["color"]?["expr"],
                  let color = ReportLiteral(expression: expr) else { continue }   // màu từ measure: xem `conditional`
            let selector = item["selector"]
            if let scope = selector?["data"]?[0]?["scopeId"]?["Comparison"],
               let entity = scope["Left"]?["Column"]?["Expression"]?["SourceRef"]?["Entity"]?.string,
               let property = scope["Left"]?["Column"]?["Property"]?.string,
               let value = ReportLiteral(expression: scope["Right"]) {
                f.fillByValue[ScopedValue(column: "\(entity).\(property)", value: value)] = color
            } else if let metadata = selector?["metadata"]?.string {
                f.fillByMeasure[metadata] = color
            } else {
                f.defaultFill = color
            }
        }
        return f
    }

    private static func measureRef(_ json: JSONValue?) -> (String, String)? {
        guard let m = json?["Measure"], let table = m["Expression"]?["SourceRef"]?["Entity"]?.string,
              let name = m["Property"]?.string else { return nil }
        return (table, name)
    }

    private static func constantLines(_ o: ObjectProperties) -> [ConstantReferenceLine] {
        var out: [ConstantReferenceLine] = []
        for (idx, item) in instances(o, "y1AxisReferenceLine").enumerated() {
            let props = item["properties"]
            let show = ReportLiteral(expression: props?["show"]?["expr"])?.bool ?? true
            let name = ReportLiteral(expression: props?["displayName"]?["expr"])?.string ?? "Constant Line \(idx + 1)"
            let value = ReportLiteral(expression: props?["value"]?["expr"])?.number ?? 0
            let color = ReportLiteral(expression: props?["lineColor"]?["solid"]?["color"]?["expr"])
            let styleRaw = ReportLiteral(expression: props?["style"]?["expr"])?.string?.lowercased() ?? "dashed"
            let style = AnalyticsLineStyle(rawValue: styleRaw) ?? .dashed
            let trans = ReportLiteral(expression: props?["transparency"]?["expr"])?.number ?? 0
            let id = item["selector"]?["id"]?.string ?? "\(idx + 1)"
            out.append(ConstantReferenceLine(id: id, displayName: name, show: show, value: value, color: color, style: style, transparency: trans))
        }
        return out
    }

    private static func dynamicLines(_ o: ObjectProperties) -> [DynamicReferenceLine] {
        var out: [DynamicReferenceLine] = []
        for (idx, item) in instances(o, "referenceLine").enumerated() {
            let props = item["properties"]
            let show = ReportLiteral(expression: props?["show"]?["expr"])?.bool ?? true
            guard let agg = props?["value"]?["expr"]?["Aggregation"],
                  let fnCode = agg["Function"]?.number.map({ Int($0) }),
                  let kind = DynamicReferenceKind(rawValue: fnCode) else { continue }
            let name = ReportLiteral(expression: props?["displayName"]?["expr"])?.string ?? "\(kind.defaultDisplayName) \(idx + 1)"
            let target = item["selector"]?["metadata"]?.string ?? agg["Expression"]?["SelectRef"]?["ExpressionName"]?.string
            let color = ReportLiteral(expression: props?["lineColor"]?["solid"]?["color"]?["expr"])
            let styleRaw = ReportLiteral(expression: props?["style"]?["expr"])?.string?.lowercased() ?? "dashed"
            let style = AnalyticsLineStyle(rawValue: styleRaw) ?? .dashed
            let id = item["selector"]?["id"]?.string ?? "\(idx + 1)"
            out.append(DynamicReferenceLine(id: id, displayName: name, show: show, kind: kind, target: target, color: color, style: style))
        }
        return out
    }

    private static func dataBarRules(_ o: ObjectProperties) -> [DataBarRule] {
        var out: [DataBarRule] = []
        for item in instances(o, "columnFormatting") {
            guard let target = item["selector"]?["metadata"]?.string,
                  let bars = item["properties"]?["dataBars"] else { continue }
            let pos = ReportLiteral(expression: bars["positiveColor"]?["solid"]?["color"]?["expr"]) ?? .string("maxColor")
            let neg = ReportLiteral(expression: bars["negativeColor"]?["solid"]?["color"]?["expr"]) ?? .string("minColor")
            let axis = ReportLiteral(expression: bars["axisColor"]?["solid"]?["color"]?["expr"]) ?? .string("foreground")
            let rev = ReportLiteral(expression: bars["reverseDirection"]?["expr"])?.bool ?? false
            let hide = ReportLiteral(expression: bars["hideText"]?["expr"])?.bool ?? false
            let matchOpt = ReportLiteral(expression: bars["totalMatchingOption"]?["expr"])?.number.map { Int($0) } ?? 1
            let minV = ReportLiteral(expression: bars["lowValue"]?["expr"])?.number
            let maxV = ReportLiteral(expression: bars["highValue"]?["expr"])?.number
            out.append(DataBarRule(target: target, positiveColor: pos, negativeColor: neg, axisColor: axis,
                                   reverseDirection: rev, hideText: hide, totalMatchingOption: matchOpt, minValue: minV, maxValue: maxV))
        }
        return out
    }

    private static func conditional(_ o: ObjectProperties) -> (driven: [MeasureDrivenProperty], gradients: [GradientRule], rules: [ConditionalColorRule]) {
        var driven: [MeasureDrivenProperty] = []
        var gradients: [GradientRule] = []
        var rules: [ConditionalColorRule] = []
        for (object, list) in o.json.object.sorted(by: { $0.key < $1.key }) {
            for item in list.array {
                let target = item["selector"]?["metadata"]?.string
                let matchOpt = item["selector"]?["data"]?[0]?["dataViewWildcard"]?["matchingOption"]?.number.map { Int($0) } ?? 1
                for (property, value) in (item["properties"]?.object ?? [:]).sorted(by: { $0.key < $1.key }) {
                    let expr = value["solid"]?["color"]?["expr"] ?? value["value"]?["expr"]
                    if let (table, name) = measureRef(expr) {
                        driven.append(MeasureDrivenProperty(object: object, property: property, target: target,
                                                            sourceTable: table, sourceMeasure: name))
                    } else if let rule = expr?["FillRule"], let (table, name) = measureRef(rule["Input"]) {
                        let g = rule["FillRule"]?["linearGradient3"] ?? rule["FillRule"]?["linearGradient2"]
                        guard let minC = ReportLiteral(expression: g?["min"]?["color"]),
                              let maxC = ReportLiteral(expression: g?["max"]?["color"]) else { continue }
                        gradients.append(GradientRule(
                            property: property, target: target, inputTable: table, inputMeasure: name, minColor: minC,
                            midColor: ReportLiteral(expression: g?["mid"]?["color"]), maxColor: maxC,
                            nullStrategy: ReportLiteral(expression: g?["nullColoringStrategy"]?["strategy"])?.string))
                    } else if let cond = expr?["Conditional"], let rawCases = cond["Cases"]?.array, !rawCases.isEmpty {
                        var parsedCases: [ConditionalRuleCase] = []
                        var srcTable = "", srcMeasure = ""
                        for c in rawCases {
                            guard let color = ReportLiteral(expression: c["Value"]) else { continue }
                            let condObj = c["Condition"]
                            var cMinOp: RuleComparisonOp?; var cMinVal: Double?
                            var cMaxOp: RuleComparisonOp?; var cMaxVal: Double?
                            func parseComp(_ comp: JSONValue?) {
                                guard let cmp = comp?["Comparison"],
                                      let k = cmp["ComparisonKind"]?.number.map({ Int($0) }),
                                      let op = RuleComparisonOp(rawValue: k),
                                      let num = ReportLiteral(expression: cmp["Right"])?.number else { return }
                                if let (t, m) = measureRef(cmp["Left"]), srcMeasure.isEmpty { srcTable = t; srcMeasure = m }
                                switch op {
                                case .greaterThan, .greaterOrEqual: cMinOp = op; cMinVal = num
                                case .lessThan, .lessOrEqual: cMaxOp = op; cMaxVal = num
                                case .equal: cMinOp = .equal; cMinVal = num
                                }
                            }
                            if let andObj = condObj?["And"] {
                                parseComp(andObj["Left"]); parseComp(andObj["Right"])
                            } else {
                                parseComp(condObj)
                            }
                            if cMinOp != nil || cMaxOp != nil {
                                parsedCases.append(ConditionalRuleCase(minOp: cMinOp, minValue: cMinVal, maxOp: cMaxOp, maxValue: cMaxVal, color: color))
                            }
                        }
                        if !parsedCases.isEmpty {
                            rules.append(ConditionalColorRule(property: property, target: target, sourceTable: srcTable, sourceMeasure: srcMeasure,
                                                              cases: parsedCases, matchingOption: matchOpt))
                        }
                    }
                }
            }
        }
        return (driven, gradients, rules)
    }
}
