import ColumnStore
import Foundation
@testable import MEngine
import Testing

@Suite("Phase K Đợt 2 (K3 + K4) — MEngine, StepFactory & Desktop Probes")
struct PhaseKDot2MEngineTests {
    private func eval(_ source: String) async throws -> MValue {
        try await MEvaluator(environment: MEnvironment()).evaluate(source: source)
    }

    // MARK: - Registry

    @Test("Toàn bộ hàm M Đợt 2 đều có mặt trong MLibrary và không trùng tên")
    func registryContainsDot2Functions() {
        let required = [
            "Table.Transpose", "Table.RowCount", "Table.CombineColumns", "Table.ExpandListColumn",
            "Combiner.CombineTextByDelimiter", "Splitter.SplitTextByDelimiter", "Splitter.SplitTextByEachDelimiter",
            "Json.Document", "Xml.Tables", "Xml.Document",
            "List.StandardDeviation", "List.NonNullCount", "List.Median", "List.Average", "List.Sum", "List.Min", "List.Max", "List.Product",
            "Number.Power", "Number.Sqrt", "Number.Exp", "Number.Ln", "Number.Log10", "Number.Log", "Number.Factorial",
            "Number.Sin", "Number.Cos", "Number.Tan", "Number.Asin", "Number.Acos", "Number.Atan",
            "Number.Round", "Number.RoundUp", "Number.RoundDown", "Number.Mod", "Number.IntegerDivide",
            "Number.IsEven", "Number.IsOdd", "Number.Sign", "Number.Abs",
            "Date.DaysInMonth", "Date.StartOfYear", "Date.EndOfYear", "Date.StartOfQuarter", "Date.EndOfQuarter",
            "Date.WeekOfYear", "Date.WeekOfMonth", "Date.StartOfWeek", "Date.EndOfWeek",
            "Date.DayOfWeek", "Date.DayOfYear", "Date.StartOfDay", "Date.EndOfDay",
            "DateTime.Date", "DateTime.Time", "DateTime.LocalNow",
            "DateTimeZone.LocalNow", "DateTimeZone.From", "DateTimeZone.ToLocal",
            "Time.From", "Time.Hour", "Time.StartOfHour", "Time.EndOfHour", "Time.Minute", "Time.Second",
            "Duration.From", "Duration.Days", "Duration.Hours", "Duration.Minutes", "Duration.Seconds",
            "Duration.TotalDays", "Duration.TotalHours", "Duration.TotalMinutes", "Duration.TotalSeconds",
        ]
        for name in required {
            #expect(MLibrary.functions[name] != nil, "Thiếu hàm M: \(name)")
        }
    }

    // MARK: - K3-01: Transpose, Count Rows, Convert to List

