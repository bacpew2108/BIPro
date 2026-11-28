// Tests for TableColumnsLibrary.
import Testing
import ColumnStore
@testable import MEngine

@Suite struct TableColumnsTests {
    private func eval(_ source: String) async throws -> MValue {
        try await MEvaluator(environment: MEnvironment()).evaluate(source: source, upTo: nil, rowLimit: nil)
    }

    @Test func promoteHeaders() async throws {
        let m = """
        let
            Source = #table({"C1", "C2"}, {{"Name", "Age"}, {"Alice", "30"}, {"Bob", "25"}}),
            Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true])
        in
            Promoted
        """
        guard case .table(let t) = try await eval(m) else { Issue.record("phải là bảng"); return }
        #expect(t.columns.map(\.name) == ["Name", "Age"])
        #expect(t.rowCount == 2)
        #expect(t.value(row: 0, column: 0) == .string("Alice"))
        #expect(t.value(row: 0, column: 1) == .string("30"))
    }

    @Test func transformColumnTypesWithConversionError() async throws {
        let m = """
        let
            Source = #table({"Val"}, {{"South"}, {"North"}, {"5"}, {null}}),
            Transformed = Table.TransformColumnTypes(Source, {{"Val", Int64.Type}})
        in
            Transformed
        """
        guard case .table(let t) = try await eval(m) else { Issue.record("phải là bảng"); return }
        #expect(t.columns[0].data.type == .integer)
        #expect(t.rowCount == 4)
        // Ô "South" và "North" bị lỗi vào errorMask
        #expect(t.error(row: 0, column: 0)?.contains("DataFormat.Error") == true)
        #expect(t.error(row: 0, column: 0)?.contains("We couldn't convert to Number.") == true)
        #expect(t.error(row: 1, column: 0)?.contains("DataFormat.Error") == true)
        // Ô "5" chuyển thành số nguyên 5, không lỗi
        #expect(t.error(row: 2, column: 0) == nil)
        #expect(t.value(row: 2, column: 0) == .integer(5))
        // Ô null giữ nguyên null
        #expect(t.error(row: 3, column: 0) == nil)
        #expect(t.value(row: 3, column: 0) == .blank)
    }

    @Test func renameAndRemoveColumns() async throws {
        let m = """
        let
            Source = #table({"A", "B", "C"}, {{1, 2, 3}}),
            Renamed = Table.RenameColumns(Source, {{"A", "A_New"}}),
            Removed = Table.RemoveColumns(Renamed, {"B"})
        in
            Removed
        """
        guard case .table(let t) = try await eval(m) else { Issue.record("phải là bảng"); return }
        #expect(t.columns.map(\.name) == ["A_New", "C"])
        #expect(t.rowCount == 1)
        #expect(t.value(row: 0, column: 0) == .double(1))
        #expect(t.value(row: 0, column: 1) == .double(3))
    }

    @Test func transformColumnTypesUsesExplicitCulture() async throws {
        let m = """
        let
            Source = #table({"Total", "Day"}, {{"1.234,50", "04/03/2026"}, {"abc", "abc"}}),
            Numeric = Table.TransformColumnTypes(Source, {{"Total", type number}}, "vi-VN"),
            British = Table.TransformColumnTypes(Numeric, {{"Day", type date}}, [Culture = "en-GB"]),
            American = Table.TransformColumnTypes(Numeric, {{"Day", type date}}, "en-US")
        in
            [BritishResult = British, AmericanResult = American]
        """
        guard case .record(let fields) = try await eval(m),
              case .table(let british) = fields.first(where: { $0.name == "BritishResult" })?.value,
              case .table(let american) = fields.first(where: { $0.name == "AmericanResult" })?.value else {
            Issue.record("Expected converted tables")
            return
        }
        #expect(british.value(row: 0, column: 0) == .double(1234.5))
        #expect(british.value(row: 0, column: 1) == .dateTime(try #require(MDates.serial(year: 2026, month: 3, day: 4))))
        #expect(american.value(row: 0, column: 1) == .dateTime(try #require(MDates.serial(year: 2026, month: 4, day: 3))))
        #expect(british.error(row: 1, column: 0)?.contains("DataFormat.Error") == true)
        #expect(british.error(row: 1, column: 1)?.contains("DataFormat.Error") == true)
    }

