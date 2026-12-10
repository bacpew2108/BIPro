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

// MARK: - specs/025 T023: golden DAX của nhóm tính toán so với Desktop 2.160 (SC-003)

private let calcGroupHeavy = ProcessInfo.processInfo.environment["BIPRO_HEAVY"] == "1"

/// `calcgroup-steps/dax-golden.tsv`: khối `### <truy vấn>` rồi bảng TSV copy từ DAX Query View của Desktop trên `07-group2`.
/// Khối `### -- MDX` là kết quả MDX (giá trị, chuỗi định dạng của từng mục): so bằng `evaluate`/`evaluateFormatString`.
enum CalcGroupGolden {
    static let steps = GoldenPaths.repo.appendingPathComponent("docs/phase-p-evidence/vm/calcgroup-steps")

    struct Block { let query: String; let table: GoldenTable }

    static func blocks() throws -> (dax: [Block], mdx: [[String]]) {
        let text = try String(contentsOf: steps.appendingPathComponent("dax-golden.tsv"), encoding: .utf8)
            .replacingOccurrences(of: "\r\n", with: "\n")
        var dax: [Block] = [], mdx: [[String]] = []
        for chunk in text.components(separatedBy: "### ").dropFirst() {
            let lines = chunk.components(separatedBy: "\n")
            let body = lines.dropFirst().joined(separator: "\n")
            if lines[0].hasPrefix("-- MDX") {
                mdx = body.split(separator: "\n").map { $0.components(separatedBy: "\t") }
            } else {
                dax.append(Block(query: lines[0], table: GoldenTable(text: body)))
            }
        }
        return (dax, mdx)
    }

    /// Engine trên `.pbix`: Desktop `07-group2`, hoặc `.pbix` BI Pro ghi từ Desktop `02-items` bằng cùng các thao tác (bước 05–07).
    static func engine(biPro: Bool) throws -> DAXEngine {
        let source = steps.appendingPathComponent(biPro ? "02-items/cvproj.pbix" : "07-group2/cvproj.pbix")
        var data = try Data(contentsOf: source)
        if biPro {
            typealias Item = ModelMetadata.CalculationItemDefinition
            let share = "DIVIDE(SELECTEDMEASURE(), CALCULATE(SELECTEDMEASURE(), ALL(Financials)))"
            var changes = PBIXChanges()
            changes.modelEdits.append(.upsertCalculationGroup(previousName: "Calculation group", group: ModelMetadata.CalculationGroupDefinition(
                tableName: "Scenario", columnName: "Scenario", precedence: 10, items: [
                    Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
                    Item(name: "Share", expression: share, ordinal: 1, formatStringExpression: "\"0.00%\""),
                    Item(name: "Double", expression: "SELECTEDMEASURE() * 3", ordinal: 2),
                ])))
            changes.modelEdits.append(.upsertCalculationGroup(previousName: nil, group: ModelMetadata.CalculationGroupDefinition(
                tableName: "Scale", columnName: "Scale", precedence: 11,
                items: [Item(name: "Thousands", expression: "SELECTEDMEASURE() / 1000", ordinal: 0)])))
            data = try PBIXWriter.build(source: source, changes: changes).data
        }
        let (abf, _) = try PBIXFile(data: data).loadDataModel()
        let metadata = try ModelMetadata(sqlite: try abf.contents(named: "metadata.sqlitedb"))
        let store = ColumnStore(source: try PBIXColumnSource(abf: abf, metadata: metadata))
        try store.prefetchAll()
        return DAXEngine(store: store, catalog: Catalog(metadata: metadata))
    }
}

@Suite("025 — golden DAX nhóm tính toán (Desktop 2.160)", .enabled(if: calcGroupHeavy))
struct CalculationGroupGoldenTests {
    @Test("Truy vấn DAX khớp golden theo §5.3", arguments: [false, true])
    func daxMatchesDesktop(biPro: Bool) async throws {
        let engine = try CalcGroupGolden.engine(biPro: biPro)
        let blocks = try CalcGroupGolden.blocks().dax
        #expect(blocks.count == 6 && blocks.allSatisfy { !$0.table.rows.isEmpty })
        for block in blocks {
            #expect(engine.validate(block.query).isEmpty, "\(block.query): \(engine.validate(block.query))")
            let result = try await engine.execute(block.query)
            try #require(result.tables.count == 1, "\(block.query)")
            let mismatches = GoldenComparator.compare(golden: block.table, engine: result.tables[0])
            #expect(mismatches.isEmpty, "biPro=\(biPro) \(block.query): \(mismatches.prefix(5).map(\.description))")
        }
    }

    @Test("Giá trị và chuỗi định dạng theo mục (khối MDX): chuỗi định dạng động của Share", arguments: [false, true])
    func formatStringsMatchDesktop(biPro: Bool) async throws {
        let engine = try CalcGroupGolden.engine(biPro: biPro)
        let schema = engine.catalog.schema
        let table = try #require(schema.tables.first { $0.name == "Scenario" })
        let column = try #require(table.columns.first { $0.name == "Scenario" })
        let rows = try CalcGroupGolden.blocks().mdx
        #expect(rows.count == 6)
        for row in rows where row.count >= 4 {
            let filter = [FilterItem(column: column.id, values: [.string(row[0])])]
            let value = try await engine.evaluate(measure: row[1], table: "Financials", filters: filter)
            #expect(GoldenComparator.compareCell(golden: row[2], engine: value, goldenIsBlank: nil) == nil, "biPro=\(biPro) \(row): \(value)")
            let format = try await engine.evaluateFormatString(measure: row[1], table: "Financials", filters: filter)
            #expect(format == row[3], "biPro=\(biPro) \(row[0]) \(row[1]): \(String(describing: format))")
        }
    }
}
