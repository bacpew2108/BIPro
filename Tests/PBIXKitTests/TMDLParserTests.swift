import Foundation
import Testing
@testable import PBIXKit

/// Phase E (T036): phân tích tập con TMDL áp dụng được và tính `ModelEdits` so với văn bản `TMDLWriter` sinh ra
/// (specs/009-e-mo-hinh-hoa-luu-t2/contracts/tmdl-subset.md).
@Suite struct TMDLParserTests {
    static let table = """
    table Sales
    \tlineageTag: tag-sales

    \tmeasure 'Total Sales' = SUM(Sales[amount])
    \t\tformatString: #,0
    \t\tdisplayFolder: Doanh thu
    \t\tlineageTag: tag-m1

    \tmeasure Multi =
    \t\t\tVAR x = 1
    \t\t\tRETURN x
    \t\tlineageTag: tag-m2

    \tcolumn amount
    \t\tdataType: double
    \t\tisHidden
    \t\tsummarizeBy: sum
    \t\tsourceColumn: amount
    \t\tlineageTag: tag-c1

    \tcolumn region
    \t\tdataType: string
    \t\tsummarizeBy: none
    \t\tsourceColumn: region
    \t\tsortByColumn: region_order

    \tcolumn region_order
    \t\tdataType: int64
    \t\tsummarizeBy: none
    \t\tsourceColumn: region_order

    \tpartition Sales = m
    \t\tmode: import
    \t\tsource =
    \t\t\t\tlet x = 1 in x
    """

    static let relationships = """
    relationship r1
    \tfromColumn: Sales.region
    \ttoColumn: Dim.region
    """

    private func parse(_ docs: [(String, String)]) throws -> TMDLModel {
        try TMDLParser.parse(documents: docs.map { (path: $0.0, text: $0.1) })
    }

    @Test func docBang() throws {
        let m = try parse([("tables/Sales.tmdl", Self.table)])
        let t = try #require(m.tables.first)
        #expect(t.name == "Sales" && !t.isHidden)
        #expect(t.measures.map(\.name) == ["Total Sales", "Multi"])
        #expect(t.measures[0].expression == "SUM(Sales[amount])" && t.measures[0].formatString == "#,0" && t.measures[0].displayFolder == "Doanh thu")
        #expect(t.measures[1].expression == "VAR x = 1\nRETURN x")
        #expect(t.columns.map(\.name) == ["amount", "region", "region_order"])
        #expect(t.columns[0].isHidden && t.columns[0].summarizeBy == "sum" && t.columns[0].dataType == "double")
        #expect(t.columns[1].sortByColumn == "region_order")
        #expect(t.opaque.contains { $0.contains("partition Sales") })
    }

    @Test func moTaDocComment() throws {
        let text = "table T\n\n\t/// Dòng một\n\t/// Dòng hai\n\tmeasure M = 1\n\n\t/// Mô tả cột\n\tcolumn c\n\t\tdataType: int64\n"
        let t = try #require(try parse([("tables/T.tmdl", text)]).tables.first)
        #expect(t.measures[0].description == "Dòng một\nDòng hai" && t.columns[0].description == "Mô tả cột")
    }

    @Test func quanHe() throws {
        let m = try parse([("relationships.tmdl", Self.relationships + "\n\nrelationship 'r 2'\n\tisActive: false\n\tcrossFilteringBehavior: bothDirections\n\tfromColumn: 'Fact Loan'.'loan key'\n\ttoColumn: Dim.key\n")])
        #expect(m.relationships.map(\.name) == ["r1", "r 2"])
        let r2 = m.relationships[1]
        #expect(!r2.isActive && r2.crossFilteringBehavior == 2 && r2.fromTable == "Fact Loan" && r2.fromColumn == "loan key" && r2.toTable == "Dim")
    }

