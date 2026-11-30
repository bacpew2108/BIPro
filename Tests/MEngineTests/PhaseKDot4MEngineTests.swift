import ColumnStore
import Foundation
@testable import MEngine
import Testing

@Suite("Phase K Đợt 4 (K7-01) — MSyntaxHighlighter & Token Invariants")
struct PhaseKDot4MEngineTests {
    private func evalTable(_ source: String) async throws -> TableData {
        let value = try await MEvaluator(environment: MEnvironment()).evaluate(source: source)
        guard case .table(let table) = value else {
            throw MError.expression("Expected table")
        }
        return table
    }

    private func reconstruct(_ source: String, tokens: [MSyntaxToken]) -> String {
        let ns = source as NSString
        var cursor = 0
        var out = ""
        for tok in tokens {
            #expect(tok.utf16Range.lowerBound == cursor, "Token bị hở hoặc chồng lấn tại UTF-16 \(cursor)")
            #expect(tok.utf16Range.upperBound <= ns.length)
            out += ns.substring(with: NSRange(location: tok.utf16Range.lowerBound, length: tok.utf16Range.count))
            cursor = tok.utf16Range.upperBound
        }
        #expect(cursor == ns.length, "Thiếu ký tự cuối nguồn")
        return out
    }

    @Test("K7-01: Token phủ kín 100% UTF-16, nhận đúng từ khoá, số, chuỗi, chú thích và định danh trích dẫn")
    func fullQueryTokenization() {
        let source = """
        // Chú thích tiếng Việt 🇻🇳
        let
            Source = #table({"A", "B"}, {{1, 2.5e-2}, {0x1F, "x""y"}}),
            #"Added Col" = /* khối */ Table.AddColumn(Source, "C", each [A] >= 1 and [B] <> null)
        in
            #"Added Col"
        """
        let tokens = MSyntaxHighlighter.tokens(in: source)
        #expect(reconstruct(source, tokens: tokens) == source)

        let ns = source as NSString
        func slice(_ t: MSyntaxToken) -> String {
            ns.substring(with: NSRange(location: t.utf16Range.lowerBound, length: t.utf16Range.count))
        }
        #expect(tokens.contains { $0.kind == .comment && slice($0).hasPrefix("// Chú thích") })
        #expect(tokens.contains { $0.kind == .comment && slice($0) == "/* khối */" })
        #expect(tokens.contains { $0.kind == .keyword && slice($0) == "let" })
        #expect(tokens.contains { $0.kind == .keyword && slice($0) == "#table" })
        #expect(tokens.contains { $0.kind == .keyword && slice($0) == "each" })
        #expect(tokens.contains { $0.kind == .number && slice($0) == "2.5e-2" })
        #expect(tokens.contains { $0.kind == .number && slice($0) == "0x1F" })
        #expect(tokens.contains { $0.kind == .text && slice($0) == "\"x\"\"y\"" })
        #expect(tokens.contains { $0.kind == .quotedIdentifier && slice($0) == "#\"Added Col\"" })
        #expect(tokens.contains { $0.kind == .identifier && slice($0) == "Table.AddColumn" })
        #expect(tokens.contains { $0.kind == .symbol && slice($0) == ">=" })
        #expect(tokens.contains { $0.kind == .symbol && slice($0) == "<>" })
    }

    @Test("K7-01: Văn bản đang gõ dở (chuỗi chưa đóng, chú thích chưa đóng, ký tự lạ) không sập và không mất ký tự")
    func incompleteAndInvalidInputs() {
        let samples = [
            "",
            "\"chuỗi chưa đóng",
            "#\"tên bước dở",
            "/* chú thích chưa đóng",
            "1 + $ @ ~",
            "Table.SelectRows(Source, each [Tên] = \"Việt Nam",
        ]
        for sample in samples {
            let tokens = MSyntaxHighlighter.tokens(in: sample)
            #expect(reconstruct(sample, tokens: tokens) == sample)
        }
        let invalidTokens = MSyntaxHighlighter.tokens(in: "1 $ 2")
        #expect(invalidTokens.contains { $0.kind == .invalid })
    }

