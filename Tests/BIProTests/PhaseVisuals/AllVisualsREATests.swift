import DAXEngine
import Foundation
import PBIXKit
import SwiftUI
import Testing
@testable import BIPro

@Suite("REA Desktop 2.160.1151.0 — All Visuals Coverage (Waves 1–5)")
struct AllVisualsREATests {

    /// Danh sách đầy đủ 57 visual người dùng trích từ enum `VisualType` trong `desktop.min.js` của Power BI Desktop `2.160.1151.0`
    /// (59 mục trừ 2 visual debug nội bộ Microsoft: `dataQueryVisual`, `debugVisual`; kèm alias tương thích ngược `stackedBarChart`/`stackedColumnChart`).
    private static let reaDesktopVisualTypes: [String] = [
        "actionButton", "animatedNumber", "areaChart", "barChart", "basicShape", "shape",
        "card", "cardVisual", "multiRowCard", "clusteredBarChart", "clusteredColumnChart", "columnChart",
        "donutChart", "funnel", "ganttChart", "gauge", "hundredPercentStackedBarChart",
        "hundredPercentStackedColumnChart", "image", "lineChart", "lineStackedColumnComboChart",
        "lineClusteredColumnComboChart", "map", "filledMap", "azureMap", "ribbonChart", "shapeMap",
        "treemap", "pieChart", "realTimeLineChart", "scatterChart", "stackedAreaChart",
        "hundredPercentStackedAreaChart", "table", "matrix", "tableEx", "pivotTable", "accessibleTable",
        "slicer", "advancedSlicerVisual", "textSlicer", "listSlicer", "pageNavigator", "bookmarkNavigator",
        "filterSlicer", "textbox", "aiNarratives", "waterfallChart", "scriptVisual", "pythonVisual",
        "kpi", "keyDriversVisual", "decompositionTreeVisual", "qnaVisual", "scorecard", "rdlVisual",
        "heatMap", "esriVisual",
    ]

    // MARK: - Wave 1 & Wave 4: Full 58/58 User-Facing VisualType Registration & PBIR Creation

    @Test("Every user-facing Desktop 2.160 visualType resolves in VisualCatalog and non-legacy types create valid PBIR")
    func allREADesktopVisualsRegistered() throws {
        let legacyReadOnlyAliases: Set<String> = ["table", "matrix", "basicShape"]
        for vt in Self.reaDesktopVisualTypes {
            #expect(VisualCatalog.entry(vt) != nil, Comment(rawValue: "Missing VisualCatalog.entry for \(vt)"))
            if !legacyReadOnlyAliases.contains(vt) {
                #expect(VisualTypes.isSupported(vt), Comment(rawValue: "VisualTypes missing \(vt)"))
                #expect(PBIRNewVisual.defaultSize(for: vt) != nil, Comment(rawValue: "PBIRNewVisual.defaultSize missing \(vt)"))
                let json = try PBIRNewVisual.makeJSON(
                    name: "0123456789abcdef0123",
                    type: vt,
                    x: 10, y: 10, width: 300, height: 200, z: 1
                )
                let parsed = try JSONValue.parse(json)
                #expect(parsed["visual"]?["visualType"]?.string == vt, Comment(rawValue: "PBIR JSON visualType mismatch for \(vt)"))
            }
        }
    }

    @Test("Wave 1 AI visuals use official Desktop 2.160 PBIR types and roles with backward compatibility")
    func aiVisualsNormalizedAndBackwardCompatible() {
        let kd = ReportVisual(id: "kd", type: "keyDriversVisual")
        #expect(VisualCatalog.wells(for: kd).map(\.role) == ["Target", "ExplainBy", "Details", "Tooltips"])
        #expect(WellRules.rule(for: kd, role: "Target")?.status == .observed)
        #expect(WellRules.rule(for: kd, role: "ExplainBy")?.status == .observed)
        #expect(WellRules.rule(for: kd, role: "Details")?.status == .observed)

        let ai = ReportVisual(id: "ai", type: "aiNarratives")
        #expect(VisualCatalog.wells(for: ai).map(\.role) == ["Values", "Tooltips"])
        #expect(WellRules.rule(for: ai, role: "Values")?.status == .observed)

        let dt = ReportVisual(id: "dt", type: "decompositionTreeVisual")
        #expect(VisualCatalog.wells(for: dt).map(\.role) == ["Analyze", "ExplainBy", "Tooltips"])
        #expect(WellRules.rule(for: dt, role: "Tooltips")?.status == .observed)

        // Legacy alias matching preserved
        #expect(VisualCatalog.matches("keyInfluencers", "keyDriversVisual"))
        #expect(VisualCatalog.matches("narrative", "aiNarratives"))
    }