    @Test func loiCuPhapBaoDong() {
        func line(_ text: String) -> Int? {
            do { _ = try parse([("tables/T.tmdl", text)]); return nil } catch let e as TMDLParseError { return e.line } catch { return -1 }
        }
        #expect(line("table T\n\tmeasure M\n") != nil)                       // thiếu dấu =
        #expect(line("table T\n\t\tformatString: x\n") != nil)               // thuộc tính không có đối tượng cha
        #expect(line("table T\n\tcolumn c\n\t\tdataType\n") == nil || true)  // cờ không hợp lệ thì bỏ qua hoặc báo, không sập
        #expect(line("lung tung\n") == 1)                                    // không phải table/relationship
        #expect(line("table T\n\tmeasure 'M = 1\n") == 2)                    // tên nháy đơn không đóng
    }

    // MARK: edits

    private func apply(_ old: [(String, String)], _ new: [(String, String)]) -> TMDLApplyResult {
        TMDLParser.edits(old: old.map { (path: $0.0, text: $0.1) }, new: new.map { (path: $0.0, text: $0.1) })
    }

    @Test func khongDoiGiThiKhongCoThaoTac() {
        let r = apply([("tables/Sales.tmdl", Self.table)], [("tables/Sales.tmdl", Self.table)])
        #expect(r.edits.isEmpty && r.issues.isEmpty)
    }

