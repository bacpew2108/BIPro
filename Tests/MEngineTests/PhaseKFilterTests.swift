import ColumnStore
import Testing
import MEngine

struct PhaseKFilterTests {
    private let evaluator = MEvaluator(environment: .init())
    private let grid = """
    #table(type table [ID = Int64.Type, Label = text, Qty = number, Day = date],
        {{1, "Alpha", 0, #date(2025, 1, 1)},
         {2, "alphabet", 1.5, #date(2025, 1, 2)},
         {3, "beta", -2, #date(2025, 2, 1)},
         {4, "", null, null},
         {5, null, 1.5, #date(2024, 12, 31)},
         {6, " ", 3, #date(2025, 1, 1)},
         {8, "Alpha", 1.5, #date(2025, 1, 2)}})
    """

    @Test func everyFilterOperatorGeneratesMAndFiltersValues() throws {
        let cases: [(FilterOperator, String, MLiteral, String, [Int64])] = [
            (.equals, "Label", .text("Alpha"), #"[Label] = "Alpha""#, [1, 8]),
            (.notEquals, "Label", .text("Alpha"), #"[Label] <> "Alpha""#, [2, 3, 4, 5, 6]),
            (.greaterThan, "Qty", .number(1.5), "[Qty] > 1.5", [6]),
            (.greaterThanOrEqual, "Qty", .number(1.5), "[Qty] >= 1.5", [2, 5, 6, 8]),
            (.lessThan, "Qty", .number(1.5), "[Qty] < 1.5", [1, 3]),
            (.lessThanOrEqual, "Qty", .number(1.5), "[Qty] <= 1.5", [1, 2, 3, 5, 8]),
            (.beginsWith, "Label", .text("Al"), #"Text.StartsWith([Label], "Al")"#, [1, 8]),
            (.notBeginsWith, "Label", .text("Al"), #"not Text.StartsWith([Label], "Al")"#, [2, 3, 4, 6]),
            (.endsWith, "Label", .text("ha"), #"Text.EndsWith([Label], "ha")"#, [1, 8]),
            (.notEndsWith, "Label", .text("ha"), #"not Text.EndsWith([Label], "ha")"#, [2, 3, 4, 6]),
            (.contains, "Label", .text("pha"), #"Text.Contains([Label], "pha")"#, [1, 2, 8]),
            (.notContains, "Label", .text("pha"), #"not Text.Contains([Label], "pha")"#, [3, 4, 6]),
        ]
        for (op, column, value, predicate, expected) in cases {
            try check(.filterRows(column: column, clauses: [.init(op: op, value: value)], join: .and), predicate, expected)
        }
    }

    @Test func mixedColumnsDateNullAndListActionsMatchM() throws {
        try check(.filterRows(column: "Qty", clauses: [
            .init(op: .greaterThanOrEqual, value: .number(0), join: .or),
            .init(op: .lessThanOrEqual, value: .number(3)),
            .init(op: .equals, value: .text("beta"), column: "Label", join: .or),
        ], join: .and), #"[Qty] >= 0 and [Qty] <= 3 or [Label] = "beta""#, [1, 2, 3, 5, 6, 8])
        try check(.filterRows(column: "Day", clauses: [.init(op: .greaterThan, value: .date(45_658))], join: .and),
                  "[Day] > #date(2025, 1, 1)", [2, 3, 8])
        try check(.filterRows(column: "Label", clauses: [.init(op: .equals, value: .null)], join: .and), "[Label] = null", [5])
        try check(.excludeValues(column: "Label", values: [.text("Alpha"), .text("beta")]),
                  #"([Label] <> "Alpha" and [Label] <> "beta")"#, [2, 4, 5, 6])
        try check(.removeEmpty(column: "Label"), #"[Label] <> null and [Label] <> """#, [1, 2, 3, 6, 8])
        for column in ["Qty", "Day"] {
            try check(.removeEmpty(column: column), "[\(column)] <> null and [\(column)] <> \"\"", [1, 2, 3, 5, 6, 8])
        }
    }

    private func check(_ command: StepCommand, _ predicate: String, _ expected: [Int64]) throws {
        let step = try #require(StepFactory.steps(for: command, after: "Staged", existingNames: []).first)
        #expect(step.name == "Filtered Rows")
        #expect(step.expression == "Table.SelectRows(Staged, each \(predicate))")
        let value = try evaluator.evaluateNow(source: "let Staged = \(grid), Output = \(step.expression) in Output")
        guard case .table(let result) = value else { Issue.record("Kết quả phải là bảng"); return }
        #expect((0..<result.rowCount).map { result.value(row: $0, column: 0) } == expected.map(StoredValue.integer))
    }
}