    @Test func typedReplacementsAndFilterMatchDesktop() async throws {
        let m = """
        let
            Input = #table({"Day", "Stamp", "Amount", "Flag"}, {
                {"2025-01-01", #datetime(2025,1,1,0,0,0), 10.5, true}, {"2025-01-02", null, 12, false}}),
            Typed = Table.TransformColumnTypes(Input, {{"Day", type date}, {"Stamp", type datetime}}, "en-US"),
            Renamed = Table.RenameColumns(Typed, {{"Day", "OrderDate"}}),
            Replaced = Table.ReplaceValue(Renamed, #date(2025,1,1), #date(2025,2,1), Replacer.ReplaceValue, {"OrderDate"}),
            Amount = Table.ReplaceValue(Replaced, 10.5, 0.25, Replacer.ReplaceValue, {"Amount"}),
            Flag = Table.ReplaceValue(Amount, true, false, Replacer.ReplaceValue, {"Flag"}),
            Filtered = Table.SelectRows(Flag, each [OrderDate] = #date(2025,2,1))
        in
            Filtered
        """
        guard case .table(let table) = try await eval(m) else {
            Issue.record("Expected a table")
            return
        }
        try #require(table.rowCount == 1)
        let date = try #require(MDates.serial(year: 2025, month: 2, day: 1))
        let stamp = try #require(MDates.serial(year: 2025, month: 1, day: 1))
        #expect(MTables.cell(table, row: 0, column: 0) == .date(date))
        #expect(MTables.cell(table, row: 0, column: 1) == .dateTime(stamp))
        #expect(table.value(row: 0, column: 2) == .double(0.25))
        #expect(table.value(row: 0, column: 3) == .boolean(false))
    }

    @Test func selectReorderDuplicateColumns() async throws {
        let m = """
        let
            Source = #table({"A", "B", "C"}, {{1, 2, 3}}),
            Selected = Table.SelectColumns(Source, {"C", "A"}),
            Reordered = Table.ReorderColumns(Source, {"B", "C", "A"}),
            Duplicated = Table.DuplicateColumn(Source, "A", "A_Copy")
        in
            [Sel = Selected, Reo = Reordered, Dup = Duplicated]
        """
        guard case .record(let f) = try await eval(m),
              case .table(let sel) = f.first(where: { $0.name == "Sel" })?.value,
              case .table(let reo) = f.first(where: { $0.name == "Reo" })?.value,
              case .table(let dup) = f.first(where: { $0.name == "Dup" })?.value else {
            Issue.record("phải là record"); return
        }
        #expect(sel.columns.map(\.name) == ["C", "A"])
        #expect(reo.columns.map(\.name) == ["B", "C", "A"])
        #expect(dup.columns.map(\.name) == ["A", "B", "C", "A_Copy"])
        #expect(dup.value(row: 0, column: 3) == .double(1))
    }

    @Test func addColumnAndAddIndexColumn() async throws {
        let m = """
        let
            Source = #table({"Qty"}, {{10}, {20}}),
            WithCustom = Table.AddColumn(Source, "DoubleQty", each [Qty] * 2),
            WithIndex = Table.AddIndexColumn(WithCustom, "Index", 0, 1, Int64.Type)
        in
            WithIndex
        """
        guard case .table(let t) = try await eval(m) else { Issue.record("phải là bảng"); return }
        #expect(t.columns.map(\.name) == ["Qty", "DoubleQty", "Index"])
        #expect(t.rowCount == 2)
        #expect(t.value(row: 0, column: 1) == .double(20))
        #expect(t.value(row: 1, column: 1) == .double(40))
        #expect(t.value(row: 0, column: 2) == .integer(0))
        #expect(t.value(row: 1, column: 2) == .integer(1))
    }

