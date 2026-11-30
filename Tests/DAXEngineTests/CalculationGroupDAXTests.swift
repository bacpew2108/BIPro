import ColumnStore
import Foundation
import PBIXKit
import Testing
@testable import DAXEngine

/// Phase L Đợt 4 (T032): Kiểm thử Calculation Group trong DAXEngine:
/// `SELECTEDMEASURE()`, `SELECTEDMEASURENAME()`, `SELECTEDMEASUREFORMATSTRING()`, `ISSELECTEDMEASURE(...)`, `NAMEOF(...)`,
/// thứ tự ưu tiên `Precedence`, và `FormatStringExpression`.
@Suite("Phase L Đợt 4 — CalculationGroup DAXEngine")
struct CalculationGroupDAXTests {
    private static func makeFixture(
        calcGroups: [ModelMetadata.CalculationGroupDefinition],
        extraTables: [(name: String, column: String, values: [String])] = []
    ) -> (engine: DAXEngine, salesRegion: ColumnID, extraColumns: [String: ColumnID]) {
        let salesTID = TableID(raw: 0)
        let regionCID = ColumnID(table: salesTID, index: 0)
        let amountCID = ColumnID(table: salesTID, index: 1)

        var tables: [ModelSchema.Table] = [
            ModelSchema.Table(id: salesTID, name: "Sales", isHidden: false, isUserTable: true, isDateTable: false, columns: [
                ModelSchema.Column(id: regionCID, name: "Region", type: .string, isCalculated: false, isHidden: false, isKey: false, sortByColumn: nil, formatString: nil),
                ModelSchema.Column(id: amountCID, name: "Amount", type: .double, isCalculated: false, isHidden: false, isKey: false, sortByColumn: nil, formatString: nil),
            ])
        ]
        var rowCounts: [TableID: Int] = [salesTID: 4]
        var columns: [ColumnID: ColumnData] = [
            regionCID: ColumnBuilder.strings(["North", "North", "South", "West"]),
            amountCID: ColumnBuilder.doubles([100.0, 200.0, 50.0, 150.0]),
        ]
        var extraCols: [String: ColumnID] = [:]

        for (offset, extra) in extraTables.enumerated() {
            let tid = TableID(raw: offset + 1)
            let cid = ColumnID(table: tid, index: 0)
            tables.append(ModelSchema.Table(id: tid, name: extra.name, isHidden: false, isUserTable: true, isDateTable: false, columns: [
                ModelSchema.Column(id: cid, name: extra.column, type: .string, isCalculated: false, isHidden: false, isKey: false, sortByColumn: nil, formatString: nil),
            ]))
            rowCounts[tid] = extra.values.count
            columns[cid] = ColumnBuilder.strings(extra.values.map { Optional($0) })
            extraCols[extra.name] = cid
        }

        let schema = ModelSchema(culture: "en-US", tables: tables, relationships: [])
        let source = InMemoryColumnSource(schema: schema, rowCounts: rowCounts, columns: columns)
        let store = ColumnStore(source: source)
        let measures = [
            ModelMeasureInput(table: "Sales", name: "Total Sales", expression: "SUM(Sales[Amount])", formatString: "$#,##0"),
            ModelMeasureInput(table: "Sales", name: "Row Count", expression: "COUNTROWS(Sales)", formatString: "#,##0"),
        ]
        let catalog = Catalog(schema: schema, measures: measures, calculationGroups: calcGroups)
        return (DAXEngine(store: store, catalog: catalog), regionCID, extraCols)
    }

