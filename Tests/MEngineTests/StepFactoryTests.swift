// Phase F, T055: MQuery (tách/dựng let … in) và StepFactory (lệnh Ribbon → bước M). Kỳ vọng là M nguyên văn Desktop 2.159
// ở `docs/phase-f-evidence/vm-f3/QUAN-SAT.md` mục 1 và `golden/chuoi-1.m`, `chuoi-2.m` (VM-F3).
import Testing
import ColumnStore
@testable import MEngine

@Suite struct MQueryTests {
    @Test func tachChuoi1ThanhMuoiChinBuoc() throws {
        let q = try MQuery.parse(GoldenFixtures.golden("chuoi-1.m"))
        #expect(q.steps.count == 19)
        #expect(q.steps.map(\.name).prefix(4) == ["Source", "Sales_Sheet", "Promoted Headers", "Changed Type"])
        #expect(q.steps[1].expression == #"Source{[Item="Sales",Kind="Sheet"]}[Data]"#)
        #expect(q.steps[4].expression == #"Table.Sort(#"Changed Type",{{"OrderDate", Order.Ascending}})"#)
        #expect(q.steps.last?.name == "Pivoted Column")
        #expect(q.resultName == "Pivoted Column")
    }

    @Test func dungLaiVaTachLaiRaCungCacBuoc() throws {
        for file in ["chuoi-1.m", "chuoi-2.m"] {
            let q = try MQuery.parse(GoldenFixtures.golden(file))
            let again = try MQuery.parse(q.source)
            #expect(again == q)
            _ = try MParser.parse(q.source)
        }
    }

    @Test func dungLaiDungDangDesktop() {
        let q = MQuery(steps: [MStep(name: "Source", expression: "#table({\"A\"}, {{1}})"),
                               MStep(name: "Changed Type", expression: "Table.Skip(Source,0)")], resultName: "Changed Type")
        #expect(q.source == "let\n    Source = #table({\"A\"}, {{1}}),\n    #\"Changed Type\" = Table.Skip(Source,0)\nin\n    #\"Changed Type\"")
    }

    @Test func letLongNhauVaChuoiCoDauPhayKhongBiCat() throws {
        let q = try MQuery.parse("let\n  A = {1, 2, 3},\n  B = let x = 1, y = 2 in x + y,\n  C = \"a, in, b\"\nin\n  B")
        #expect(q.steps.map(\.name) == ["A", "B", "C"])
        #expect(q.steps[1].expression == "let x = 1, y = 2 in x + y")
        #expect(q.steps[2].expression == "\"a, in, b\"")
        #expect(q.resultName == "B")
    }

    @Test func biThuongKhongPhaiLetThanhMotBuocSource() throws {
        let q = try MQuery.parse("#table({\"A\"}, {{1}})")
        #expect(q.steps == [MStep(name: "Source", expression: "#table({\"A\"}, {{1}})")])
        #expect(q.resultName == "Source")
    }

    @Test func loiCuPhapKemViTri() {
        #expect(throws: MSyntaxError.self) { try MQuery.parse("let A = 1, B =  in B") }
        #expect(throws: MSyntaxError.self) { try MQuery.parse("let A = 1") }
    }

    @Test func chenBuocGiuaNoiLaiBuocKeTiep() throws {
        // QUAN-SAT mục 2: bước chèn nằm ngay sau bước đang chọn; bước kế tiếp đổi tham chiếu sang bước mới.
        var q = try MQuery.parse("let\n  Source = 1,\n  #\"Removed Columns\" = Table.RemoveColumns(Source,{\"Price\"}),\n  #\"Removed Top Rows\" = Table.Skip(#\"Removed Columns\",2)\nin\n  #\"Removed Top Rows\"")
        let inserted = StepFactory.steps(for: .keepTopRows(100), after: "Source", existingNames: Set(q.steps.map(\.name)))
        q.insert(inserted, afterStepAt: 0)
        #expect(q.steps.map(\.name) == ["Source", "Kept First Rows", "Removed Columns", "Removed Top Rows"])
        #expect(q.steps[1].expression == "Table.FirstN(Source,100)")
        // Bước kế tiếp trỏ vào bước mới (như Desktop: bước sau đổi tham chiếu sang bước vừa chèn).
        #expect(q.steps[2].expression == #"Table.RemoveColumns(#"Kept First Rows",{"Price"})"#)
        // Bước xa hơn không phụ thuộc Source nên giữ nguyên.
        #expect(q.steps[3].expression == #"Table.Skip(#"Removed Columns",2)"#)
        #expect(q.resultName == "Removed Top Rows")
    }

