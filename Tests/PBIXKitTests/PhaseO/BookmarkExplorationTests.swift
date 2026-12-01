import Foundation
import Testing
@testable import PBIXKit

@Suite("PhaseO — Nhóm 2 (O2-03): Bookmark explorationState round-trip (slicers + page/report filters)")
struct BookmarkExplorationTests {
    @Test("PBIRBookmarkPatch ghi và ReportBookmark.parse đọc lại đủ slicer + pageFilters + reportFilters")
    func dataBookmarkRoundTripFiltersAndSlicers() throws {
        let pageFilter = FilterCardSpec(
            name: "pf1",
            kind: .column,
            entity: "Financials",
            property: "Country",
            type: "Categorical",
            filter: PBIRFilterPatch.categoricalFilter(entity: "Financials", property: "Country", values: [.string("Canada")], exclude: false)
        )
        let reportFilter = FilterCardSpec(
            name: "rf1",
            kind: .column,
            entity: "Financials",
            property: "Year",
            type: "Categorical",
            filter: PBIRFilterPatch.categoricalFilter(entity: "Financials", property: "Year", values: [.integer(2024)], exclude: false)
        )
        let spec = BookmarkSpec(
            name: "bm_data_1",
            displayName: "Canada 2024",
            page: "page1",
            visuals: [
                BookmarkSpec.VisualState(id: "slicer1", type: "slicer", hidden: false),
                BookmarkSpec.VisualState(id: "chart1", type: "clusteredColumnChart", hidden: false),
            ],
            suppressActiveSection: false,
            suppressData: false,
            suppressDisplay: false,
            slicers: [
                "slicer1": BookmarkSpec.SlicerSelection(entity: "Financials", property: "Segment", values: [.string("Government")]),
            ],
            pageFilters: [pageFilter],
            reportFilters: [reportFilter]
        )

        let bytes = PBIRBookmarkPatch.newBookmarkJSON(spec)
        let json = try JSONValue.parse(bytes)
        let parsed = ReportBookmark.parse(json, fallbackName: "bm_data_1", group: nil)

        #expect(!parsed.suppressData)
        #expect(parsed.activeSection == "page1")
        let data = try #require(parsed.data)
        #expect(data.slicerFilters["slicer1"] != nil)
        #expect(data.pageFilters["page1"]?.count == 1)
        #expect(data.pageFilters["page1"]?.first?.field?.property == "Country")
        #expect(data.reportFilters.count == 1)
        #expect(data.reportFilters.first?.field?.property == "Year")
    }
}