    @Test("Combine Date and Time + Temporal Subtract (Date/Time/Duration) sinh M chuẩn và đánh giá đúng")
    func combineDateTimeAndTemporalSubtract() async throws {
        let combineTransform = StepFactory.steps(
            for: .combineDateAndTime(dateColumn: "D", timeColumn: "T", output: .replace, outputName: "Merged"),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(combineTransform.count == 1)
        #expect(combineTransform[0].name == "Merged Date and Time")
        #expect(combineTransform[0].expression == #"Table.CombineColumns(Source,{"D", "T"},(columns) => List.First(columns) & List.Last(columns),"Merged")"#)

        let combineAdd = StepFactory.steps(
            for: .combineDateAndTime(dateColumn: "D", timeColumn: "T", output: .add(name: "Merged")),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(combineAdd[0].name == "Inserted Merged Date and Time")
        #expect(combineAdd[0].expression == #"Table.AddColumn(Source, "Merged", each [D] & [T], type datetime)"#)

        let subDate = StepFactory.steps(
            for: .subtractTemporal(leftColumn: "EndD", rightColumn: "StartD", kind: .date, outputName: "Subtraction"),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(subDate[0].name == "Inserted Date Subtraction")
        #expect(subDate[0].expression == #"Table.AddColumn(Source, "Subtraction", each [EndD] - [StartD], type duration)"#)

        let script = """
        let
            Source = #table(
                type table [D=date, T=time, D2=date, T2=time, Dur1=duration, Dur2=duration],
                {{#date(2025, 3, 15), #time(9, 30, 0), #date(2025, 3, 10), #time(7, 0, 0), #duration(3, 4, 0, 0), #duration(1, 2, 0, 0)}}
            ),
            Merged = \(combineAdd[0].expression),
            DateDiff = Table.AddColumn(Merged, "DiffD", each [D] - [D2], type duration),
            TimeDiff = Table.AddColumn(DateDiff, "DiffT", each [T] - [T2], type duration),
            DurDiff = Table.AddColumn(TimeDiff, "DiffDur", each [Dur1] - [Dur2], type duration)
        in
            DurDiff
        """
        let table = try await evalTable(script)
        #expect(table.rowCount == 1)
        // 2025-03-15 09:30:00
        let mergedCol = try #require(table.index(ofColumn: "Merged"))
        let diffDCol = try #require(table.index(ofColumn: "DiffD"))
        let diffTCol = try #require(table.index(ofColumn: "DiffT"))
        let diffDurCol = try #require(table.index(ofColumn: "DiffDur"))
        #expect(table.columns[mergedCol].data.type == .dateTime)
        if case .double(let dDays) = table.value(row: 0, column: diffDCol) {
            #expect(abs(dDays - 5.0) < 1e-9)
        } else {
            Issue.record("DiffD phải là duration (5 ngày)")
        }
        if case .double(let tDays) = table.value(row: 0, column: diffTCol) {
            #expect(abs(tDays * 24.0 - 2.5) < 1e-6)
        } else {
            Issue.record("DiffT phải là duration (2.5 giờ)")
        }
        if case .double(let durDays) = table.value(row: 0, column: diffDurCol) {
            #expect(abs(durDays - (2.0 + 2.0 / 24.0)) < 1e-6)
        } else {
            Issue.record("DiffDur phải là duration (2 ngày 2 giờ)")
        }

        // Transform Table.CombineColumns kết hợp D & T thành 1 cột datetime
        let transformScript = """
        let
            Source = #table(type table [D=date, T=time], {{#date(2025, 3, 15), #time(9, 30, 0)}}),
            Combined = \(combineTransform[0].expression)
        in
            Combined
        """
        let combinedTable = try await evalTable(transformScript)
        #expect(combinedTable.columns.map(\.name) == ["Merged"])
        #expect(combinedTable.columns[0].data.type == .dateTime)
    }

    @Test("StepFactory hỗ trợ tham chiếu Parameter trong Filter, Arithmetic, Round, Affix, ScaleDuration và ReplaceValue")
    func parameterReferencesInStepFactory() async throws {
        let filterStep = StepFactory.steps(
            for: .filterRows(column: "Amt", clauses: [FilterClause(op: .greaterThanOrEqual, value: .parameter("pMin"))], join: .and),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(filterStep[0].expression == "Table.SelectRows(Source, each [Amt] >= pMin)")

        let multStep = StepFactory.steps(
            for: .numberArithmetic(column: "Amt", operation: .multiply, operands: [.parameter("pRate")], output: .add(name: "Scaled")),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(multStep[0].expression == #"Table.AddColumn(Source, "Scaled", each [Amt] * pRate, type number)"#)

        let roundStep = StepFactory.steps(
            for: .numberUnary(columns: ["Amt"], operation: .roundBy(.parameter("pDigits")), output: .replace),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(roundStep[0].expression == #"Table.TransformColumns(Source,{{"Amt", each Number.Round(_, pDigits), type number}})"#)

        let prefixStep = StepFactory.steps(
            for: .addPrefix(column: "Code", prefix: "pPre", isParameter: true, output: .replace),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(prefixStep[0].expression == #"Table.TransformColumns(Source, {{"Code", each pPre & _, type text}})"#)

        let durStep = StepFactory.steps(
            for: .scaleDuration(column: "Dur", operation: .multiply, factor: 1, factorParameter: "pScale", output: .replace),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(durStep[0].expression == #"Table.TransformColumns(Source, {{"Dur", each _ * pScale, type duration}})"#)

        let replaceStep = StepFactory.steps(
            for: .replaceValue(old: .parameter("pOld"), new: .parameter("pNew"), columns: ["Code"]),
            after: "Source",
            existingNames: ["Source"]
        )
        #expect(replaceStep[0].expression == #"Table.ReplaceValue(Source,pOld,pNew,Replacer.ReplaceValue,{"Code"})"#)

        // Thực thi end-to-end với tham số trong phạm vi let
        let envScript = """
        let
            pMin = 15,
            pRate = 2,
            pPre = "ID-",
            Source = #table(type table [Amt=number, Code=text], {{10, "A"}, {20, "B"}}),
            Filtered = \(filterStep[0].expression),
            Scaled = Table.AddColumn(Filtered, "Scaled", each [Amt] * pRate, type number),
            Prefixed = Table.TransformColumns(Scaled, {{"Code", each pPre & _, type text}})
        in
            Prefixed
        """
        let table = try await evalTable(envScript)
        #expect(table.rowCount == 1)
        #expect(table.value(row: 0, column: 1) == .string("ID-B"))
        #expect(table.value(row: 0, column: 2) == .double(40))
    }
}