    @Test func selectedMeasureAndCalculateModifierWorkAndUnfilteredIsUnchanged() async throws {
        let cg = ModelMetadata.CalculationGroupDefinition(
            tableName: "TimeCalc",
            columnName: "Calc",
            precedence: 10,
            items: [
                .init(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
                .init(name: "Double", expression: "SELECTEDMEASURE() * 2", ordinal: 1),
                .init(name: "NorthOnly", expression: "CALCULATE(SELECTEDMEASURE(), Sales[Region] = \"North\")", ordinal: 2),
                .init(name: "NorthShare", expression: "DIVIDE(CALCULATE(SELECTEDMEASURE(), Sales[Region] = \"North\"), SELECTEDMEASURE())", ordinal: 3),
            ]
        )
        let (engine, _, cols) = Self.makeFixture(
            calcGroups: [cg],
            extraTables: [("TimeCalc", "Calc", ["Current", "Double", "NorthOnly", "NorthShare"])]
        )
        let cgCol = try #require(cols["TimeCalc"])

        // Không lọc Calculation Group -> measure gốc giữ nguyên (100+200+50+150 = 500)
        #expect(try await engine.evaluate(measure: "Total Sales", table: "Sales", filters: []) == .double(500.0))

        // Current -> 500
        #expect(try await engine.evaluate(measure: "Total Sales", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("Current")])]) == .double(500.0))

        // Double -> 1000
        #expect(try await engine.evaluate(measure: "Total Sales", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("Double")])]) == .double(1000.0))

        // NorthOnly -> 300
        #expect(try await engine.evaluate(measure: "Total Sales", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("NorthOnly")])]) == .double(300.0))

        // Gọi SELECTEDMEASURE() nhiều lần trong cùng Calculation Item -> 300 / 500 = 0.6
        let share = try await engine.evaluate(measure: "Total Sales", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("NorthShare")])])
        if case .double(let d) = share {
            #expect(abs(d - 0.6) < 1e-9)
        } else {
            Issue.record("Expected double 0.6, got \(share)")
        }

        // Trong truy vấn EVALUATE CALCULATE(..., 'TimeCalc'[Calc] = "Double")
        let res = try await engine.execute("EVALUATE ROW(\"Val\", CALCULATE([Total Sales], 'TimeCalc'[Calc] = \"Double\"))")
        #expect(res.tables.first?.rows.first?.first == .double(1000.0))
    }

    @Test func selectedMeasureNameAndIsSelectedMeasureWork() async throws {
        let cg = ModelMetadata.CalculationGroupDefinition(
            tableName: "MeasureCheck",
            columnName: "Item",
            precedence: 10,
            items: [
                .init(name: "Label", expression: "SELECTEDMEASURENAME()", ordinal: 0),
                .init(name: "OnlySales", expression: "IF(ISSELECTEDMEASURE([Total Sales]), SELECTEDMEASURE() + 1, SELECTEDMEASURE())", ordinal: 1),
            ]
        )
        let (engine, _, cols) = Self.makeFixture(
            calcGroups: [cg],
            extraTables: [("MeasureCheck", "Item", ["Label", "OnlySales"])]
        )
        let cgCol = try #require(cols["MeasureCheck"])

        #expect(try await engine.evaluate(measure: "Total Sales", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("Label")])]) == .string("Total Sales"))
        #expect(try await engine.evaluate(measure: "Total Sales", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("OnlySales")])]) == .double(501.0))
        // Row Count không khớp ISSELECTEDMEASURE([Total Sales]) nên giữ nguyên = 4
        #expect(try await engine.evaluate(measure: "Row Count", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("OnlySales")])]) == .integer(4))
    }

    @Test func precedenceOrderingAppliesHigherPrecedenceOutermost() async throws {
        // Group High (precedence 20): SELECTEDMEASURE() + 10
        // Group Low (precedence 10): SELECTEDMEASURE() * 2
        // Cao áp ngoài cùng => (Total Sales * 2) + 10 = (500 * 2) + 10 = 1010 (không phải (500 + 10) * 2 = 1020)
        let high = ModelMetadata.CalculationGroupDefinition(
            tableName: "HighCG", columnName: "Op", precedence: 20,
            items: [.init(name: "Add10", expression: "SELECTEDMEASURE() + 10", ordinal: 0)]
        )
        let low = ModelMetadata.CalculationGroupDefinition(
            tableName: "LowCG", columnName: "Op", precedence: 10,
            items: [.init(name: "Mul2", expression: "SELECTEDMEASURE() * 2", ordinal: 0)]
        )
        let (engine, _, cols) = Self.makeFixture(
            calcGroups: [low, high], // cố tình truyền ngược thứ tự để kiểm tra sắp xếp theo precedence
            extraTables: [("HighCG", "Op", ["Add10"]), ("LowCG", "Op", ["Mul2"])]
        )
        let highCol = try #require(cols["HighCG"])
        let lowCol = try #require(cols["LowCG"])

        let val = try await engine.evaluate(
            measure: "Total Sales",
            table: "Sales",
            filters: [
                FilterItem(column: highCol, values: [.string("Add10")]),
                FilterItem(column: lowCol, values: [.string("Mul2")]),
            ]
        )
        #expect(val == .double(1010.0))
    }

    @Test func formatStringExpressionAndNameOfWork() async throws {
        let cg = ModelMetadata.CalculationGroupDefinition(
            tableName: "FormatCG",
            columnName: "Mode",
            precedence: 15,
            items: [
                .init(name: "Pct", expression: "DIVIDE(SELECTEDMEASURE(), 1000)", ordinal: 0, formatStringExpression: "\"0.0%\""),
                .init(name: "KeepOrig", expression: "SELECTEDMEASURE()", ordinal: 1, formatStringExpression: "SELECTEDMEASUREFORMATSTRING()"),
            ]
        )
        let (engine, _, cols) = Self.makeFixture(
            calcGroups: [cg],
            extraTables: [("FormatCG", "Mode", ["Pct", "KeepOrig"])]
        )
        let cgCol = try #require(cols["FormatCG"])

        let pctFmt = try await engine.evaluateFormatString(measure: "Total Sales", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("Pct")])])
        #expect(pctFmt == "0.0%")

        let origFmt = try await engine.evaluateFormatString(measure: "Total Sales", table: "Sales", filters: [FilterItem(column: cgCol, values: [.string("KeepOrig")])])
        #expect(origFmt == "$#,##0")

        // NAMEOF cột và measure
        let nameOfRes = try await engine.execute("EVALUATE ROW(\"Col\", NAMEOF(Sales[Amount]), \"Mes\", NAMEOF([Total Sales]))")
        let row = try #require(nameOfRes.tables.first?.rows.first)
        #expect(row[0] == .string("'Sales'[Amount]"))
        #expect(row[1] == .string("'Sales'[Total Sales]"))
    }
}