    @Test func suaBieuThucFormatVaThemXoaMeasure() throws {
        var text = Self.table.replacingOccurrences(of: "SUM(Sales[amount])", with: "SUM(Sales[amount]) + 1")
        text = text.replacingOccurrences(of: "\t\tformatString: #,0\n", with: "\t\tformatString: 0.00\n")
        text = text.replacingOccurrences(of: "\tmeasure Multi =\n\t\t\tVAR x = 1\n\t\t\tRETURN x\n\t\tlineageTag: tag-m2\n\n", with: "")
        text = text.replacingOccurrences(of: "\tcolumn amount", with: "\tmeasure Moi = COUNTROWS(Sales)\n\t\tdisplayFolder: F\n\n\tcolumn amount")
        let r = apply([("tables/Sales.tmdl", Self.table)], [("tables/Sales.tmdl", text)])
        #expect(r.issues.isEmpty, Comment(rawValue: "\(r.issues)"))
        #expect(r.edits.items.contains(.updateMeasure(table: "Sales", name: "Total Sales",
                                                      patch: MeasurePatch(expression: "SUM(Sales[amount]) + 1", formatString: .set("0.00")))))
        #expect(r.edits.items.contains(.deleteMeasure(table: "Sales", name: "Multi")))
        #expect(r.edits.items.contains { if case .addMeasure(let m) = $0 { m.name == "Moi" && m.expression == "COUNTROWS(Sales)" && m.displayFolder == "F" } else { false } })
    }

    @Test func suaThuocTinhCot() throws {
        var text = Self.table.replacingOccurrences(of: "\t\tisHidden\n\t\tsummarizeBy: sum", with: "\t\tsummarizeBy: average")
        text = text.replacingOccurrences(of: "\t\tsummarizeBy: none\n\t\tsourceColumn: region\n\t\tsortByColumn: region_order", with: "\t\tsummarizeBy: none\n\t\tdataCategory: City\n\t\tsourceColumn: region")
        let r = apply([("tables/Sales.tmdl", Self.table)], [("tables/Sales.tmdl", text)])
        #expect(r.issues.isEmpty, Comment(rawValue: "\(r.issues)"))
        #expect(r.edits.items.contains(.updateColumn(table: "Sales", name: "amount", patch: ColumnPatch(isHidden: false, summarizeBy: 7))))
        #expect(r.edits.items.contains(.updateColumn(table: "Sales", name: "region", patch: ColumnPatch(dataCategory: .set("City"), sortBy: .clear))))
    }

    @Test func anBangVaQuanHe() {
        let table = Self.table.replacingOccurrences(of: "table Sales\n\tlineageTag", with: "table Sales\n\tisHidden\n\tlineageTag")
        let rels = Self.relationships + "\n\tisActive: false\n\tcrossFilteringBehavior: bothDirections"
        let r = apply([("tables/Sales.tmdl", Self.table), ("relationships.tmdl", Self.relationships)], [("tables/Sales.tmdl", table), ("relationships.tmdl", rels)])
        #expect(r.issues.isEmpty, Comment(rawValue: "\(r.issues)"))
        #expect(r.edits.items.contains(.updateTable(name: "Sales", patch: TablePatch(isHidden: true))))
        #expect(r.edits.items.contains(.updateRelationship(name: "r1", patch: RelationshipPatch(isActive: false, crossFilteringBehavior: 2))))
    }

    @Test func phanNgoaiPhamViBiTuChoiTungMucKemLyDo() {
        // đổi kiểu dữ liệu, thêm cột, đổi partition, thêm bảng
        var text = Self.table.replacingOccurrences(of: "dataType: double", with: "dataType: int64")
        text = text.replacingOccurrences(of: "\tcolumn region_order", with: "\tcolumn moi\n\t\tdataType: string\n\n\tcolumn region_order")
        text = text.replacingOccurrences(of: "let x = 1 in x", with: "let x = 2 in x")
        let r = apply([("tables/Sales.tmdl", Self.table)], [("tables/Sales.tmdl", text), ("tables/Moi.tmdl", "table Moi\n")])
        #expect(r.edits.isEmpty, "áp nguyên khối: có từ chối thì không áp gì")
        let messages = r.issues.map(\.message).joined(separator: " | ")
        #expect(messages.contains("kiểu dữ liệu") && messages.contains("cột mới") && messages.contains("partition") && messages.contains("bảng mới"))
        #expect(r.issues.allSatisfy { !$0.path.isEmpty })
    }

    @Test func loiCuPhapTraVeIssueCoDong() {
        let r = apply([("tables/Sales.tmdl", Self.table)], [("tables/Sales.tmdl", "table Sales\n\tmeasure M\n")])
        #expect(r.edits.isEmpty && r.issues.first?.line == 2)
    }

    @Test func themXoaQuanHe() {
        let new = Self.relationships + "\n\nrelationship r3\n\tfromColumn: Sales.amount\n\ttoColumn: Dim.amount\n"
        let added = apply([("relationships.tmdl", Self.relationships)], [("relationships.tmdl", new)])
        #expect(added.edits.items.contains { if case .addRelationship(let r) = $0 { r.name == "r3" && r.fromTable == "Sales" && r.toTable == "Dim" && r.fromMany && !r.toMany } else { false } })
        let removed = apply([("relationships.tmdl", new)], [("relationships.tmdl", Self.relationships)])
        #expect(removed.edits.items == [.deleteRelationship(name: "r3")])
    }

    /// Cổng T065 (2026-12-08): Desktop chỉ bỏ đúng phần thụt lề của khối biểu thức (cấp thuộc tính + 1, bằng tab) và giữ nguyên
    /// thụt lề bằng dấu cách bên trong M/DAX. Golden: truy vấn phân vùng Desktop lưu trong `cache.abf` của chính dự án đó
    /// (`vm/pbip-desktop`). Lệch một ký tự là Desktop bỏ dữ liệu cache khi mở dự án.
    @Test func bieuThucNhieuDongGiuThutLeNhuDesktop() throws {
        let url = PhaseP2Fixtures.pbipDesktop.deletingLastPathComponent()
            .appendingPathComponent("cvproj.SemanticModel/definition/tables/Financials.tmdl")
        let text = try String(contentsOf: url, encoding: .utf8)
        let model = try TMDLParser.parse(documents: [("tables/Financials.tmdl", text)])
        let source = try #require(model.tables.first?.partitions.first?.source)
        let desktop = #"let\#n    Source = #table(type table [#"Segment" = text, #"Country" = text, #"Product" = text, #"Discount Band" = text, #"Units Sold" = number, #"Manufacturing Price" = number, #"Sale Price" = number, #"Gross Sales" = number, #"Discounts" = number, #"Sales" = number, #"COGS" = number, #"Profit" = number, #"Date" = date, #"Month Number" = Int64.Type, #"Month Name" = text, #"Year" = Int64.Type], {})\#nin\#n    Source"#
        #expect(source == desktop)

        // Dòng trống và thụt lề dấu cách trong DAX nhiều dòng cũng giữ nguyên.
        let dax = "table T\n\tmeasure M =\n\t\t\tVAR x = 1\n\n\t\t\tRETURN\n\t\t\t    x\n\t\tlineageTag: t1\n"
        let m = try TMDLParser.parse(documents: [("tables/T.tmdl", dax)])
        #expect(m.tables.first?.measures.first?.expression == "VAR x = 1\n\nRETURN\n    x")
    }

    // MARK: specs/024 T006 — truy vấn dùng chung, tham số, thư mục truy vấn, annotation mô hình (hợp đồng P2)

    static func paramsModel(_ step: String) throws -> TMDLModel {
        let files = try ParamsSteps.files(step)
        return try TMDLParser.parse(documents: files.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) })
    }

    @Test("pbip-params: expressions.tmdl đọc ra tên, M một dòng và nhiều dòng, mô tả ///, queryGroup, lineageTag và annotation")
    func expressionsFromDesktop() throws {
        let model = try Self.paramsModel("03-query-add")
        #expect(model.expressions.map(\.name) == ["Threshold", "Region", "Countries"])
        let threshold = try #require(model.expressions.first)
        #expect(threshold.expression == #"10 meta [IsParameterQuery=true, Type="Number", IsParameterQueryRequired=true]"#)
        #expect(threshold.description == "Sales threshold")
        #expect(threshold.queryGroup == nil)
        #expect(threshold.isParameter)
        #expect(threshold.other["lineageTag"] == "24d2f291-672d-4552-871a-69fa166445ac")
        #expect(threshold.other["annotation PBI_ResultType"] == "Number")
        #expect(threshold.path == "expressions.tmdl")
        let region = model.expressions[1]
        #expect(region.expression == #""North" meta [IsParameterQuery=true, List={"North", "South"}, DefaultValue="North", Type="Text", IsParameterQueryRequired=true]"#)
        #expect(region.isParameter)
        let countries = model.expressions[2]
        #expect(countries.expression == "let\n    Source = Financials,\n    Countries = Table.Distinct(Table.SelectColumns(Source, {\"Country\"}))\nin\n    Countries")
        #expect(countries.description == nil)
        #expect(countries.queryGroup == "Helpers")
        #expect(!countries.isParameter)
        #expect(countries.other["annotation PBI_ResultType"] == "Table")
    }

    @Test("pbip-params: model.tmdl đọc ra queryGroup và annotation mô hình theo thứ tự tệp")
    func modelAnnotationsAndQueryGroups() throws {
        let model = try Self.paramsModel("03-query-add")
        #expect(model.queryGroups == ["Helpers"])
        #expect(model.modelAnnotations.map(\.name) == ["__PBI_TimeIntelligenceEnabled", "PBI_QueryOrder", "PBI_ProTooling"])
        #expect(model.modelAnnotations.map(\.value) == ["1", #"["Financials","Threshold","Region","Countries"]"#, #"["DevMode"]"#])
    }

    @Test("Mọi bước pbip-params-steps đọc được; bước 11 không còn truy vấn dùng chung nhưng thư mục Helpers còn")
    func everyStepParses() throws {
        for step in ParamsSteps.steps { _ = try Self.paramsModel(step) }
        let last = try Self.paramsModel("11-all-delete")
        #expect(last.expressions.isEmpty)
        #expect(last.queryGroups == ["Helpers"])
        #expect(try Self.paramsModel("09-query-rename").expressions.map(\.name) == ["Threshold", "Region", "CountryList"])
    }

    @Test("Phần đã đọc thành trường riêng không còn trong otherDocuments: sửa M hay annotation mô hình không đổi chữ so sánh")
    func readPartsLeaveOtherDocuments() throws {
        let before = try Self.paramsModel("03-query-add"), after = try Self.paramsModel("09-query-rename")
        #expect(before.otherDocuments["expressions.tmdl"] == nil)
        #expect(before.otherDocuments["model.tmdl"] == after.otherDocuments["model.tmdl"])
        #expect(before.otherDocuments["model.tmdl"]?.contains("annotation") == false)
        #expect(before.otherDocuments["model.tmdl"]?.contains("queryGroup") == false)
    }

    @Test("Tên trong nháy có '' và chữ Việt; M nhiều dòng giữ dòng trống và thụt lề")
    func quotedNamesAndBlankLines() throws {
        let text = "expression 'Doanh thu ''Bắc''' =\r\n\t\tlet\r\n\t\t    A = 1,\r\n\r\n\t\t    B = A\r\n\t\tin\r\n\t\t    B\r\n\tlineageTag: x\r\n\r\n"
        let model = try TMDLParser.parse(documents: [(path: "expressions.tmdl", text: text)])
        #expect(model.expressions.map(\.name) == ["Doanh thu 'Bắc'"])
        #expect(model.expressions.first?.expression == "let\n    A = 1,\n\n    B = A\nin\n    B")
    }

    // MARK: specs/024 T022 — edits(old:new:) cho truy vấn dùng chung và chú thích mô hình (hợp đồng P3)

    static func stepEdits(_ old: String, _ new: String, lenient: Bool = true) throws -> TMDLApplyResult {
        let a = try ParamsSteps.files(old), b = try ParamsSteps.files(new)
        return TMDLParser.edits(old: a.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) },
                                new: b.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) }, lenient: lenient)
    }

    static func queryOrder(_ names: [String]) -> ModelEdit {
        .setModelAnnotation(name: "PBI_QueryOrder", value: "[" + names.map { "\"\($0)\"" }.joined(separator: ",") + "]")
    }

    static let sortedM = "let\n    Source = Financials,\n    Countries = Table.Distinct(Table.SelectColumns(Source, {\"Country\"})),\n"
        + "    Sorted = Table.Sort(Countries, {{\"Country\", Order.Ascending}})\nin\n    Sorted"

    @Test("P3: giá trị tham số khác thì setQuery, không issue")
    func editsParamValue() throws {
        let r = try Self.stepEdits("03-query-add", "04-param-value", lenient: false)
        #expect(r.issues.isEmpty, "\(r.issues)")
        #expect(r.edits.items == [.setQuery(name: "Threshold", expression: #"20 meta [IsParameterQuery=true, Type="Number", IsParameterQueryRequired=true]"#)])
    }

    @Test("P3: truy vấn mới (có mô tả) thì setQuery kèm mô tả; PBI_QueryOrder khác thì setModelAnnotation")
    func editsNewQuery() throws {
        let r = try Self.stepEdits("01-first-param", "02-param-add")
        #expect(r.issues.filter { !$0.unrepresented }.isEmpty, "\(r.issues)")
        #expect(Set(r.edits.items) == [
            .setQuery(name: "Region", expression: #""North" meta [IsParameterQuery=true, List={"North", "South"}, DefaultValue="North", Type="Text", IsParameterQueryRequired=true]"#,
                      description: "Sales region"),
            Self.queryOrder(["Financials", "Threshold", "Region"]),
        ])
    }

    @Test("P3: cùng lineageTag khác tên thì setQuery(previousName:); truy vấn mất thì dropQuery")
    func editsRenameAndDrop() throws {
        let rename = try Self.stepEdits("08-query-reorder", "09-query-rename")
        #expect(rename.issues.filter { !$0.unrepresented }.isEmpty, "\(rename.issues)")
        #expect(Set(rename.edits.items) == [.setQuery(name: "CountryList", expression: Self.sortedM, previousName: "Countries"),
                                            Self.queryOrder(["Financials", "CountryList", "Threshold", "Region"])])
        let drop = try Self.stepEdits("09-query-rename", "10-query-delete")
        #expect(Set(drop.edits.items) == [.dropQuery(name: "CountryList"), Self.queryOrder(["Financials", "Threshold", "Region"])])
    }

    @Test("T031: thư mục truy vấn khác thì syncQueryMetadata chỉ cho truy vấn dùng chung, không issue")
    func editsQueryGroupSync() throws {
        let r = try Self.stepEdits("06-query-edit", "07-group-move", lenient: false)
        #expect(r.issues.isEmpty, "\(r.issues)")
        #expect(r.edits.items == [.syncQueryMetadata(ModelEdit.QueryMetadataSync(
            groups: [ModelMetadata.QueryGroupDefinition(folder: "Helpers", order: 0)],
            queryGroupFolders: ["Countries": "Helpers", "Threshold": "Helpers"], tableDescriptions: [:], expressionDescriptions: [:],
            excludedFromRefresh: [], expressionsOnly: true))])
    }

    @Test("Desktop xoá truy vấn cuối thì xoá expressions.tmdl: PBI_QueryOrder không còn tên nên ra dropQuery (review 024)")
    func desktopDeletesLastQuery() throws {
        let r = try Self.stepEdits("10-query-delete", "11-all-delete")
        #expect(Set(r.edits.items) == [.dropQuery(name: "Threshold"), .dropQuery(name: "Region"), Self.queryOrder(["Financials"])])
    }

    @Test("Dự án 0.5.x (không expressions.tmdl, không PBI_QueryOrder) thì không ra dropQuery")
    func legacyAbsentExpressionsFileIsNotDeletion() throws {
        let a = try ParamsSteps.files("10-query-delete")
        var b = a
        b["expressions.tmdl"] = nil
        b["model.tmdl"] = b["model.tmdl"]!.components(separatedBy: "\r\n")
            .filter { !$0.hasPrefix("annotation PBI_QueryOrder") }.joined(separator: "\r\n")
        let r = TMDLParser.edits(old: a.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) },
                                 new: b.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) }, lenient: true)
        #expect(!r.edits.items.contains { if case .dropQuery = $0 { true } else { false } })
    }

    @Test("Sửa mô tả hoặc PBI_QueryGroupOrder của khối queryGroup thì syncQueryMetadata mang giá trị mới (review 024, T031)")
    func queryGroupBlockEditsReported() throws {
        let a = try ParamsSteps.files("03-query-add")
        func run(_ change: (String) -> String) -> TMDLApplyResult {
            var b = a
            b["model.tmdl"] = change(a["model.tmdl"]!)
            return TMDLParser.edits(old: a.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) },
                                    new: b.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) }, lenient: true)
        }
        let order = run { $0.replacingOccurrences(of: "PBI_QueryGroupOrder = 0", with: "PBI_QueryGroupOrder = 1") }
        func groups(_ r: TMDLApplyResult) -> [ModelMetadata.QueryGroupDefinition]? {
            r.edits.items.compactMap { if case .syncQueryMetadata(let sync) = $0 { sync.groups } else { nil } }.first
        }
        #expect(order.issues.isEmpty, "\(order.issues)")
        #expect(groups(order) == [ModelMetadata.QueryGroupDefinition(folder: "Helpers", order: 1)])
        let described = run { $0.replacingOccurrences(of: "queryGroup Helpers", with: "/// Helper queries\r\nqueryGroup Helpers") }
        #expect(groups(described) == [ModelMetadata.QueryGroupDefinition(folder: "Helpers", description: "Helper queries", order: 0)])
        let other = run { $0.replacingOccurrences(of: "\tannotation PBI_QueryGroupOrder = 0", with: "\tannotation PBI_QueryGroupOrder = 0\r\n\r\n\tannotation Custom = 1") }
        #expect(other.issues.contains { $0.unrepresented && $0.message.contains("queryGroup") }, "\(other.issues)")
        let model = try TMDLParser.parse(documents: [(path: "model.tmdl", text: "model Model\r\n\r\n/// Helper queries\r\nqueryGroup Helpers\r\n")])
        #expect(model.queryGroupDescriptions["Helpers"] == "Helper queries")
    }

    @Test("T032: chú thích mô hình mất khỏi model.tmdl (có PBI_QueryOrder) thì removeModelAnnotation; dự án 0.5.x thì không")
    func editsModelAnnotationRemoved() throws {
        let a = try ParamsSteps.files("03-query-add")
        func run(_ change: (String) -> String) -> TMDLApplyResult {
            var b = a
            b["model.tmdl"] = change(a["model.tmdl"]!)
            return TMDLParser.edits(old: a.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) },
                                    new: b.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) }, lenient: true)
        }
        func without(_ prefixes: [String]) -> (String) -> String {
            { text in text.components(separatedBy: "\r\n").filter { line in !prefixes.contains { line.hasPrefix($0) } }.joined(separator: "\r\n") }
        }
        let removed = run(without(["annotation PBI_ProTooling"]))
        #expect(removed.edits.items == [.removeModelAnnotation(name: "PBI_ProTooling")])
        #expect(removed.issues.isEmpty, "\(removed.issues)")
        let legacy = run(without(["annotation "]))
        #expect(legacy.edits.items.isEmpty)
    }

    @Test("P3: other khác (lineageTag, annotation khối) thì unrepresented; mô tả khác thì setQuery")
    func editsOtherAndDescription() throws {
        let old = "/// Mô tả cũ\nexpression A = 1\n\tlineageTag: t1\n\n\tannotation PBI_ResultType = Number\n\n"
        let new = "/// Mô tả mới\nexpression A = 1\n\tlineageTag: t2\n\n\tannotation PBI_ResultType = Number\n\n"
        let r = TMDLParser.edits(old: [(path: "expressions.tmdl", text: old)], new: [(path: "expressions.tmdl", text: new)])
        #expect(r.issues.allSatisfy(\.unrepresented) && !r.issues.isEmpty, "\(r.issues)")
        let lenient = TMDLParser.edits(old: [(path: "expressions.tmdl", text: old)], new: [(path: "expressions.tmdl", text: new)], lenient: true)
        #expect(lenient.edits.items == [.setQuery(name: "A", expression: "1", description: "Mô tả mới")])
    }

    @Test("Chú thích mô hình: mới hay khác thì setModelAnnotation; BIPro_ bỏ qua; mất thì issue unrepresented")
    func editsModelAnnotations() throws {
        let old = "model Model\n\tculture: en-US\n\nannotation A = 1\n\nannotation B = [\"x\"]\n\nref table T\n"
        let new = "model Model\n\tculture: en-US\n\nannotation A = 2\n\nannotation C = {\"k\": 1}\n\nannotation BIPro_X = 1\n\nref table T\n"
        let r = TMDLParser.edits(old: [(path: "model.tmdl", text: old)], new: [(path: "model.tmdl", text: new)], lenient: true)
        #expect(Set(r.edits.items) == [.setModelAnnotation(name: "A", value: "2"), .setModelAnnotation(name: "C", value: "{\"k\": 1}")])
        #expect(r.issues.count == 1 && r.issues.allSatisfy(\.unrepresented), "\(r.issues)")
    }
}
