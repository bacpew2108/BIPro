import ColumnStore
import Foundation
@testable import MEngine
import Testing

@Suite("Phase K Đợt 3 — MEngine (K1-03, K1-04, K5-01, K5-03, K5-04)")
struct PhaseKDot3MEngineTests {

    // MARK: - K1-03: Step Comments Round-Trip

    @Test("K1-03: parse và dựng lại giữ nguyên chú thích // và /* */ của bước")
    func stepCommentsRoundTrip() throws {
        let src = """
        let
            // Bước lấy dữ liệu gốc
            Source = #table({"A"}, {{1}, {2}}),
            /* Lọc giá trị dương
               nhiều dòng */
            #"Filtered Rows" = Table.SelectRows(Source, each [A] > 0)
        in
            #"Filtered Rows"
        """
        let parsed = try MQuery.parse(src)
        #expect(parsed.steps.count == 2)
        #expect(parsed.steps[0].descriptionText == "Bước lấy dữ liệu gốc")
        #expect(parsed.steps[1].descriptionText.contains("Lọc giá trị dương"))

        let reparsed = try MQuery.parse(parsed.source)
        #expect(reparsed.steps[0].comment == parsed.steps[0].comment)
        #expect(reparsed.steps[1].comment == parsed.steps[1].comment)
    }

    @Test("K1-03: truy vấn không có chú thích dựng lại nguyên văn không dư dòng")
    func noCommentRoundTripClean() throws {
        let q = MQuery(steps: [MStep(name: "Source", expression: "#table({\"A\"}, {{1}})")], resultName: "Source")
        #expect(q.source == "let\n    Source = #table({\"A\"}, {{1}})\nin\n    Source")
    }

    // MARK: - K5-01: Conditional Column

    @Test("K5-01: sinh mã M khớp Desktop và đánh giá nhiều nhánh if/else if/else")
    func conditionalColumnGenerationAndEvaluation() async throws {
        let cmd: StepCommand = .conditionalColumn(
            name: "Tier",
            clauses: [
                ConditionalClause(column: "Score", op: .greaterThanOrEqual, compareTo: .literal(.number(90)), result: .literal(.text("Gold"))),
                ConditionalClause(column: "Score", op: .greaterThanOrEqual, compareTo: .column("MinPass"), result: .column("Name")),
                ConditionalClause(column: "Name", op: .beginsWith, compareTo: .literal(.text("VIP")), result: .literal(.text("Special"))),
            ],
            otherwise: .literal(.null)
        )
        let steps = StepFactory.steps(for: cmd, after: "Source", existingNames: ["Source"])
        #expect(steps.count == 1)
        #expect(steps[0].name == "Added Conditional Column")
        #expect(steps[0].expression == #"Table.AddColumn(Source, "Tier", each if [Score] >= 90 then "Gold" else if [Score] >= [MinPass] then [Name] else if Text.StartsWith([Name], "VIP") then "Special" else null)"#)

        let m = """
        let
            Source = #table({"Name", "Score", "MinPass"}, {{"Alice", 95, 60}, {"Bob", 70, 60}, {"VIP_Cam", 40, 60}, {"Dan", 30, 60}}),
            #"Added Conditional Column" = \(steps[0].expression)
        in
            #"Added Conditional Column"
        """
        let result = try await MEvaluator(environment: MEnvironment()).evaluate(source: m)
        guard case .table(let table) = result else { Issue.record("Expected table"); return }
        let idx = try #require(table.index(ofColumn: "Tier"))
        #expect(table.value(row: 0, column: idx) == .string("Gold"))
        #expect(table.value(row: 1, column: idx) == .string("Bob"))
        #expect(table.value(row: 2, column: idx) == .string("Special"))
        #expect(table.value(row: 3, column: idx) == .blank)
    }

    // MARK: - K1-04: StepFactory.recognize