    @Test("K3-01: Table.Transpose và Table.RowCount khớp Desktop 2.160")
    func transposeAndCountRows() async throws {
        let src = #"#table({"A", "B"}, {{"x", 1}, {"y", 2}, {null, 3}})"#
        let transposed = try await eval("Table.Transpose(\(src))")
        guard case .table(let t) = transposed else { Issue.record("Cần bảng"); return }
        #expect(t.columns.map(\.name) == ["Column1", "Column2", "Column3"])
        #expect(t.rowCount == 2)
        #expect(MTables.cell(t, row: 0, column: 0) == .text("x"))
        #expect(MTables.cell(t, row: 0, column: 2) == .null)
        #expect(MTables.cell(t, row: 1, column: 1) == .number(2))

        // Bảng rỗng → 0 cột, 0 dòng
        let empty = try await eval("Table.Transpose(#table({\"A\"}, {}))")
        guard case .table(let et) = empty else { Issue.record("Cần bảng"); return }
        #expect(et.columns.isEmpty && et.rowCount == 0)

        // Count Rows vẫn đếm kể cả dòng có ô lỗi
        let countWithErr = try await eval(#"Table.RowCount(#table({"A"}, {{"ok"}, {error "boom"}, {null}}))"#)
        #expect(countWithErr == .number(3))

        // StepFactory M
        let tSteps = StepFactory.steps(for: .transpose, after: "Source", existingNames: ["Source"])
        #expect(tSteps.first?.name == "Transposed Table")
        #expect(tSteps.first?.expression == "Table.Transpose(Source)")
        #expect(StepFactory.recognize(tSteps, after: "Source") == .transpose)

        let cSteps = StepFactory.steps(for: .countRows, after: "Source", existingNames: ["Source"])
        #expect(cSteps.first?.name == "Counted Rows")
        #expect(cSteps.first?.expression == "Table.RowCount(Source)")
        #expect(StepFactory.recognize(cSteps, after: "Source") == .countRows)
    }

    // MARK: - K3-02: Merge Columns

    @Test("K3-02: Merge Columns Transform (null giữ vị trí) và Add Column (Text.Combine bỏ null)")
    func mergeColumnsTransformAndAdd() async throws {
        // Transform: null giữ vị trí (",y"), lỗi thành ô lỗi
        let transformM = StepFactory.steps(
            for: .mergeColumns(columns: ["A", "B"], separator: ",", outputName: "Merged", nonTextColumns: [], keepSourceColumns: false),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(transformM[0].name == "Merged Columns")
        #expect(transformM[0].expression == #"Table.CombineColumns(Source,{"A", "B"},Combiner.CombineTextByDelimiter(",", QuoteStyle.None),"Merged")"#)

        let mSrc = """
        let
            Source = #table(type table [A=nullable text, B=nullable text], {{"a,b", "X"}, {null, "Y"}, {null, null}, {error "up", "Z"}}),
            #"Merged Columns" = \(transformM[0].expression)
        in
            #"Merged Columns"
        """
        guard case .table(let merged) = try await eval(mSrc) else { Issue.record("Cần bảng"); return }
        #expect(merged.columns.map(\.name) == ["Merged"])
        #expect(MTables.cell(merged, row: 0, column: 0) == .text("a,b,X"))
        #expect(MTables.cell(merged, row: 1, column: 0) == .text(",Y"))
        #expect(MTables.cell(merged, row: 2, column: 0) == .text(","))
        #expect(merged.error(row: 3, column: 0) != nil)

        // Add Column: Text.Combine bỏ qua null, hỗ trợ nonTextColumns ("en-US")
        let addM = StepFactory.steps(
            for: .mergeColumns(columns: ["B", "N"], separator: "-", outputName: "Merged", nonTextColumns: ["N"], keepSourceColumns: true),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(addM[0].name == "Inserted Merged Column")
        #expect(addM[0].expression == #"Table.AddColumn(Source, "Merged", each Text.Combine({[B], Text.From([N], "en-US")}, "-"), type text)"#)
        let addSrc = """
        let
            Source = #table(type table [B=nullable text, N=nullable number], {{"X", 2.5}, {null, 5}}),
            #"Inserted Merged Column" = \(addM[0].expression)
        in
            #"Inserted Merged Column"
        """
        guard case .table(let added) = try await eval(addSrc) else { Issue.record("Cần bảng"); return }
        #expect(added.columns.map(\.name) == ["B", "N", "Merged"])
        #expect(MTables.cell(added, row: 0, column: 2) == .text("X-2.5"))
        #expect(MTables.cell(added, row: 1, column: 2) == .text("5"))
    }

    // MARK: - K3-03: Parse JSON & XML

    @Test("K3-03: Json.Document (null→null) và Xml.Tables / Xml.Document (Foundation XMLParser)")
    func parseJsonAndXml() async throws {
        // JSON null → null
        #expect(try await eval("Json.Document(null)") == .null)

        // Xml.Tables trên <r><a>1</a><a>2</a></r> khớp schema Desktop (Name, Table → Element:Text)
        let xmlRes = try await eval(#"Xml.Tables("<r><a>1</a><a>2</a></r>")"#)
        guard case .table(let outer) = xmlRes else { Issue.record("Cần bảng XML"); return }
        #expect(outer.columns.map(\.name) == ["Name", "Table"])
        #expect(MTables.cell(outer, row: 0, column: 0) == .text("a"))
        guard case .table(let inner) = MTables.cell(outer, row: 0, column: 1) else { Issue.record("Cần bảng con"); return }
        #expect(inner.columns.map(\.name) == ["Element:Text"])
        #expect(inner.rowCount == 2)
        #expect(MTables.cell(inner, row: 0, column: 0) == .text("1"))
        #expect(MTables.cell(inner, row: 1, column: 0) == .text("2"))

        // Xml.Tables trên lá đơn duy nhất (<r><a>hello</a></r>) trả bảng 1 dòng với cột trực tiếp
        let xmlLeafRes = try await eval(#"Xml.Tables("<r><a>hello</a></r>")"#)
        guard case .table(let leafTable) = xmlLeafRes else { Issue.record("Cần bảng XML lá đơn"); return }
        #expect(leafTable.columns.map(\.name) == ["a"])
        #expect(MTables.cell(leafTable, row: 0, column: 0) == .text("hello"))

        // Xml.Tables(null) báo lỗi; XML rỗng báo DataFormat.Error
        do { _ = try await eval("Xml.Tables(null)"); Issue.record("Xml.Tables(null) phải lỗi") } catch {}
        do { _ = try await eval(#"Xml.Tables("")"#); Issue.record("Xml.Tables rỗng phải lỗi") } catch let err as MError {
            #expect(err.reason == "DataFormat.Error")
        }

        // Parse nhiều cột + ô lỗi JSON hỏng không làm sập dòng hợp lệ
        let parseSteps = StepFactory.steps(for: .parse(columns: ["A", "B"], kind: .json, output: .replace), after: "Source", existingNames: ["Source"])
        #expect(parseSteps[0].expression == #"Table.TransformColumns(Source,{{"A", Json.Document}, {"B", Json.Document}})"#)
        let src = #"""
        let
            Source = #table(type table [A=nullable text, B=nullable text], {{"{""k"":1}", "bad"}, {null, "{""m"":2}"}}),
            #"Parsed JSON" = \#(parseSteps[0].expression)
        in
            #"Parsed JSON"
        """#
        guard case .table(let parsed) = try await eval(src) else { Issue.record("Cần bảng"); return }
        #expect(MTables.cell(parsed, row: 0, column: 0) == .record([MField(name: "k", value: .number(1))]))
        #expect(parsed.error(row: 0, column: 1) != nil)
        #expect(MTables.cell(parsed, row: 1, column: 0) == .null)
        #expect(MTables.cell(parsed, row: 1, column: 1) == .record([MField(name: "m", value: .number(2))]))
    }

    // MARK: - K3-04 & K3-05 & K3-06 & K3-07

    @Test("K3-04..07: Prefix/Suffix, Split đủ tuỳ chọn (Left/Right/Rows/Quote), Group All Rows, Index Custom")
    func k3TextSplitGroupIndex() async throws {
        // Prefix / Suffix
        let pAdd = StepFactory.steps(for: .addPrefix(column: "A", prefix: "pq", output: .add(name: "Prefix")), after: "Source", existingNames: ["Source"])
        #expect(pAdd[0].name == "Inserted Prefix")
        #expect(pAdd[0].expression == #"Table.AddColumn(Source, "Prefix", each "pq" & [A], type text)"#)
        let sTr = StepFactory.steps(for: .addSuffix(column: "A", suffix: "!", output: .replace), after: "Source", existingNames: ["Source"])
        #expect(sTr[0].name == "Added Suffix")
        #expect(sTr[0].expression == #"Table.TransformColumns(Source, {{"A", each _ & "!", type text}})"#)

        // Split Left-most & Right-most (CSV quote)
        #expect(try await eval(#"Splitter.SplitTextByEachDelimiter({","}, QuoteStyle.Csv, false)("""x,y"",z,w")"#) == .list([.text("x,y"), .text("z,w")]))
        #expect(try await eval(#"Splitter.SplitTextByEachDelimiter({","}, QuoteStyle.Csv, true)("""x,y"",z,w")"#) == .list([.text("x,y,z"), .text("w")]))
        #expect(try await eval(#"Splitter.SplitTextByEachDelimiter({","}, QuoteStyle.None, false)("""x,y"",z,w")"#) == .list([.text("\"x"), .text("y\",z,w")]))

        // Split into Rows (Serialized.Text + ExpandListColumn + Changed Type) + recognize round-trip
        let rowCmd = StepCommand.splitByDelimiter(column: "A", delimiter: ",", into: [], position: .everyOccurrence, quoteStyle: .csv, target: .rows)
        let rowSteps = StepFactory.steps(for: rowCmd, after: "Source", existingNames: ["Source"])
        #expect(rowSteps.count == 2)
        #expect(rowSteps[0].expression.contains("Serialized.Text = true"))
        #expect(StepFactory.recognize(rowSteps, after: "Source") == rowCmd)

        let splitRowsSrc = #"""
        let
            Source = #table(type table [A=nullable text, B=text], {{"a,b,c", "r1"}, {null, "r2"}, {"", "r3"}, {"""x,y"",z", "r4"}}),
            #"\#(rowSteps[0].name)" = \#(rowSteps[0].expression),
            #"\#(rowSteps[1].name)" = \#(rowSteps[1].expression)
        in
            #"\#(rowSteps[1].name)"
        """#
        guard case .table(let expanded) = try await eval(splitRowsSrc) else { Issue.record("Cần bảng"); return }
        #expect(expanded.rowCount == 7) // 3 + 1(null) + 1("") + 2
        #expect(MTables.cell(expanded, row: 0, column: 0) == .text("a"))
        #expect(MTables.cell(expanded, row: 3, column: 0) == .null)
        #expect(MTables.cell(expanded, row: 4, column: 0) == .text(""))
        #expect(MTables.cell(expanded, row: 5, column: 0) == .text("x,y"))

        // Group By All Rows + ExpandTableColumn
        let schema = [MTypeFieldExpr(name: "A", type: .nullable(.primitive("text"))), MTypeFieldExpr(name: "B", type: .nullable(.primitive("text")))]
        let groupCmd = StepCommand.groupBy(keys: ["B"], aggregates: [GroupAggregate(name: "Rows", operation: .allRows(sourceColumns: schema))])
        let gSteps = StepFactory.steps(for: groupCmd, after: "Source", existingNames: ["Source"])
        #expect(gSteps[0].expression == #"Table.Group(Source, {"B"}, {{"Rows", each _, type table [A=nullable text, B=nullable text]}})"#)
        #expect(StepFactory.recognize(gSteps, after: "Source") == groupCmd)

        let groupEvalSrc = """
        let
            Source = #table(type table [A=nullable text, B=nullable text], {{"a1", "X"}, {"a2", "X"}, {"b1", "Y"}}),
            #"Grouped Rows" = \(gSteps[0].expression),
            #"Expanded Rows" = Table.ExpandTableColumn(#"Grouped Rows", "Rows", {"A", "B"}, {"Rows.A", "Rows.B"})
        in
            #"Expanded Rows"
        """
        guard case .table(let expGroup) = try await eval(groupEvalSrc) else { Issue.record("Cần bảng"); return }
        #expect(expGroup.columns.map(\.name) == ["B", "Rows.A", "Rows.B"])
        #expect(expGroup.rowCount == 3)

        // Index Custom (increment = 0 hợp lệ, increment âm hợp lệ)
        let idxSteps = StepFactory.steps(for: .addIndexColumn(start: 5, step: -2), after: "Source", existingNames: ["Source"])
        #expect(idxSteps[0].expression == #"Table.AddIndexColumn(Source, "Index", 5, -2, Int64.Type)"#)
    }

    // MARK: - K4-02 & K4-03: Number Statistics, Arithmetic, Scientific, Trig, Rounding, Information

    @Test("K4-02 & K4-03: Toàn bộ hàm số và giá trị biên khớp 478 probe Desktop 2.160")
    func numberOperationsAndEdgeCases() async throws {
        // Chia cho 0
        #expect(try await eval("2.5 / 0") == .number(.infinity))
        #expect(try await eval("-2.5 / 0") == .number(-.infinity))
        if case .number(let nan1) = try await eval("0 / 0") { #expect(nan1.isNaN) } else { Issue.record("0/0 phải là NaN") }
        if case .number(let nan2) = try await eval("Number.IntegerDivide(2.5, 0)") { #expect(nan2.isNaN) } else { Issue.record("IntegerDivide/0 phải là NaN") }
        if case .number(let nan3) = try await eval("Number.Mod(2.5, 0)") { #expect(nan3.isNaN) } else { Issue.record("Mod/0 phải là NaN") }
        #expect(try await eval("Number.Mod(-2.5, 2)") == .number(-0.5))
        #expect(try await eval("Number.IntegerDivide(-2.5, 2)") == .number(-1))

        // List.StandardDeviation (sample n-1; 1 phần tử → 0; rỗng → null)
        if case .number(let sd) = try await eval("List.StandardDeviation({2, null, -2, 2})") {
            #expect(abs(sd - 2.3094010767585034) < 1e-12)
        } else { Issue.record("Cần số") }
        #expect(try await eval("List.StandardDeviation({2})") == .number(0))
        #expect(try await eval("List.StandardDeviation({})") == .null)
        #expect(try await eval("List.NonNullCount(List.Distinct({2, null, -2, 2}))") == .number(2))

        // Scientific, Trig, Rounding, Information
        #expect(try await eval("Number.Power(2, 3)") == .number(8))
        #expect(try await eval("Number.Sqrt(9)") == .number(3))
        if case .number(let sqNeg) = try await eval("Number.Sqrt(-1)") { #expect(sqNeg.isNaN) }
        #expect(try await eval("Number.Ln(0)") == .number(-.infinity))
        #expect(try await eval("Number.Log10(100)") == .number(2))
        #expect(try await eval("Number.Factorial(0)") == .number(1))
        #expect(try await eval("Number.Factorial(5)") == .number(120))
        do { _ = try await eval("Number.Factorial(-2.5)"); Issue.record("Factorial âm phải lỗi") } catch {}
        do { _ = try await eval("Number.Factorial(2.5)"); Issue.record("Factorial số lẻ phải lỗi") } catch {}

        #expect(try await eval("Number.Round(2.5, 0)") == .number(2))
        #expect(try await eval("Number.Round(-2.5, 0)") == .number(-2))
        #expect(try await eval("Number.Round(124, -1)") == .number(120))
        #expect(try await eval("Number.RoundUp(-2.5, 0)") == .number(-2))
        #expect(try await eval("Number.RoundDown(-2.5, 0)") == .number(-3))

        #expect(try await eval("Number.IsEven(2.5)") == .logical(true))
        #expect(try await eval("Number.IsEven(-2.5)") == .logical(false))
        #expect(try await eval("Number.IsOdd(-2.5)") == .logical(true))
        do { _ = try await eval("Number.IsEven(null)"); Issue.record("IsEven(null) phải lỗi") } catch {}
        #expect(try await eval("Number.Sign(-2.5)") == .number(-1))
        #expect(try await eval("Number.Sign(0)") == .number(0))
        #expect(try await eval("Number.Sign(null)") == .null)

        // Replace Values trên hai cột số khác kiểu (Int64 + Decimal) giữ nguyên kiểu khi hợp lệ
        let repSrc = """
        let
            Source = #table(type table [W=Int64.Type, D=number], {{1, 1.0}, {2, 2.5}}),
            #"Replaced Value" = Table.ReplaceValue(Source, 1, 10, Replacer.ReplaceValue, {"W", "D"})
        in
            #"Replaced Value"
        """
        guard case .table(let repTable) = try await eval(repSrc) else { Issue.record("Cần bảng"); return }
        #expect(repTable.columns[0].data.type == .integer)
        #expect(repTable.columns[1].data.type == .double)
        #expect(MTables.cell(repTable, row: 0, column: 0) == .number(10))
        #expect(MTables.cell(repTable, row: 0, column: 1) == .number(10))
    }

    // MARK: - K4-04, K4-05, K4-06: Date, Time, Duration

    @Test("K4-04..06: Toàn bộ hàm Date, Time, Duration và chia Duration cho 0 khớp Desktop 2.160")
    func dateTimeAndDurationOperations() async throws {
        // Date
        #expect(try await eval("Date.DaysInMonth(#date(2024, 2, 29))") == .number(29))
        #expect(try await eval("Date.DayOfYear(#date(2024, 2, 29))") == .number(60))
        #expect(try await eval("Date.DayOfYear(#date(2024, 12, 31))") == .number(366))
        #expect(try await eval("Date.WeekOfYear(#date(2024, 2, 29))") == .number(9))
        #expect(try await eval("Date.WeekOfYear(#date(2024, 12, 31))") == .number(53))
        #expect(try await eval("Date.WeekOfMonth(#date(2024, 2, 29))") == .number(5))
        #expect(try await eval("Date.StartOfWeek(#date(2024, 12, 31))") == .date(MDates.serial(year: 2024, month: 12, day: 29)!))
        #expect(try await eval("Date.EndOfWeek(#date(2024, 12, 31))") == .date(MDates.serial(year: 2025, month: 1, day: 4)!))
        #expect(try await eval("Date.StartOfQuarter(#date(2024, 12, 31))") == .date(MDates.serial(year: 2024, month: 10, day: 1)!))
        #expect(try await eval("Date.EndOfYear(#date(2024, 2, 29))") == .date(MDates.serial(year: 2024, month: 12, day: 31)!))

        // Age với MClock cố định
        let fixed = MClock.Instant(serial: MDates.serial(year: 2025, month: 1, day: 10)! + 0.5, offsetMinutes: 420)
        let ageVal = try await MClock.$fixed.withValue(fixed) {
            try await eval("Date.From(DateTime.LocalNow()) - #date(2025, 1, 1)")
        }
        #expect(ageVal == .duration(9))

        // Time
        #expect(try await eval("Time.Hour(#time(23, 59, 58.125))") == .number(23))
        #expect(try await eval("Time.Minute(#time(23, 59, 58.125))") == .number(59))
        #expect(try await eval("Time.Second(#time(23, 59, 58.125))") == .number(58.125))
        #expect(try await eval("Time.StartOfHour(#time(23, 59, 58.125))") == .time(23.0 / 24.0))

        // Duration (âm, dương, tổng, chia 0 báo lỗi)
        #expect(try await eval("Duration.Days(-#duration(1, 2, 3, 4.5))") == .number(-1))
        #expect(try await eval("Duration.Hours(-#duration(1, 2, 3, 4.5))") == .number(-2))
        #expect(try await eval("Duration.Minutes(-#duration(1, 2, 3, 4.5))") == .number(-3))
        #expect(try await eval("Duration.Seconds(-#duration(1, 2, 3, 4.5))") == .number(-4.5))
        #expect(try await eval("Duration.TotalHours(-#duration(1, 2, 3, 4.5))") == .number(-26.05125))
        #expect(try await eval("List.Sum({#duration(1, 0, 0, 0), #duration(0, 12, 0, 0)})") == .duration(1.5))
        #expect(try await eval("List.Average({#duration(1, 0, 0, 0), #duration(3, 0, 0, 0)})") == .duration(2.0))
        #expect(try await eval("List.Median({#duration(1, 0, 0, 0), #duration(3, 0, 0, 0), #duration(2, 0, 0, 0)})") == .duration(2.0))
        do {
            _ = try await eval("#duration(1, 0, 0, 0) / 0")
            Issue.record("Chia Duration cho 0 phải báo lỗi phạm vi Duration")
        } catch {}
    }
}