    @Test func chenSauBuocCuoiDoiKetQua() throws {
        var q = try MQuery.parse("let Source = 1 in Source")
        q.insert(StepFactory.steps(for: .reverseRows, after: "Source", existingNames: ["Source"]), afterStepAt: 0)
        #expect(q.steps.map(\.name) == ["Source", "Reversed Rows"])
        #expect(q.resultName == "Reversed Rows")
    }

    @Test func xoaBuocNoiBuocSauVeBuocTruoc() throws {
        // [SUY ĐOÁN] Desktop khi xoá bước giữa: bước phụ thuộc trỏ về bước đứng trước bước bị xoá.
        var q = try MQuery.parse("let\n  Source = 1,\n  A = f(Source),\n  B = g(A)\nin\n  B")
        q.removeStep(at: 1)
        #expect(q.steps.map(\.name) == ["Source", "B"])
        #expect(q.steps[1].expression == "g(Source)")
        q.removeStep(at: 1)
        #expect(q.resultName == "Source")
    }

    @Test func doiTenBuocSuaThamChieuSau() throws {
        var q = try MQuery.parse("let\n  Source = 1,\n  A = f(Source),\n  B = g(A, [A = 2])\nin\n  B")
        q.renameStep(at: 1, to: "Bước mới")
        #expect(q.steps[1].name == "Bước mới")
        #expect(q.steps[2].expression == #"g(#"Bước mới", [A = 2])"#)   // tên trường [A = 2] không đổi
        q.renameStep(at: 2, to: "Z")
        #expect(q.resultName == "Z")
    }

    @Test func tenKhongPhaiDinhDanhThiBocNgoac() {
        #expect(MQuery.reference(to: "Source") == "Source")
        #expect(MQuery.reference(to: "Sales_Sheet") == "Sales_Sheet")
        #expect(MQuery.reference(to: "Changed Type") == "#\"Changed Type\"")
        #expect(MQuery.reference(to: "Đổi \"kiểu\"") == "#\"Đổi \"\"kiểu\"\"\"")
        #expect(MQuery.reference(to: "let") == "#\"let\"")
        #expect(MQuery.reference(to: "1st") == "#\"1st\"")
    }
}

@Suite struct StepFactoryTests {
    private func one(_ command: StepCommand, after previous: String, existing: Set<String> = []) -> MStep {
        let steps = StepFactory.steps(for: command, after: previous, existingNames: existing)
        #expect(steps.count == 1)
        return steps[0]
    }

    private func expect(_ command: StepCommand, after previous: String, name: String, _ expression: String, existing: Set<String> = [],
                        sourceLocation: SourceLocation = #_sourceLocation) {
        let step = one(command, after: previous, existing: existing)
        #expect(step.name == name, sourceLocation: sourceLocation)
        #expect(step.expression == expression, sourceLocation: sourceLocation)
    }

