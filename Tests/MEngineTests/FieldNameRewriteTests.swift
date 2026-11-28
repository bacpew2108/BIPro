// G-1 (docs/tasks/k1-review.md): sửa bước hay đổi tên truy vấn không được đụng tới tên trường trong `[...]`.
import Testing
@testable import MEngine

@Suite struct FieldNameRewriteTests {
    private func query(_ expressions: [(String, String)]) -> MQuery {
        MQuery(steps: expressions.map { MStep(name: $0.0, expression: $0.1) }, resultName: expressions.last?.0 ?? "")
    }

    @Test func insertingAStepKeepsMultiWordFieldNames() {
        var q = query([("Source", #"#table({"Lead Source"}, {{"Web"}})"#),
                       ("Filtered Rows", #"Table.SelectRows(Source, each [Lead Source] = "Web")"#)])
        q.insert([MStep(name: "Reversed Rows", expression: "Table.ReverseRows(Source)")], afterStepAt: 0)
        #expect(q.steps[2].expression == #"Table.SelectRows(#"Reversed Rows", each [Lead Source] = "Web")"#)
    }

    @Test func removingAStepKeepsMultiWordFieldNames() {
        var q = query([("Source", "#table({}, {})"), ("Rows", "Table.ReverseRows(Source)"),
                       ("Kept", "Table.SelectRows(Rows, each [Kept Rows] = 1)")])
        q.removeStep(at: 1)
        #expect(q.steps[1].expression == "Table.SelectRows(Source, each [Kept Rows] = 1)")
    }

    @Test func renamingAStepKeepsMultiWordFieldNames() {
        var q = query([("Source", "#table({}, {})"), ("Kept", "Table.SelectRows(Source, each [Lead Source] = 1)")])
        q.renameStep(at: 0, to: "Raw")
        #expect(q.steps[1].expression == "Table.SelectRows(Raw, each [Lead Source] = 1)")
    }

    @Test(arguments: [
        // Truy cập trường, kể cả nhiều từ và tên là từ khoá.
        ("Table.SelectRows(Sales, each [Total Sales] = 1)", "Table.SelectRows(Revenue, each [Total Sales] = 1)"),
        ("Sales{0}[Net of Sales]?", "Revenue{0}[Net of Sales]?"),
        // Phép chiếu.
        ("Sales[[Total Sales], [Sales]]", "Revenue[[Total Sales], [Sales]]"),
        // Bản ghi: tên trường đứng sau dấu phẩy, giá trị vẫn được đổi.
        ("[a = Sales, Sales = 2, Total Sales = Sales]", "[a = Revenue, Sales = 2, Total Sales = Revenue]"),
        // Kiểu bảng.
        ("#table(type table [ID = number, Sales = text], Sales)", "#table(type table [ID = number, Sales = text], Revenue)"),
        // `let` lồng trong bản ghi: dấu phẩy của `let` không mở tên trường.
        ("[a = let x = 1, y = Sales in y, Sales = 3]", "[a = let x = 1, y = Revenue in y, Sales = 3]"),
        // Danh sách và lời gọi trong bản ghi.
        ("[a = {1, Sales}, b = List.Sum(Sales, Sales)]", "[a = {1, Revenue}, b = List.Sum(Revenue, Revenue)]"),
    ])
    func renamingAReferenceLeavesFieldNamesAlone(before: String, after: String) {
        #expect(MQuery.renameReference(in: before, from: "Sales", to: "Revenue") == after)
    }
}