    // MARK: - Wave 2: GanttChart, AzureMap, CardVisual v2

    @Test("GanttLayout parses ISO/OLE dates, detects milestones, normalizes progress, and builds tooltips")
    func ganttLayoutParsesTasksAndMilestones() {
        let cols = [
            FieldInfo(queryRef: "Proj.Task", displayName: "Task", role: "Task", formatString: nil, isMeasure: false),
            FieldInfo(queryRef: "Proj.Start", displayName: "Start", role: "StartDate", formatString: nil, isMeasure: false),
            FieldInfo(queryRef: "Proj.End", displayName: "End", role: "EndDate", formatString: nil, isMeasure: false),
            FieldInfo(queryRef: "Proj.Pct", displayName: "Progress", role: "Progress", formatString: nil, isMeasure: true),
            FieldInfo(queryRef: "Proj.Phase", displayName: "Phase", role: "Category", formatString: nil, isMeasure: false),
        ]
        let table = TableDataView(
            columns: cols,
            rows: [
                [DataCell(.string("Design")), DataCell(.string("2026-01-01")), DataCell(.string("2026-01-15")), DataCell(.double(80)), DataCell(.string("Phase 1"))],
                [DataCell(.string("Launch")), DataCell(.string("2026-01-20")), DataCell(.string("2026-01-20")), DataCell(.double(1.0)), DataCell(.string("Phase 2"))],
            ],
            totals: nil,
            isReduced: false
        )
        let layout = GanttLayout(table: table)
        #expect(layout.tasks.count == 2)
        #expect(layout.categories == ["Phase 1", "Phase 2"])
        #expect(layout.tasks[0].isMilestone == false)
        #expect(layout.tasks[0].progress == 0.8)
        #expect(layout.tasks[0].durationDays == 14)
        #expect(layout.tasks[1].isMilestone == true)
        #expect(layout.tasks[1].progress == 1.0)
        #expect(layout.xFraction(for: layout.tasks[0].startDate) < layout.xFraction(for: layout.tasks[1].startDate))
    }

    @Test("AzureMapLayout resolves explicit Latitude/Longitude coordinates and ordered PathID routes")
    func azureMapLayoutExplicitCoordsAndPaths() {
        let data = CategoricalData(
            categoryLevels: [
                FieldInfo(queryRef: "Geo.City", displayName: "City", role: "Category", formatString: nil, isMeasure: false),
                FieldInfo(queryRef: "Geo.Lat", displayName: "Lat", role: "Y", formatString: nil, isMeasure: false),
                FieldInfo(queryRef: "Geo.Lon", displayName: "Lon", role: "X", formatString: nil, isMeasure: false),
                FieldInfo(queryRef: "Geo.Route", displayName: "Route", role: "PathID", formatString: nil, isMeasure: false),
                FieldInfo(queryRef: "Geo.Seq", displayName: "Seq", role: "PointOrder", formatString: nil, isMeasure: false),
            ],
            categories: [
                CategoryKey(values: [.string("Hanoi"), .double(21.0285), .double(105.8542), .string("VN1"), .integer(2)]),
                CategoryKey(values: [.string("HCMC"), .double(10.8231), .double(106.6297), .string("VN1"), .integer(1)]),
            ],
            seriesField: nil,
            series: [],
            measures: [FieldInfo(queryRef: "Fact.Sales", displayName: "Sales", role: "Size", formatString: "#,0", isMeasure: true)],
            values: [[[DataCell(.double(500)), DataCell(.double(1200))]]],
            highlights: nil,
            isReduced: false
        )
        let layout = AzureMapLayout(data: data)
        #expect(layout.points.count == 2)
        #expect(layout.paths.count == 1)
        #expect(layout.paths[0].map(\.label) == ["HCMC", "Hanoi"])
        #expect(layout.points[1].radius > layout.points[0].radius)
    }

    @Test("CardVisual v2 SingleValueData preserves extraCards for multi-measure Data well")
    func cardVisualMultiMeasureExtraCards() {
        let m1 = FieldInfo(queryRef: "Fact.Sales", displayName: "Sales", role: "Data", formatString: "#,0", isMeasure: true)
        let m2 = FieldInfo(queryRef: "Fact.Profit", displayName: "Profit", role: "Data", formatString: "#,0", isMeasure: true)
        let card = SingleValueData(
            measure: m1,
            cell: DataCell(.double(1000)),
            extraCards: [SingleValueData(measure: m2, cell: DataCell(.double(250)))]
        )
        #expect(card.extraCards.count == 1)
        #expect(card.extraCards[0].measure.displayName == "Profit")
    }

