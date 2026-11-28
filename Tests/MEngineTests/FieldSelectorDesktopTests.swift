// D-1, D-2: cách viết tên trường theo Power BI Desktop 2.160 (docs/phase-k-evidence/dot1/lead/desktop/ten-cot.tsv). Desktop không
// mở được cả tệp PBIX khi một truy vấn viết tên trường sai, ví dụ `[a.]`.
import Testing
@testable import MEngine

@Suite struct FieldSelectorDesktopTests {
    /// Tên Desktop nhận trong ngoặc vuông để trần.
    @Test(arguments: ["Order Id", "2024", "1.5", "A  B", "Lead Source", "a.b", "FY.Qty_1", "x 1", "1a", "2025 Sales", "_x", "a and b",
                      "a . b", "a .b", "a. b", "a._b", "1.2.3", "if x then", "Số lượng", "Thành tiền", "数量", "Ⅻ"])
    func namesDesktopAcceptsStayPlain(name: String) {
        #expect(StepFactory.fieldSelector(name) == "[\(name)]")
    }

    /// Tên Desktop từ chối khi để trần, tên bị bỏ khoảng trắng đầu cuối, và tên bộ đọc M của BI Pro không đọc được khi để trần.
    @Test(arguments: [("a.", #"[#"a."]"#), (".a", #"[#".a"]"#), ("a..b", #"[#"a..b"]"#), (".", #"[#"."]"#), ("5.", #"[#"5."]"#),
                      ("a .", #"[#"a ."]"#), (". a", #"[#". a"]"#), ("a. .b", #"[#"a. .b"]"#), ("Amount (USD)", #"[#"Amount (USD)"]"#),
                      ("Order-Id", #"[#"Order-Id"]"#), ("O'Brien", #"[#"O'Brien"]"#), ("50%", #"[#"50%"]"#), (" x", #"[#" x"]"#),
                      ("x ", #"[#"x "]"#), ("a\u{A0}b", "[#\"a\u{A0}b\"]"), ("0x", #"[#"0x"]"#), ("", #"[#""]"#)])
    func otherNamesAreQuoted(name: String, selector: String) {
        #expect(StepFactory.fieldSelector(name) == selector)
    }

    @Test(arguments: ["Amount (USD)", "Order-Id", "a.", "a..b", "Plain Name"])
    func groupByAndExtractWriteTheSameSelector(column: String) async throws {
        let selector = StepFactory.fieldSelector(column)
        let source = "#table({\(StepFactory.quote(column)), \"K\"}, {{\"abc\", 1}})"
        let commands: [StepCommand] = [
            .groupBy(keys: ["K"], aggregates: [GroupAggregate(name: "M", operation: .min, column: column)]),
            .extractText(column: column, kind: .length, newColumnName: "L"),
        ]
        for command in commands {
            let step = try #require(StepFactory.steps(for: command, after: "Source", existingNames: ["Source"]).first)
            #expect(step.expression.contains(selector), "\(step.expression)")
            let query = "let Source = \(source), Result = \(step.expression) in Result"
            guard case .table(let table) = try await MEvaluator(environment: MEnvironment()).evaluate(source: query) else {
                Issue.record("không ra bảng: \(step.expression)")
                continue
            }
            #expect(table.rowCount == 1)
        }
    }

    @Test(arguments: ["Order Date.", "Ship (Date)"])
    func extractDateWritesTheSameSelector(column: String) throws {
        let step = try #require(StepFactory.steps(for: .extractDate(column: column, kind: .year, newColumnName: "Y"),
                                                  after: "Source", existingNames: ["Source"]).first)
        #expect(step.expression.contains("(\(StepFactory.fieldSelector(column)))"), "\(step.expression)")
        _ = try MParser.parse(step.expression)
    }
}