    @Test func splitColumn() async throws {
        let m = """
        let
            Source = #table({"ID", "Vung"}, {{1, "North East"}, {2, "Bac"}}),
            Split = Table.SplitColumn(Source, "Vung", Splitter.SplitTextByDelimiter(" ", QuoteStyle.Csv), {"Vung.1", "Vung.2"})
        in
            Split
        """
        guard case .table(let t) = try await eval(m) else { Issue.record("phải là bảng"); return }
        #expect(t.columns.map(\.name) == ["ID", "Vung.1", "Vung.2"])
        #expect(t.rowCount == 2)
        #expect(t.value(row: 0, column: 1) == .string("North"))
        #expect(t.value(row: 0, column: 2) == .string("East"))
        #expect(t.value(row: 1, column: 1) == .string("Bac"))
        #expect(t.value(row: 1, column: 2) == .blank) // thiếu phần 2 -> null
    }

    @Test func dynamicSplitKeepsExistingColumnsAndCellErrors() async throws {
        let m = """
        let
            Source = #table({"Code", "Code.1", "Details"}, {
                {"ab", "kept", [x = 1]}, {"ab3cd4ef5", "kept", [x = 2]},
                {error "broken", "kept", [x = 3]}, {null, "kept", [x = 4]}}),
            Split = Table.SplitColumn(Source, "Code",
                Splitter.SplitTextByCharacterTransition(each not List.Contains({"0".."9"}, _), {"0".."9"}))
        in
            Split
        """
        guard case .table(let table) = try await eval(m) else { Issue.record("Expected a split table"); return }
        #expect(table.columns.map(\.name) == ["Code.2", "Code.3", "Code.4", "Code.5", "Code.1", "Details"])
        #expect(table.value(row: 0, column: 0) == .string("ab"))
        #expect(table.value(row: 0, column: 1) == .blank)
        #expect((0..<4).map { table.value(row: 1, column: $0) } == ["ab", "3cd", "4ef", "5"].map(StoredValue.string))
        #expect((0..<4).allSatisfy { table.error(row: 2, column: $0)?.contains("broken") == true })
        #expect((0..<4).allSatisfy { table.value(row: 3, column: $0) == .blank })
        #expect(table.value(row: 1, column: 4) == .string("kept"))
        guard case .record(let details) = MTables.cell(table, row: 1, column: 5) else {
            Issue.record("Expected the original record column")
            return
        }
        #expect(details.first?.name == "x")
        #expect(details.first?.value == .number(2))
    }

    @Test func combineColumns() async throws {
        let m = """
        let
            Source = #table({"A", "B"}, {{"Hello", "World"}, {"Swift", "Language"}}),
            Combined = Table.CombineColumns(Source, {"A", "B"}, Combiner.CombineTextByDelimiter(" "), "Greeting")
        in
            Combined
        """
        guard case .table(let t) = try await eval(m) else { Issue.record("phải là bảng"); return }
        #expect(t.columns.map(\.name) == ["Greeting"])
        #expect(t.rowCount == 2)
        #expect(t.value(row: 0, column: 0) == .string("Hello World"))
        #expect(t.value(row: 1, column: 0) == .string("Swift Language"))
    }

    @Test func transformColumns() async throws {
        let m = """
        let
            Source = #table({"Product"}, {{"áo thun"}, {"quần jean"}}),
            Upper = Table.TransformColumns(Source, {{"Product", Text.Upper, type text}})
        in
            Upper
        """
        guard case .table(let t) = try await eval(m) else { Issue.record("phải là bảng"); return }
        #expect(t.rowCount == 2)
        #expect(t.value(row: 0, column: 0) == .string("ÁO THUN"))
        #expect(t.value(row: 1, column: 0) == .string("QUẦN JEAN"))
    }

    @Test func metadataFunctions() async throws {
        let m = """
        let
            Source = #table({"A", "B", "C"}, {{1, 2, 3}, {4, 5, 6}}),
            Names = Table.ColumnNames(Source),
            Rows = Table.RowCount(Source),
            Cols = Table.ColumnCount(Source)
        in
            [N = Names, R = Rows, C = Cols]
        """
        guard case .record(let f) = try await eval(m),
              case .list(let names) = f.first(where: { $0.name == "N" })?.value,
              case .number(let rows) = f.first(where: { $0.name == "R" })?.value,
              case .number(let cols) = f.first(where: { $0.name == "C" })?.value else {
            Issue.record("phải là record"); return
        }
        #expect(names == [.text("A"), .text("B"), .text("C")])
        #expect(rows == 2)
        #expect(cols == 3)
    }
}