    // MARK: - Wave 3: QnAVisual, Scorecard, HeatMap

    @Test("QnAQueryParser parses English and Vietnamese NL queries into valid DAX")
    func qnaParserBilingualAndDAXGeneration() throws {
        let measures = [
            QnARef(table: "Sales", name: "Total Sales"),
            QnARef(table: "Sales", name: "Doanh thu"),
        ]
        let columns = [
            QnARef(table: "Dim", name: "Region"),
            QnARef(table: "Dim", name: "Khu vực"),
        ]

        let enIntent = QnAQueryParser.parse("Top 5 Total Sales by Region as line chart", measures: measures, columns: columns)
        #expect(enIntent.measure?.name == "Total Sales")
        #expect(enIntent.groupColumn?.name == "Region")
        #expect(enIntent.topN == 5)
        #expect(enIntent.chartKind == .line)
        let enDAX = try #require(QnAQueryParser.buildDAX(from: enIntent))
        #expect(enDAX.contains("TOPN(5, SUMMARIZECOLUMNS('Dim'[Region], \"V\", [Total Sales])"))

        let viIntent = QnAQueryParser.parse("Top 3 Doanh thu theo Khu vực dạng cột", measures: measures, columns: columns)
        #expect(viIntent.measure?.name == "Doanh thu")
        #expect(viIntent.groupColumn?.name == "Khu vực")
        #expect(viIntent.topN == 3)
        #expect(viIntent.chartKind == .column)
    }

    @Test("ScorecardSpec round-trips via visual.annotations and computes completion ratio")
    func scorecardSpecRoundTrip() throws {
        let spec = ScorecardSpec(title: "Q4 OKRs", goals: [
            ScorecardGoal(name: "ARR", currentValue: 75, targetValue: 100, unit: "M", status: .onTrack, dueDate: "2026-12-31"),
        ])
        let encoded = try #require(spec.encodedJSON())
        let vis = ReportVisual(id: "sc1", type: "scorecard", annotations: [ScorecardSpec.annotationName: encoded])
        let loaded = ScorecardSpec.load(from: vis)
        #expect(loaded == spec)
        #expect(loaded.goals[0].completionRatio == 0.75)
    }

    @Test("HeatMapLayout computes bounds and luminance contrast text polarity")
    func heatMapLayoutAndLuminance() {
        let data = CategoricalData(
            categoryLevels: [FieldInfo(queryRef: "Dim.Cat", displayName: "Cat", role: "Category", formatString: nil, isMeasure: false)],
            categories: [CategoryKey(values: [.string("A")]), CategoryKey(values: [.string("B")])],
            seriesField: FieldInfo(queryRef: "Dim.Q", displayName: "Quarter", role: "Series", formatString: nil, isMeasure: false),
            series: [.string("Q1"), .string("Q2")],
            measures: [FieldInfo(queryRef: "Fact.Val", displayName: "Val", role: "Y", formatString: "#,0", isMeasure: true)],
            values: [[[DataCell(.double(10)), DataCell(.double(90))], [DataCell(.double(40)), DataCell(.double(20))]]],
            highlights: nil,
            isReduced: false
        )
        let layout = HeatMapLayout(data: data)
        #expect(layout.rowLabels == ["A", "B"])
        #expect(layout.colLabels == ["Q1", "Q2"])
        #expect(layout.minValue == 10)
        #expect(layout.maxValue == 90)
        #expect(HeatMapLayout.prefersLightText(forHex: "#000000") == true)
        #expect(HeatMapLayout.prefersLightText(forHex: "#FFFFFF") == false)
    }

    // MARK: - Wave 5: Script Visuals & Full PBIX Save Gate (Optional Desktop VM Dump)

