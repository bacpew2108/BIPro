import DAXEngine
import Foundation
import PBIXKit
import SwiftUI
import Testing
@testable import BIPro

@Suite("Phase N — Visual Depth & Format Pane")
struct PhaseNVisualDepthTests {

    // MARK: - 1. Report Page Tooltips

    @Test("PBIRPagePatch.setPageType round-trips Tooltip and clears back to normal")
    func pageTypePatchRoundTrip() throws {
        let base = PBIRPagePatch.newPageJSON(id: "TooltipPage1", displayName: "Tooltip Details", schema: nil)
        let withTooltip = try PBIRPagePatch.setPageType("Tooltip", in: base)
        let parsed1 = try JSONValue.parse(withTooltip)
        #expect(parsed1["type"]?.string == "Tooltip")
        #expect(parsed1["displayName"]?.string == "Tooltip Details")

        let cleared = try PBIRPagePatch.setPageType(nil, in: withTooltip)
        let parsed2 = try JSONValue.parse(cleared)
        #expect(parsed2["type"] == nil)
        #expect(parsed2["name"]?.string == "TooltipPage1")
    }

    @Test("ReportPageTooltipConfig loads from visual.annotations and resolves Auto/Explicit Tooltip page")
    func reportPageTooltipConfigAndResolver() throws {
        let cfg = ReportPageTooltipConfig(isEnabled: true, mode: .reportPage, pageID: "pgTooltip")
        let encoded = try #require(cfg.encodedJSON())
        let visual = ReportVisual(
            id: "v1",
            type: "clusteredColumnChart",
            annotations: [ReportPageTooltipConfig.annotationName: encoded]
        )

        let loaded = ReportPageTooltipConfig.load(from: visual)
        #expect(loaded == cfg)

        let normalPage = ReportPage(id: "pgMain", displayName: "Main", width: 1280, height: 720)
        let tooltipPage = ReportPage(id: "pgTooltip", displayName: "Revenue Tooltip", width: 320, height: 240, pageType: "Tooltip")

        #expect(tooltipPage.isTooltipPage)
        #expect(!normalPage.isTooltipPage)
        #expect(ReportPageTooltipResolver.resolvePage(for: visual, in: [normalPage, tooltipPage])?.id == "pgTooltip")

        // Auto mode (pageID == nil) picks first Tooltip page
        let autoCfg = ReportPageTooltipConfig(isEnabled: true, mode: .reportPage, pageID: nil)
        let autoVisual = ReportVisual(
            id: "v2",
            type: "barChart",
            annotations: [ReportPageTooltipConfig.annotationName: try #require(autoCfg.encodedJSON())]
        )
        #expect(ReportPageTooltipResolver.resolvePage(for: autoVisual, in: [normalPage, tooltipPage])?.id == "pgTooltip")

        // Disabled tooltip returns nil
        let offCfg = ReportPageTooltipConfig(isEnabled: false, mode: .reportPage, pageID: "pgTooltip")
        let offVisual = ReportVisual(
            id: "v3",
            type: "barChart",
            annotations: [ReportPageTooltipConfig.annotationName: try #require(offCfg.encodedJSON())]
        )
        #expect(ReportPageTooltipResolver.resolvePage(for: offVisual, in: [normalPage, tooltipPage]) == nil)
    }

    @Test("ReportPageTooltipConfig reads legacy Power BI Desktop visualContainerObjects.visualTooltip")
    func reportPageTooltipDesktopFallback() throws {
        let coJSON = try JSONValue.parse(#"""
        {
          "visualTooltip": [{
            "properties": {
              "show": { "expr": { "Literal": { "Value": "true" } } },
              "type": { "expr": { "Literal": { "Value": "'ReportPage'" } } },
              "section": { "expr": { "Literal": { "Value": "'TooltipSec'" } } }
            }
          }]
        }
        """#)
        let visual = ReportVisual(id: "vDesktop", type: "lineChart", containerObjects: ObjectProperties(coJSON))
        let cfg = ReportPageTooltipConfig.load(from: visual)
        #expect(cfg.isEnabled == true)
        #expect(cfg.mode == .reportPage)
        #expect(cfg.pageID == "TooltipSec")
    }

    // MARK: - 2. Small Multiples

    @Test("SmallMultiplesConfig round-trips and clamps grid dimensions 1...4")
    func smallMultiplesConfigRoundTrip() throws {
        let cfg = SmallMultiplesConfig(rowsPerGrid: 9, columnsPerGrid: 0, sharedYAxis: false, showGridlines: true, showTitle: false)
        #expect(cfg.rowsPerGrid == 4)
        #expect(cfg.columnsPerGrid == 1)
        let visual = ReportVisual(
            id: "sm1",
            type: "clusteredColumnChart",
            annotations: [SmallMultiplesConfig.annotationName: try #require(cfg.encodedJSON())]
        )
        let loaded = SmallMultiplesConfig.load(from: visual)
        #expect(loaded == cfg)
    }

    @Test("SmallMultiplesPartitioner splits leading Rows level and computes shared Y-axis bounds")
    func smallMultiplesPartitionAndSharedBounds() throws {
        let regionField = FieldInfo(queryRef: "Dim.Region", displayName: "Region", role: "Rows", formatString: nil, isMeasure: false)
        let monthField = FieldInfo(queryRef: "Dim.Month", displayName: "Month", role: "Category", formatString: nil, isMeasure: false)
        let salesMeasure = FieldInfo(queryRef: "Fact.Sales", displayName: "Sales", role: "Y", formatString: "#,0", isMeasure: true)

        let data = CategoricalData(
            categoryLevels: [regionField, monthField],
            categories: [
                CategoryKey(values: [.string("North"), .string("Jan")]),
                CategoryKey(values: [.string("North"), .string("Feb")]),
                CategoryKey(values: [.string("South"), .string("Jan")]),
                CategoryKey(values: [.string("South"), .string("Feb")]),
            ],
            seriesField: nil,
            series: [],
            measures: [salesMeasure],
            values: [[[
                DataCell(.double(100)),
                DataCell(.double(250)),
                DataCell(.double(40)),
                DataCell(.double(60)),
            ]]],
            highlights: nil,
            isReduced: false
        )

        let facets = SmallMultiplesPartitioner.splitByLeadingCategoryLevel(data: data)
        #expect(facets.count == 2)
        #expect(facets[0].title == "North")
        #expect(facets[1].title == "South")
        #expect(facets[0].data.categoryLevels.count == 1)
        #expect(facets[0].data.categoryLevels[0].role == "Category")
        #expect(facets[0].data.categories.count == 2)
        #expect(facets[1].data.cell(measure: 0, series: 0, category: 1).value == .double(60))

        let bounds = try #require(SmallMultiplesPartitioner.sharedYBounds(for: facets, isStacked: false))
        #expect(bounds.lowerBound == 0)
        #expect(bounds.upperBound == 250)
    }

    @Test("WellRules accepts column in Rows well on Cartesian charts and rejects measure")
    func smallMultiplesWellRules() {
        let col = FieldRef(kind: .column, entity: "Dim", property: "Region", family: .text)
        let measure = FieldRef(kind: .measure, entity: "Fact", property: "Sales", family: .numeric)
        for type in ["barChart", "clusteredBarChart", "columnChart", "clusteredColumnChart", "lineChart", "areaChart"] {
            let v = ReportVisual(id: "v-\(type)", type: type)
            #expect(WellRules.rule(for: v, role: "Rows")?.status == .observed, Comment(rawValue: type))
            #expect(WellRules.refusal(adding: col, to: "Rows", in: v) == nil, Comment(rawValue: type))
            #expect(WellRules.refusal(adding: measure, to: "Rows", in: v) != nil, Comment(rawValue: type))
        }
    }

    // MARK: - 3. Chart / Card / KPI Conditional Formatting

    @Test("ChartConditionalColorResolver computes 2-stop, 3-stop gradient, flat range, and rules accurately")
    func chartConditionalColorResolver() throws {
        // 2-stop gradient #000000 -> #FFFFFF
        let grad2 = ChartCFSpec(mode: .gradient, minHex: "#000000", maxHex: "#FFFFFF", useMidColor: false)
        #expect(ChartConditionalColorResolver.hexColor(for: 0, min: 0, max: 100, spec: grad2) == "#000000")
        #expect(ChartConditionalColorResolver.hexColor(for: 100, min: 0, max: 100, spec: grad2) == "#FFFFFF")
        #expect(ChartConditionalColorResolver.hexColor(for: 50, min: 0, max: 100, spec: grad2) == "#808080")
        // Flat range safety (min == max -> midpoint)
        #expect(ChartConditionalColorResolver.hexColor(for: 42, min: 42, max: 42, spec: grad2) == "#808080")

        // 3-stop diverging gradient #FF0000 -> #FFFF00 -> #00FF00
        let grad3 = ChartCFSpec(mode: .gradient, minHex: "#FF0000", midHex: "#FFFF00", maxHex: "#00FF00", useMidColor: true)
        #expect(ChartConditionalColorResolver.hexColor(for: 0, min: 0, max: 100, spec: grad3) == "#FF0000")
        #expect(ChartConditionalColorResolver.hexColor(for: 50, min: 0, max: 100, spec: grad3) == "#FFFF00")
        #expect(ChartConditionalColorResolver.hexColor(for: 100, min: 0, max: 100, spec: grad3) == "#00FF00")

        // Rules
        let ruleSpec = ChartCFSpec(mode: .rules, rules: [
            ChartCFRule(op: .lessThan, threshold: 0, colorHex: "#D13438"),
            ChartCFRule(op: .greaterOrEqual, threshold: 100, colorHex: "#107C10"),
        ])
        #expect(ChartConditionalColorResolver.hexColor(for: -5, min: -10, max: 200, spec: ruleSpec) == "#D13438")
        #expect(ChartConditionalColorResolver.hexColor(for: 150, min: -10, max: 200, spec: ruleSpec) == "#107C10")
        #expect(ChartConditionalColorResolver.hexColor(for: 50, min: -10, max: 200, spec: ruleSpec) == nil)

        // Annotation round-trip & VisualFormat integration
        let encoded = try #require(ruleSpec.encodedJSON())
        let cardVisual = ReportVisual(
            id: "c1",
            type: "card",
            annotations: [ChartCFSpec.annotationName: encoded]
        )
        let format = VisualFormat(visual: cardVisual)
        #expect(format.chartCF == ruleSpec)
        #expect(ChartConditionalColorResolver.supportsChartCF(visualType: "clusteredColumnChart"))
        #expect(ChartConditionalColorResolver.supportsChartCF(visualType: "card"))
        #expect(ChartConditionalColorResolver.supportsChartCF(visualType: "kpi"))
    }

    // MARK: - 4. AI Visuals Format Pane Catalog

    @Test("FormatCatalog provides formatting cards for all 3 AI visuals")
    func aiVisualFormatCatalogCards() {
        let decomp = FormatCatalog.cards(for: "decompositionTreeVisual", scope: .objects)
        #expect(decomp.map(\.objectKey) == ["tree", "bars", "analysis"])

        let influencers = FormatCatalog.cards(for: "keyInfluencers", scope: .objects)
        #expect(influencers.map(\.objectKey) == ["analysis", "bubbles"])

        let narrative = FormatCatalog.cards(for: "narrative", scope: .objects)
        #expect(narrative.map(\.objectKey) == ["narrative"])
    }
}
