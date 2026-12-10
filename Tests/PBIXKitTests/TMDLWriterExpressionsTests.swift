import Foundation
import Testing
@testable import PBIXKit

/// specs/024 T009: `TMDLWriter` ghi truy vấn dùng chung, tham số và thư mục truy vấn như Desktop 2.160
/// (hợp đồng W1, W2, W3, W5, P1; golden `vm/pbip-params-steps`).
@Suite("024 — TMDLWriter ghi expressions.tmdl và queryGroup")
struct TMDLWriterExpressionsTests {
    static func files(_ model: ModelMetadata) -> [String: String] {
        Dictionary(TMDLWriter.documents(for: model).map { ($0.path, $0.text) }, uniquingKeysWith: { a, _ in a })
    }

    static func lf(_ text: String) -> String { text.replacingOccurrences(of: "\r\n", with: "\n") }

    static func entry(_ text: String, _ key: String) -> String? {
        TMDLDocumentTree.parse(text).entries.first { $0.key == key }.map { $0.render() }
    }

    @Test("W1: không có truy vấn dùng chung thì không có expressions.tmdl")
    func noExpressionsNoDocument() throws {
        let files = Self.files(try ParamsSteps.metadata("11-all-delete"))
        #expect(files["expressions.tmdl"] == nil)
    }

    @Test("W2, W3: dựng từ cache.abf của 03-query-add ra expressions.tmdl trùng từng byte tệp Desktop (bỏ CRLF)")
    func expressionsMatchDesktop() throws {
        let files = Self.files(try ParamsSteps.metadata("03-query-add"))
        let desktop = try ParamsSteps.files("03-query-add")
        #expect(files["expressions.tmdl"] == Self.lf(try #require(desktop["expressions.tmdl"])))
    }

    @Test("W2: M nhiều dòng sau bước query-edit, thư mục sau group-move, tên mới sau query-rename đều trùng Desktop")
    func laterStepsMatchDesktop() throws {
        for step in ["06-query-edit", "07-group-move", "09-query-rename", "10-query-delete"] {
            let files = Self.files(try ParamsSteps.metadata(step))
            let desktop = try ParamsSteps.files(step)
            #expect(files["expressions.tmdl"] == Self.lf(try #require(desktop["expressions.tmdl"])), "\(step)")
        }
    }