    @Test("ScriptVisualSpec round-trips and exports RFC-4180 CSV dataset")
    func scriptVisualSpecAndCSVExport() throws {
        let spec = ScriptVisualSpec(language: .python, source: "dataset.plot()")
        let encoded = try #require(spec.encodedJSON())
        let vis = ReportVisual(id: "py1", type: "pythonVisual", annotations: [ScriptVisualSpec.annotationName: encoded])
        #expect(ScriptVisualSpec.load(from: vis) == spec)

        let tbl = TableDataView(
            columns: [
                FieldInfo(queryRef: "T.Name", displayName: "Name", role: "Values", formatString: nil, isMeasure: false),
                FieldInfo(queryRef: "T.Amount", displayName: "Amount", role: "Values", formatString: nil, isMeasure: true),
            ],
            rows: [[DataCell(.string("A, Inc")), DataCell(.double(42.5))]],
            totals: nil,
            isReduced: false
        )
        let csv = ScriptVisualRunner.exportCSV(from: tbl)
        #expect(csv.contains("Name,Amount"))
        #expect(csv.contains("\"A, Inc\",42.5"))
    }

    @Test("FormatCatalog supplies cards for all newly added Desktop 2.160 visual types")
    func formatCatalogCoversNewVisuals() {
        for vt in ["ganttChart", "azureMap", "keyDriversVisual", "aiNarratives", "qnaVisual", "scorecard", "heatMap", "pythonVisual", "scriptVisual", "accessibleTable", "animatedNumber", "realTimeLineChart", "filterSlicer"] {
            let cards = FormatCatalog.cards(for: vt, scope: .objects)
            #expect(!cards.isEmpty, Comment(rawValue: "FormatCatalog has no cards for \(vt)"))
        }
    }

    @Test @MainActor func allNewVisualsSaveAndReopenCleanPBIX() async throws {
        let blank = try NewDocument.blank()
        let workspace = try Workspace(data: blank)
        let state = DocumentState(workspace: workspace, fileName: "AllVisuals-REA-Gate.pbix")
        state.mode = .report
        state.editMode = true
        let pageID = try #require(state.pageID)

        let typesToInsert = [
            "ganttChart", "azureMap", "cardVisual", "keyDriversVisual",
            "decompositionTreeVisual", "aiNarratives", "qnaVisual",
            "scorecard", "heatMap", "pythonVisual", "scriptVisual",
            "rdlVisual", "esriVisual", "animatedNumber", "accessibleTable",
            "realTimeLineChart", "filterSlicer",
        ]
        var inserted: [String: String] = [:]
        for vt in typesToInsert {
            let id = try #require(state.insertVisual(vt), Comment(rawValue: "insertVisual failed for \(vt)"))
            inserted[vt] = id
        }

        // Thêm Tooltip page + ReportPageTooltip + ChartCF + SmallMultiples để kiểm cổng tổng hợp Desktop 2.160
        let colID = try #require(state.insertVisual("clusteredColumnChart"))
        let cf = ChartCFSpec(mode: .gradient, minHex: "#EDF5FC", maxHex: "#118DFF", useMidColor: false)
        state.layout.setVisualAnnotation(name: ChartCFSpec.annotationName, value: cf.encodedJSON(), visual: colID)
        let sm = SmallMultiplesConfig(rowsPerGrid: 2, columnsPerGrid: 3, sharedYAxis: true, showGridlines: true, showTitle: true)
        state.layout.setVisualAnnotation(name: SmallMultiplesConfig.annotationName, value: sm.encodedJSON(), visual: colID)
        let sc = ScorecardSpec(title: "Executive KPIs")
        if let scID = inserted["scorecard"] {
            state.layout.setVisualAnnotation(name: ScorecardSpec.annotationName, value: sc.encodedJSON(), visual: scID)
        }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-allvisuals-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("src.pbix")
        let dst = dir.appendingPathComponent("AllVisuals-REA-Gate.pbix")
        try blank.write(to: src)
        let changes = try state.layout.makeChanges(archive: workspace.pbix.archive)
        _ = try PBIXWriter.save(source: src, to: dst, changes: changes)

        if let dumpPath = ProcessInfo.processInfo.environment["BIPRO_DUMP_ALL_VISUALS_PBIX"], !dumpPath.isEmpty {
            let outURL = URL(fileURLWithPath: dumpPath)
            try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: outURL)
            try FileManager.default.copyItem(at: dst, to: outURL)
        }

        let reopened = try Workspace(data: Data(contentsOf: dst))
        let page = try #require(reopened.report.pages.first(where: { $0.id == pageID }))
        for vt in typesToInsert {
            #expect(page.visuals.contains(where: { $0.type == vt }), Comment(rawValue: "Reopened PBIX missing \(vt)"))
        }
        let reopenedCol = try #require(page.visuals.first(where: { $0.id == colID }))
        #expect(ChartCFSpec.load(from: reopenedCol) == cf)
        #expect(SmallMultiplesConfig.load(from: reopenedCol) == sm)
    }
}