    @Test("K1-04: recognize(steps(for: c)) khớp vòng tròn với các lệnh đã làm")
    func recognizeRoundTripAllCoreCommands() {
        let commands: [StepCommand] = [
            .promoteHeaders,
            .changeType([ColumnTypeChange(column: "A", type: .wholeNumber), ColumnTypeChange(column: "B", type: .text)], culture: nil),
            .changeType([ColumnTypeChange(column: "D", type: .date)], culture: "en-US"),
            .sortRows([SortKey(column: "A", descending: false), SortKey(column: "B", descending: true)]),
            .removeColumns(["C"]),
            .selectColumns(["A", "B"]),
            .reorderColumns(["B", "A"]),
            .duplicateColumn(column: "A", newName: "A - Copy"),
            .renameColumns([ColumnRename(old: "A", new: "Alpha")]),
            .replaceValue(old: .text("x"), new: .text("y"), columns: ["A"], wholeValue: false),
            .replaceValue(old: .text("x"), new: .text("y"), columns: ["A"], wholeValue: true),
            .replaceErrors([ErrorReplacement(column: "A", value: .number(0))]),
            .removeEmpty(column: "A"),
            .filterRows(column: "A", clauses: [
                FilterClause(op: .greaterThanOrEqual, value: .number(1)),
                FilterClause(op: .lessThan, value: .number(10)),
            ], join: .and),
            .filterExtreme(column: "D", latest: true, excludes: false),
            .combineNumbers(columns: ["A", "B"], product: false, name: "Sum"),
            .drillDown(column: "A", row: nil),
            .drillDown(column: "A", row: 2),
            .addIndexColumn(start: 1, step: 2),
            .addCustomColumn(name: "Total", formula: "[Qty] * [Price]"),
            .reverseRows,
            .fillDown(["A"]),
            .fillUp(["B"]),
            .splitByDelimiter(column: "A", delimiter: ",", into: ["A.1", "A.2"]),
            .splitByPositions(column: "A", positions: [0, 3], into: ["A.1", "A.2"]),
            .splitByRepeatedLengths(column: "A", length: 2, into: ["A.1", "A.2"]),
            .splitByTransition(column: "A", transition: .lowercaseToUppercase),
            .format(.uppercase, columns: ["A", "B"]),
            .unpivotOtherColumns(keep: ["ID"], attribute: "Attribute", value: "Value"),
            .unpivotSelectedColumns(["Q1", "Q2"], attribute: "Quarter", value: "Sales"),
            .pivot(attributeColumn: "Cat", valueColumn: "Val", aggregation: .sum, convertAttributeToText: true),
            .removeDuplicates(["ID"]),
            .keepDuplicates(["ID"]),
            .keepTopRows(5),
            .keepBottomRows(3),
            .keepRowRange(offset: 2, count: 4),
            .removeTopRows(1),
            .removeBottomRows(2),
            .removeAlternateRows(offset: 1, remove: 2, keep: 3),
            .removeBlankRows,
            .keepErrorRows(["A"]),
            .removeErrorRows([]),
            .merge(otherQuery: "Dim", leftKeys: ["ID"], rightKeys: ["ID"], kind: .leftOuter, newColumn: "Dim", fuzzy: nil),
            .merge(otherQuery: "Dim", leftKeys: ["Name"], rightKeys: ["Name"], kind: .inner, newColumn: "Dim",
                   fuzzy: FuzzyMergeOptions(threshold: 0.75, ignoreCase: true, matchByCombiningTextParts: false)),
            .expandColumn(column: "Dim", names: ["Name", "City"], prefixed: true),
            .expandRecord(column: "Rec", fields: ["x", "y"], prefixed: false),
            .expandList(column: "Items"),
            .append(queries: ["Q2", "Q3"]),
            .groupBy(keys: ["Dept"], aggregates: [
                GroupAggregate(name: "Count", operation: .countRows),
                GroupAggregate(name: "Total", operation: .sum, column: "Amount"),
            ]),
            .extractText(column: "A", kind: .beforeDelimiter("-"), newColumnName: nil),
            .extractText(column: "A", kind: .betweenDelimiters(start: "(", end: ")"), newColumnName: "Tag"),
            .extractDate(column: "D", kind: .year, newColumnName: nil),
            .extractDate(column: "D", kind: .monthName, newColumnName: "Month Name"),
            .conditionalColumn(name: "Flag", clauses: [
                ConditionalClause(column: "A", op: .contains, compareTo: .literal(.text("ok")), result: .literal(.number(1))),
            ], otherwise: .literal(.number(0))),
            .invokeFunction(name: "Result", function: "fxCalc", arguments: [
                FunctionArgument(parameter: "param1", value: .column("A")),
                FunctionArgument(parameter: "param2", value: .literal(.number(10))),
            ]),
        ]

        for cmd in commands {
            let steps = StepFactory.steps(for: cmd, after: "Source", existingNames: ["Source"], currentQuery: "Main")
            let recognized = StepFactory.recognize(steps, after: "Source", currentQuery: "Main")
            #expect(recognized == cmd, "Failed round-trip for \(cmd)")
        }
    }

    @Test("K1-04: biểu thức M viết tay không thuộc lệnh nào trả nil")
    func recognizeUnknownReturnsNil() {
        let step = MStep(name: "Custom", expression: "Table.FromRecords({[A = 1], [A = 2]})")
        #expect(StepFactory.recognize([step], after: "Source") == nil)
    }

    // MARK: - K5-03: Fuzzy Matching