    @Test func lenhRibbonKhopMNguyenVanDesktop() {
        expect(.sortRows([SortKey(column: "OrderDate", descending: false)]), after: "Changed Type",
               name: "Sorted Rows", #"Table.Sort(#"Changed Type",{{"OrderDate", Order.Ascending}})"#)
        expect(.sortRows([SortKey(column: "Qty", descending: true), SortKey(column: "OrderDate", descending: false)]), after: "Source",
               name: "Sorted Rows", #"Table.Sort(Source,{{"Qty", Order.Descending}, {"OrderDate", Order.Ascending}})"#)
        expect(.removeColumns(["Price"]), after: "Sorted Rows", name: "Removed Columns", #"Table.RemoveColumns(#"Sorted Rows",{"Price"})"#)
        expect(.renameColumns([ColumnRename(old: "Region", new: "Vung")]), after: "Removed Columns",
               name: "Renamed Columns", #"Table.RenameColumns(#"Removed Columns",{{"Region", "Vung"}})"#)
        expect(.replaceValue(old: .text("North"), new: .text("Bac"), columns: ["Vung"]), after: "Renamed Columns",
               name: "Replaced Value", #"Table.ReplaceValue(#"Renamed Columns","North","Bac",Replacer.ReplaceText,{"Vung"})"#)
        expect(.filterEquals(column: "Qty", values: [.number(1), .number(2)]), after: "Replaced Value",
               name: "Filtered Rows", #"Table.SelectRows(#"Replaced Value", each ([Qty] = 1 or [Qty] = 2))"#)
        expect(.addIndexColumn(start: 0, step: 1), after: "Filtered Rows",
               name: "Added Index", #"Table.AddIndexColumn(#"Filtered Rows", "Index", 0, 1, Int64.Type)"#)
        expect(.addCustomColumn(name: "Custom", formula: "[Qty] * 2"), after: "Added Index",
               name: "Added Custom", #"Table.AddColumn(#"Added Index", "Custom", each [Qty] * 2)"#)
        expect(.reverseRows, after: "Added Custom", name: "Reversed Rows", #"Table.ReverseRows(#"Added Custom")"#)
        expect(.fillDown(["Vung"]), after: "Reversed Rows", name: "Filled Down", #"Table.FillDown(#"Reversed Rows",{"Vung"})"#)
        expect(.format(.uppercase, columns: ["Product"]), after: "Changed Type1",
               name: "Uppercased Text", #"Table.TransformColumns(#"Changed Type1",{{"Product", Text.Upper, type text}})"#)
        expect(.groupByCount(keys: ["Product"], newColumn: "Count"), after: "Uppercased Text",
               name: "Grouped Rows", #"Table.Group(#"Uppercased Text", {"Product"}, {{"Count", each Table.RowCount(_), Int64.Type}})"#)
        expect(.unpivotOtherColumns(keep: ["Product"]), after: "Grouped Rows",
               name: "Unpivoted Other Columns", #"Table.UnpivotOtherColumns(#"Grouped Rows", {"Product"}, "Attribute", "Value")"#)
        expect(.pivot(attributeColumn: "Attribute", valueColumn: "Value"), after: "Unpivoted Other Columns",
               name: "Pivoted Column",
               #"Table.Pivot(#"Unpivoted Other Columns", List.Distinct(#"Unpivoted Other Columns"[Attribute]), "Attribute", "Value", List.Sum)"#)
        expect(.removeDuplicates(["Vung"]), after: "Replaced Value", name: "Removed Duplicates", #"Table.Distinct(#"Replaced Value", {"Vung"})"#)
        expect(.keepTopRows(100), after: "Changed Type", name: "Kept First Rows", #"Table.FirstN(#"Changed Type",100)"#)
        expect(.removeTopRows(2), after: "Removed Columns", name: "Removed Top Rows", #"Table.Skip(#"Removed Columns",2)"#)
        expect(.replaceErrors([ErrorReplacement(column: "Region", value: .number(0))]), after: "Changed Type1",
               name: "Replaced Errors", #"Table.ReplaceErrorValues(#"Changed Type1", {{"Region", 0}})"#)
        expect(.promoteHeaders, after: "Sales_Sheet",
               name: "Promoted Headers", #"Table.PromoteHeaders(Sales_Sheet, [PromoteAllScalars=true])"#)
    }

    @Test func doiKieuGhiKieuDesktop() {
        expect(.changeType([ColumnTypeChange(column: "OrderID", type: .wholeNumber), ColumnTypeChange(column: "OrderDate", type: .date),
                            ColumnTypeChange(column: "Region", type: .text), ColumnTypeChange(column: "Price", type: .decimal)]),
               after: "Promoted Headers", name: "Changed Type",
               #"Table.TransformColumnTypes(#"Promoted Headers",{{"OrderID", Int64.Type}, {"OrderDate", type date}, {"Region", type text}, {"Price", type number}})"#)
    }

    @Test func tenBuocTrungThemSo() {
        expect(.changeType([ColumnTypeChange(column: "Region", type: .wholeNumber)]), after: "Removed Top Rows",
               name: "Changed Type1", #"Table.TransformColumnTypes(#"Removed Top Rows",{{"Region", Int64.Type}})"#,
               existing: ["Source", "Changed Type"])
        expect(.keepTopRows(5), after: "Source", name: "Kept First Rows2", "Table.FirstN(Source,5)",
               existing: ["Kept First Rows", "Kept First Rows1"])
    }

    @Test func tachCotTheoDauPhanCachSinhHaiBuoc() {
        let steps = StepFactory.steps(for: .splitByDelimiter(column: "Vung", delimiter: " ", into: ["Vung.1", "Vung.2"]),
                                      after: "Filled Down", existingNames: ["Changed Type", "Changed Type1"])
        #expect(steps.map(\.name) == ["Split Column by Delimiter", "Changed Type2"])
        #expect(steps[0].expression == #"Table.SplitColumn(#"Filled Down", "Vung", Splitter.SplitTextByDelimiter(" ", QuoteStyle.Csv), {"Vung.1", "Vung.2"})"#)
        #expect(steps[1].expression == #"Table.TransformColumnTypes(#"Split Column by Delimiter",{{"Vung.1", type text}, {"Vung.2", type text}})"#)
    }

    @Test func kyTuDacBietTrongTenVaGiaTriDuocThoat() {
        let step = one(.renameColumns([ColumnRename(old: "a\"b", new: "c d")]), after: "Source")
        #expect(step.expression == #"Table.RenameColumns(Source,{{"a""b", "c d"}})"#)
        #expect(one(.replaceValue(old: .null, new: .logical(true), columns: ["X"]), after: "Source").expression
                == #"Table.ReplaceValue(Source,null,true,Replacer.ReplaceValue,{"X"})"#)
        #expect(one(.filterEquals(column: "Tên", values: [.text("a")]), after: "Source").expression == #"Table.SelectRows(Source, each ([Tên] = "a"))"#)
        #expect(one(.filterEquals(column: "Order Date", values: [.number(1.5)]), after: "Source").expression
                == #"Table.SelectRows(Source, each ([Order Date] = 1.5))"#)
    }

    @Test func filterMatchesDateTimeAndQuotesFieldName() async throws {
        var query = try MQuery.parse(#"let Source = #table({"Date [Local]"}, {{#datetime(2026,3,4,12,1,2.25)}, {#datetime(2026,3,4,12,1,2)}}) in Source"#)
        let cache = MPreviewCache(environment: MEnvironment())
        guard case .table(let source) = try await cache.preview(query, stepIndex: 0) else {
            Issue.record("Expected a table")
            return
        }
        let literal = try #require(MLiteral(source.value(row: 0, column: 0)))
        query.insert([one(.filterEquals(column: "Date [Local]", values: [literal]), after: "Source")], afterStepAt: 0)
        guard case .table(let result) = try await cache.preview(query, stepIndex: 1) else {
            Issue.record("Expected a filtered table")
            return
        }
        #expect(result.rowCount == 1)
        #expect(result.value(row: 0, column: 0) == source.value(row: 0, column: 0))
    }

    @Test func pivotAggregationsUseTypedHeadersAndKeepCellErrors() async throws {
        let source = try MQuery.parse(#"let Source = #table({"Key", "Year [Code]", "Value"}, {{1, 2025, 4}, {1, 2025, null}, {1, 2026, 9}, {2, 2026, 8}}) in Source"#)
        let cache = MPreviewCache(environment: MEnvironment())
        for (aggregation, expected) in [(PivotAggregation.countAll, 2.0), (.countNonNull, 1.0), (.maximum, 4.0)] {
            var query = source
            let command = StepCommand.pivot(attributeColumn: "Year [Code]", valueColumn: "Value", aggregation: aggregation,
                                            convertAttributeToText: true)
            query.insert([one(command, after: "Source")], afterStepAt: 0)
            guard case .table(let result) = try await cache.preview(query, stepIndex: 1) else {
                Issue.record("Expected a pivot table")
                return
            }
            #expect(result.columns.map(\.name) == ["Key", "2025", "2026"])
            #expect(result.value(row: 0, column: 1) == .double(expected))
            #expect(result.value(row: 1, column: 1) == .blank)
        }

        var query = source
        let unaggregated = one(.pivot(attributeColumn: "Year [Code]", valueColumn: "Value", aggregation: .noAggregation,
                                      convertAttributeToText: true), after: "Source")
        query.insert([unaggregated], afterStepAt: 0)
        guard case .table(let result) = try await cache.preview(query, stepIndex: 1) else {
            Issue.record("Expected a pivot table")
            return
        }
        #expect(result.error(row: 0, column: 1)?.contains("too many elements") == true)
        #expect(result.value(row: 0, column: 2) == .double(9))
    }

    @Test func positionalRowCommandsKeepTheExpectedRows() async throws {
        let source = #"let Source = #table({"ID"}, {{1},{2},{3},{4},{5},{6}}) in Source"#
        let cases: [(StepCommand, [Double])] = [
            (.keepBottomRows(2), [5, 6]),
            (.keepRowRange(offset: 2, count: 2), [3, 4]),
            (.keepRowRange(offset: 5, count: 100), [6]),
            (.keepRowRange(offset: 100, count: 1), []),
            (.removeBottomRows(2), [1, 2, 3, 4]),
            (.removeAlternateRows(offset: 1, remove: 1, keep: 2), [1, 3, 4, 6]),
        ]
        for (command, ids) in cases {
            let table = try await evaluateStep(command, source: source)
            #expect((0..<table.rowCount).map { table.value(row: $0, column: 0) } == ids.map(StoredValue.double))
        }
    }

    @Test func keepDuplicatesRetainsEveryMatchingRowInOrder() async throws {
        let source = #"let Source = #table(type table [ID=number, Count=nullable text, Day=date], {{1,"a",#date(2025,1,1)},{2,"b",#date(2025,1,1)},{3,"a",#date(2025,1,1)},{4,"A",#date(2025,1,1)},{5,null,#date(2025,1,1)},{6,null,#date(2025,1,1)}}) in Source"#
        let table = try await evaluateStep(.keepDuplicates(["Count"]), source: source)
        #expect(table.columns.map(\.name) == ["ID", "Count", "Day"])
        #expect(table.columns.last?.sourceType == .date)
        #expect((0..<table.rowCount).map { table.value(row: $0, column: 0) } == [1, 3, 5, 6].map { .double(Double($0)) })
    }

    @Test func rowFiltersDistinguishBlankValuesFromErrors() async throws {
        let source = """
            let
                Raw = #table({"Label", "Qty", "Flag"}, {{"", null, null}, {null, null, null},
                    {" ", null, null}, {null, "0", null}, {null, null, false}, {null, "invalid", null},
                    {error "Label error", null, null}}),
                Source = Table.TransformColumnTypes(Raw, {{"Qty", Int64.Type}})
            in
                Source
            """
        let nonblank = try await evaluateStep(.removeBlankRows, source: source)
        #expect(nonblank.rowCount == 5)
        #expect(nonblank.value(row: 0, column: 0) == .string(" "))
        #expect(nonblank.value(row: 1, column: 1) == .integer(0))
        #expect(nonblank.value(row: 2, column: 2) == .boolean(false))
        #expect(nonblank.error(row: 3, column: 1) != nil)
        #expect(nonblank.error(row: 4, column: 0) != nil)

        let kept = try await evaluateStep(.keepErrorRows(["Qty"]), source: source)
        #expect(kept.rowCount == 1 && kept.error(row: 0, column: 1) != nil)
        let removed = try await evaluateStep(.removeErrorRows(["Qty"]), source: source)
        #expect(removed.rowCount == 6 && removed.error(row: 5, column: 0) != nil)
        let allRemoved = try await evaluateStep(.removeErrorRows([]), source: source)
        #expect(allRemoved.rowCount == 5 && allRemoved.errorMask.isEmpty)
    }

    @Test func characterTransitionStepsPreserveEveryPart() async throws {
        let cases: [(TextSplitTransition, String, [String])] = [
            (.lowercaseToUppercase, "đỏVàngXanh", ["đỏ", "Vàng", "Xanh"]),
            (.uppercaseToLowercase, "AbCd", ["A", "bC", "d"]),
            (.digitToNonDigit, "01AB2CD3", ["01", "AB2", "CD3"]),
            (.nonDigitToDigit, "AB12-CD3EF4", ["AB", "12-CD", "3EF", "4"]),
        ]
        for (transition, input, parts) in cases {
            let source = #"let Source = #table({"Code"}, {{"\#(input)"}}) in Source"#
            let table = try await evaluateStep(.splitByTransition(column: "Code", transition: transition), source: source)
            #expect(table.columns.map(\.name) == parts.indices.map { "Code.\($0 + 1)" })
            #expect(table.columns.indices.map { table.value(row: 0, column: $0) } == parts.map(StoredValue.string))
        }
    }

    @Test func splitByPositionsUsesZeroBasedOffsetsAndKeepsNulls() async throws {
        let source = #"let Source = #table({"Code"}, {{"ABC|12345"}, {null}}) in Source"#
        let names = ["Code.1", "Code.2", "Code.3"]
        let table = try await evaluateStep(.splitByPositions(column: "Code", positions: [0, 3, 4], into: names), source: source)
        #expect(table.columns.map(\.name) == names)
        #expect(table.columns.indices.map { table.value(row: 0, column: $0) } == ["ABC", "|", "12345"].map(StoredValue.string))
        #expect(table.columns.indices.allSatisfy { table.value(row: 1, column: $0) == .blank })
    }

    private func evaluateStep(_ command: StepCommand, source: String) async throws -> TableData {
        var query = try MQuery.parse(source)
        let steps = StepFactory.steps(for: command, after: query.resultName, existingNames: Set(query.steps.map(\.name)))
        query.insert(steps, afterStepAt: query.steps.count - 1)
        let cache = MPreviewCache(environment: MEnvironment())
        let value = try await cache.preview(query, stepIndex: query.steps.count - 1)
        guard case .table(let table) = value else { throw MError.expression("Expected a table") }
        return table
    }

    @Test func tatCaBuocSinhRaPhanTichDuoc() throws {
        let commands: [StepCommand] = [
            .promoteHeaders, .changeType([ColumnTypeChange(column: "A", type: .wholeNumber)]), .sortRows([SortKey(column: "A", descending: true)]),
            .removeColumns(["B"]), .renameColumns([ColumnRename(old: "A", new: "X Y")]), .reverseRows, .fillDown(["X Y"]), .fillUp(["X Y"]),
            .keepTopRows(3), .removeTopRows(1), .removeDuplicates(["X Y"]), .addIndexColumn(start: 1, step: 1),
            .addCustomColumn(name: "C", formula: "[Index] * 2"), .format(.trim, columns: ["X Y"]),
            .groupByCount(keys: ["X Y"], newColumn: "N"), .unpivotOtherColumns(keep: ["X Y"]), .pivot(attributeColumn: "Attribute", valueColumn: "Value"),
        ]
        var q = MQuery(steps: [MStep(name: "Source", expression: "1")], resultName: "Source")
        for command in commands {
            let names = Set(q.steps.map(\.name))
            q.insert(StepFactory.steps(for: command, after: q.resultName, existingNames: names), afterStepAt: q.steps.count - 1)
        }
        #expect(q.steps.count == commands.count + 1)
        _ = try MParser.parse(q.source)
        #expect(Set(q.steps.map(\.name)).count == q.steps.count)
    }

    @Test func chuoiLenhGiongGoldenTungBuoc() throws {
        // Dựng lại chuỗi 2 của Desktop bằng lệnh Ribbon: mỗi bước sinh ra phải trùng nguyên văn golden.
        let golden = try MQuery.parse(GoldenFixtures.golden("chuoi-2.m"))
        let commands: [StepCommand] = [
            .keepTopRows(100), .removeColumns(["Price"]), .removeTopRows(2),
            .changeType([ColumnTypeChange(column: "Region", type: .wholeNumber)]), .replaceErrors([ErrorReplacement(column: "Region", value: .number(0))]),
        ]
        var q = MQuery(steps: Array(golden.steps.prefix(4)), resultName: golden.steps[3].name)   // đến "Changed Type"
        for command in commands {
            q.insert(StepFactory.steps(for: command, after: q.resultName, existingNames: Set(q.steps.map(\.name))), afterStepAt: q.steps.count - 1)
        }
        #expect(q.steps.map(\.name) == golden.steps.map(\.name))
        #expect(q.steps.map(\.expression) == golden.steps.map(\.expression))
    }

    @Test func truyVanDungTuLenhChayRaCungBangGolden() async throws {
        guard let promoted = try await GoldenFixtures.salesPromoted(), let expected = try await GoldenFixtures.run("chuoi-2.m") else { return }
        let types = ["OrderID": MColumnType.wholeNumber, "OrderDate": .date, "Region": .text, "CustomerID": .wholeNumber,
                     "Product": .text, "Qty": .wholeNumber, "Price": .decimal, "Amount": .decimal]
        let commands: [StepCommand] = [
            .changeType(promoted.columns.map { ColumnTypeChange(column: $0.name, type: types[$0.name]!) }),
            .keepTopRows(100), .removeColumns(["Price"]), .removeTopRows(2),
            .changeType([ColumnTypeChange(column: "Region", type: .wholeNumber)]), .replaceErrors([ErrorReplacement(column: "Region", value: .number(0))]),
        ]
        var q = MQuery(steps: [MStep(name: "Promoted Headers", expression: "Promoted")], resultName: "Promoted Headers")
        for command in commands {
            q.insert(StepFactory.steps(for: command, after: q.resultName, existingNames: Set(q.steps.map(\.name))), afterStepAt: q.steps.count - 1)
        }
        let env = MEnvironment(bindings: ["Promoted": .table(promoted)])
        let result = try await MEvaluator(environment: env).evaluate(source: q.source)
        #expect(result == expected)
    }
}

/// Lệnh nâng cao (T069). Biểu thức theo cú pháp M chuẩn; tên bước và dạng chưa đối chiếu Desktop (T067): [SUY ĐOÁN].
@Suite struct AdvancedStepFactoryTests {
    @Test func mergeSinhNestedJoin() {
        let steps = StepFactory.steps(for: .merge(otherQuery: "Order Lines", leftKeys: ["ID"], rightKeys: ["Cust"], kind: .fullOuter, newColumn: "Order Lines"),
                                      after: "Source", existingNames: ["Source"])
        #expect(steps.map(\.name) == ["Merged Queries"])
        #expect(steps[0].expression == #"Table.NestedJoin(Source, {"ID"}, #"Order Lines", {"Cust"}, "Order Lines", JoinKind.FullOuter)"#)
    }

    @Test func expandCoTienTo() {
        let steps = StepFactory.steps(for: .expandColumn(column: "Orders", names: ["Amt", "Qty"], prefixed: true),
                                      after: "Merged Queries", existingNames: [])
        #expect(steps[0].name == "Expanded Orders")
        #expect(steps[0].expression == #"Table.ExpandTableColumn(#"Merged Queries", "Orders", {"Amt", "Qty"}, {"Orders.Amt", "Orders.Qty"})"#)
    }

    @Test func appendNoiNhieuTruyVan() {
        let steps = StepFactory.steps(for: .append(queries: ["B", "C d"]), after: "Source", existingNames: [])
        #expect(steps[0].expression == #"Table.Combine({Source, B, #"C d"})"#)
    }

    @Test func groupByNhieuPhep() {
        let steps = StepFactory.steps(for: .groupBy(keys: ["Region", "Prod"], aggregates: [
            GroupAggregate(name: "Total", operation: .sum, column: "Amt"), GroupAggregate(name: "N", operation: .countRows),
            GroupAggregate(name: "D", operation: .countDistinctRows)]), after: "Source", existingNames: [])
        #expect(steps[0].expression == #"Table.Group(Source, {"Region", "Prod"}, {{"Total", each List.Sum([Amt]), type nullable number}, {"N", each Table.RowCount(_), Int64.Type}, {"D", each Table.RowCount(Table.Distinct(_)), Int64.Type}})"#)
    }
}