    @Test("W4: khối queryGroup của model.tmdl trùng Desktop, đứng sau thuộc tính model và trước ref table")
    func queryGroupMatchesDesktop() throws {
        let model = try #require(Self.files(try ParamsSteps.metadata("03-query-add"))["model.tmdl"])
        let desktop = Self.lf(try #require(try ParamsSteps.files("03-query-add")["model.tmdl"]))
        let ours = try #require(Self.entry(model, "queryGroup Helpers"))
        #expect(ours == Self.entry(desktop, "queryGroup Helpers"))
        let keys = TMDLDocumentTree.parse(model).entries.map(\.kind)
        let group = try #require(keys.firstIndex(of: "queryGroup")), firstRef = try #require(keys.firstIndex(of: "ref table"))
        #expect(keys.first == "model" && group < firstRef)
        // Thư mục rỗng vẫn ghi (bước 11).
        let empty = try #require(Self.files(try ParamsSteps.metadata("11-all-delete"))["model.tmdl"])
        #expect(Self.entry(empty, "queryGroup Helpers") != nil)
    }

    @Test("Cùng mô hình thì cùng chữ")
    func deterministic() throws {
        let meta = try ParamsSteps.metadata("03-query-add")
        #expect(Self.files(meta) == Self.files(meta))
    }

    @Test("P1: đọc lại bản dựng ra đúng tên, M, mô tả, thư mục; tham số ngày, logic, thập phân, Text có List; tên có nháy")
    func roundTrip() throws {
        let meta = try ParamsSteps.metadata("03-query-add").applying(ModelEdits([
            .setQuery(name: "StartDate", expression: #"#date(2024, 1, 31) meta [IsParameterQuery=true, Type="Date", IsParameterQueryRequired=true]"#),
            .setQuery(name: "Flag", expression: #"true meta [IsParameterQuery=true, Type="Logical", IsParameterQueryRequired=true]"#),
            .setQuery(name: "Rate", expression: #"0.25 meta [IsParameterQuery=true, Type="Number", IsParameterQueryRequired=false]"#,
                      description: "Tỉ lệ\nhai dòng"),
            .setQuery(name: "Doanh thu 'Q1'", expression: "let\n    Source = Financials\nin\n    Source"),
        ]))
        let text = try #require(Self.files(meta)["expressions.tmdl"])
        #expect(text.contains("expression 'Doanh thu ''Q1''' =\n"))
        let parsed = try TMDLParser.parse(documents: [(path: "expressions.tmdl", text: text)])
        #expect(parsed.expressions.map(\.name) == meta.expressions)
        for e in parsed.expressions {
            #expect(e.expression == meta.expressionBodies[e.name], "\(e.name)")
            #expect(e.description == meta.expressionDescriptions[e.name], "\(e.name)")
            #expect(e.queryGroup == meta.queryGroupFolders[e.name], "\(e.name)")
        }
        #expect(parsed.expressions.filter(\.isParameter).map(\.name) == ["Threshold", "Region", "StartDate", "Flag", "Rate"])
    }

    @Test("Tên có nháy: TMDLTextMerge gộp bản dựng vào tệp Desktop không lỗi")
    func quotedNameMerges() throws {
        let base = try ParamsSteps.metadata("03-query-add")
        let next = try base.applying(ModelEdits([.setQuery(name: "Doanh thu 'Q1'", expression: "1")]))
        let o = try #require(try ParamsSteps.files("03-query-add")["expressions.tmdl"])
        let merged = try TMDLTextMerge.merge(original: o, base: try #require(Self.files(base)["expressions.tmdl"]),
                                             new: try #require(Self.files(next)["expressions.tmdl"]))
        #expect(merged.hasPrefix(o))
        #expect(merged.hasSuffix("expression 'Doanh thu ''Q1''' = 1\r\n\r\n"))
    }

    // MARK: T019 — annotation mô hình (hợp đồng W4)

    @Test("W4: annotation mô hình trùng Desktop: sau queryGroup, trước ref table, cách nhau một dòng trống, JSON nguyên văn")
    func modelAnnotationsMatchDesktop() throws {
        for step in ["03-query-add", "08-query-reorder", "11-all-delete"] {
            let model = try #require(Self.files(try ParamsSteps.metadata(step))["model.tmdl"])
            let desktop = Self.lf(try #require(try ParamsSteps.files(step)["model.tmdl"]))
            let ours = TMDLDocumentTree.parse(model).entries.filter { $0.kind == "annotation" || $0.kind == "queryGroup" }.map { $0.render() }
            let theirs = TMDLDocumentTree.parse(desktop).entries.filter { $0.kind == "annotation" || $0.kind == "queryGroup" }.map { $0.render() }
            #expect(ours == theirs, "\(step)")
            let kinds = TMDLDocumentTree.parse(model).entries.map(\.kind)
            let lastAnnotation = try #require(kinds.lastIndex(of: "annotation")), firstRef = try #require(kinds.firstIndex(of: "ref table"))
            #expect(lastAnnotation < firstRef && kinds.firstIndex(of: "queryGroup").map { $0 < lastAnnotation } != false, "\(step)")
        }
    }

    @Test("W4: chú thích riêng BI Pro (BIPro_) không ra model.tmdl; chú thích mới của người dùng ra sau chú thích cuối")
    func biproAnnotationsExcluded() throws {
        let meta = try ParamsSteps.metadata("03-query-add").applying(ModelEdits([
            .setModelAnnotation(name: "BIPro_CalculationGroups", value: "[]"),
            .setModelAnnotation(name: "BIProTest", value: #"{"a": [1, 2]}"#),
        ]))
        let model = try #require(Self.files(meta)["model.tmdl"])
        #expect(!model.contains("BIPro_"))
        let annotations = TMDLDocumentTree.parse(model).entries.filter { $0.kind == "annotation" }.map(\.key)
        #expect(annotations == ["annotation __PBI_TimeIntelligenceEnabled", "annotation PBI_QueryOrder", "annotation PBI_ProTooling",
                                "annotation BIProTest"])
        #expect(model.contains("annotation BIProTest = {\"a\": [1, 2]}\n\n"))
    }

    @Test("Chú thích có giá trị nhiều dòng không ra TMDL (chưa quan sát cách Desktop ghi), TMDL vẫn đọc được (review 024)")
    func multilineAnnotationsExcluded() throws {
        let meta = try ParamsSteps.metadata("03-query-add").applying(ModelEdits([
            .setModelAnnotation(name: "ToolJSON", value: "{\n  \"a\": 1\n}"),
        ]))
        let files = Self.files(meta)
        let model = try #require(files["model.tmdl"])
        #expect(!model.contains("ToolJSON"))
        _ = try TMDLParser.parse(documents: files.map { (path: $0.key, text: $0.value) })
    }

    @Test("Mọi chú thích mô hình trong cache của golden đều có trong model.tmdl Desktop (không cần loại trừ thêm)")
    func desktopWritesEveryCachedAnnotation() throws {
        for step in ParamsSteps.steps {
            let cached = Set(try ParamsSteps.metadata(step).modelAnnotations.keys)
            let parsed = try TMDLParser.parse(documents: [(path: "model.tmdl", text: try #require(try ParamsSteps.files(step)["model.tmdl"]))])
            #expect(cached == Set(parsed.modelAnnotations.map(\.name)), "\(step)")
        }
    }
}