    @Test("K5-03: Table.FuzzyNestedJoin hỗ trợ ngưỡng, không phân biệt hoa thường và gộp khoảng trắng")
    func fuzzyNestedJoinEvaluation() async throws {
        let fuzzy = FuzzyMergeOptions(threshold: 0.8, ignoreCase: true, matchByCombiningTextParts: true)
        let steps = StepFactory.steps(
            for: .merge(otherQuery: "Right", leftKeys: ["Key"], rightKeys: ["Key"], kind: .leftOuter, newColumn: "Matched", fuzzy: fuzzy),
            after: "Left",
            existingNames: ["Left"]
        )
        #expect(steps[0].expression == #"Table.FuzzyNestedJoin(Left, {"Key"}, Right, {"Key"}, "Matched", JoinKind.LeftOuter, [IgnoreCase=true, IgnoreSpace=true, Threshold=0.8])"#)

        let m = """
        let
            Left = #table({"Key"}, {{"Power BI"}, {"Microsft"}, {"Apple"}}),
            Right = #table({"Key", "Code"}, {{"powerbi", 1}, {"Microsoft", 2}, {"Banana", 3}}),
            Merged = Table.FuzzyNestedJoin(Left, {"Key"}, Right, {"Key"}, "Matched", JoinKind.LeftOuter, [IgnoreCase=true, IgnoreSpace=true, Threshold=0.8]),
            Expanded = Table.ExpandTableColumn(Merged, "Matched", {"Code"}, {"Code"})
        in
            Expanded
        """
        let result = try await MEvaluator(environment: MEnvironment()).evaluate(source: m)
        guard case .table(let table) = result else { Issue.record("Expected table"); return }
        let codeIdx = try #require(table.index(ofColumn: "Code"))
        #expect(table.rowCount == 3)
        #expect(table.value(row: 0, column: codeIdx) == .double(1.0))  // "Power BI" ~ "powerbi" (IgnoreCase + IgnoreSpace)
        #expect(table.value(row: 1, column: codeIdx) == .double(2.0))  // "Microsft" ~ "Microsoft" (8/9 = 0.889 >= 0.8)
        #expect(table.value(row: 2, column: codeIdx) == .blank)        // "Apple" không khớp
    }

    @Test("K5-03: IgnoreSpace = false không gộp khoảng trắng")
    func fuzzyIgnoreSpaceFalse() {
        let withSpace = FuzzyMatcher.similarity("Power BI", "PowerBI", ignoreCase: true, ignoreSpace: true)
        let withoutSpace = FuzzyMatcher.similarity("Power BI", "PowerBI", ignoreCase: true, ignoreSpace: false)
        #expect(withSpace == 1.0)
        #expect(withoutSpace < 1.0)
    }

    // MARK: - K5-04: Column From Examples

    @Test("K5-04: suy ra công thức ghép cột, cắt, tách dấu, đổi chữ và phần của ngày")
    func columnFromExamplesSynthesis() async throws {
        let d1 = try #require(MDates.serial(year: 2024, month: 3, day: 15))
        let d2 = try #require(MDates.serial(year: 2025, month: 11, day: 2))
        let table = try TableData(columns: [
            TableColumn(name: "First", data: ColumnBuilder.strings(["alice", "bob"])),
            TableColumn(name: "Last", data: ColumnBuilder.strings(["Nguyen", "Tran"])),
            TableColumn(name: "Code", data: ColumnBuilder.strings(["VN-100-A", "US-200-B"])),
            TableColumn(name: "OrderDate", data: ColumnBuilder.dateTimes([d1, d2])),
        ])

        // 1. Đổi chữ hoa
        let upper = await ColumnFromExamplesSynthesizer.synthesize(
            in: table, columns: ["First"],
            examples: [ColumnExampleInput(row: 0, result: .text("ALICE"))]
        )
        #expect(upper == "Text.Upper([First])")

        // 2. Phần của ngày (năm)
        let year = await ColumnFromExamplesSynthesizer.synthesize(
            in: table, columns: ["OrderDate"],
            examples: [
                ColumnExampleInput(row: 0, result: .text("2024")),
                ColumnExampleInput(row: 1, result: .text("2025")),
            ]
        )
        #expect(year == "Date.Year([OrderDate])")

        // 3. Tách theo dấu phân cách
        let beforeDelim = await ColumnFromExamplesSynthesizer.synthesize(
            in: table, columns: ["Code"],
            examples: [
                ColumnExampleInput(row: 0, result: .text("VN")),
                ColumnExampleInput(row: 1, result: .text("US")),
            ]
        )
        #expect(beforeDelim == "Text.Start([Code], 2)" || beforeDelim == #"Text.BeforeDelimiter([Code], "-")"#)

        let between = await ColumnFromExamplesSynthesizer.synthesize(
            in: table, columns: ["Code"],
            examples: [
                ColumnExampleInput(row: 0, result: .text("100")),
                ColumnExampleInput(row: 1, result: .text("200")),
            ]
        )
        #expect(between == "Text.Range([Code], 3, 3)" || between == #"Text.BetweenDelimiters([Code], "-", "-")"#)

        // 4. Ghép 2 cột
        let combined = await ColumnFromExamplesSynthesizer.synthesize(
            in: table, columns: ["First", "Last"],
            examples: [
                ColumnExampleInput(row: 0, result: .text("alice Nguyen")),
                ColumnExampleInput(row: 1, result: .text("bob Tran")),
            ]
        )
        #expect(combined == #"Text.Combine({[First], [Last]}, " ")"#)

        // 5. Không đoán bừa khi không khớp mẫu nào
        let impossible = await ColumnFromExamplesSynthesizer.synthesize(
            in: table, columns: ["First"],
            examples: [ColumnExampleInput(row: 0, result: .text("ZZZ_UNRELATED_999"))]
        )
        #expect(impossible == nil)
    }
}
