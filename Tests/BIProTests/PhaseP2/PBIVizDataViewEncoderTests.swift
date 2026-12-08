import DAXEngine
import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T013 (specs/022, research R5): DataView của BI Pro → `DataView` của Power BI Visuals API (JSON gửi vào `update`).
@Suite("Phase P2 — Encoder DataView cho custom visual")
struct PBIVizDataViewEncoderTests {
    private func object(_ json: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    @Test("categorical: metadata.columns có roles theo vai trò gói, categories và values đúng thứ tự")
    func categorical() throws {
        let country = FieldInfo(queryRef: "Financials.Country", displayName: "Country", role: "Category", formatString: nil, isMeasure: false)
        let sales = FieldInfo(queryRef: "Sum(Financials.Sales)", displayName: "Sum of Sales", role: "Y", formatString: "#,0", isMeasure: true)
        let data = CategoricalData(categoryLevels: [country],
                                   categories: [CategoryKey(values: [.string("USA")]), CategoryKey(values: [.string("France")])],
                                   seriesField: nil, series: [], measures: [sales],
                                   values: [[[DataCell(.double(250.5)), DataCell(.integer(99))]]],
                                   highlights: nil, isReduced: false)
        let json = PBIVizDataViewEncoder.encode(.categorical(data), roles: ["Financials.Country": "category", "Sum(Financials.Sales)": "measure"],
                                                mapping: PBIVizMapping(kind: .categorical, categoryRoles: ["category"], valueRoles: ["measure"]))
        let root = try object(json)
        let columns = try #require((root["metadata"] as? [String: Any])?["columns"] as? [[String: Any]])
        #expect(columns.count == 2)
        #expect(columns[0]["queryName"] as? String == "Financials.Country")
        #expect(columns[0]["displayName"] as? String == "Country")
        #expect((columns[0]["roles"] as? [String: Bool]) == ["category": true])
        #expect(columns[0]["isMeasure"] as? Bool == false)
        #expect((columns[1]["roles"] as? [String: Bool]) == ["measure": true])
        #expect(columns[1]["isMeasure"] as? Bool == true)
        #expect(columns[1]["format"] as? String == "#,0")

        let categorical = try #require(root["categorical"] as? [String: Any])
        let categories = try #require(categorical["categories"] as? [[String: Any]])
        #expect(categories[0]["values"] as? [String] == ["USA", "France"])
        #expect((categories[0]["source"] as? [String: Any])?["queryName"] as? String == "Financials.Country")
        let values = try #require(categorical["values"] as? [[String: Any]])
        #expect(values[0]["values"] as? [Double] == [250.5, 99])
        #expect((values[0]["source"] as? [String: Any])?["displayName"] as? String == "Sum of Sales")
    }

    @Test("single → single.value; table → table.columns/rows; ngày → chuỗi ISO, trống → null")
    func singleAndTable() throws {
        let m = FieldInfo(queryRef: "Sales.Total", displayName: "Total", role: "Values", formatString: nil, isMeasure: true)
        let single = try object(PBIVizDataViewEncoder.encode(.single(SingleValueData(measure: m, cell: DataCell(.double(4200), formatString: nil))),
                                                             roles: ["Sales.Total": "value"], mapping: PBIVizMapping(kind: .single, valueRoles: ["value"])))
        #expect((single["single"] as? [String: Any])?["value"] as? Double == 4200)

        let d = FieldInfo(queryRef: "Dim.Date", displayName: "Date", role: "Values", formatString: nil, isMeasure: false)
        let table = TableDataView(columns: [d, m], rows: [[DataCell(.dateTime(45658), formatString: nil), DataCell(.blank, formatString: nil)]],
                                  totals: nil, isReduced: false)
        let root = try object(PBIVizDataViewEncoder.encode(.table(table), roles: ["Dim.Date": "rows", "Sales.Total": "rows"],
                                                           mapping: PBIVizMapping(kind: .table, valueRoles: ["rows"])))
        let t = try #require(root["table"] as? [String: Any])
        #expect((t["columns"] as? [[String: Any]])?.map { $0["queryName"] as? String } == ["Dim.Date", "Sales.Total"])
        let row = try #require((t["rows"] as? [[Any]])?.first)
        #expect(row[0] as? String == "2025-01-01T00:00:00.000Z")
        #expect(row[1] is NSNull)
        let columns = try #require((root["metadata"] as? [String: Any])?["columns"] as? [[String: Any]])
        #expect((columns[0]["type"] as? [String: Bool])?["dateTime"] == true)
    }
}
