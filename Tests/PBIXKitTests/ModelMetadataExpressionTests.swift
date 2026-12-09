import Foundation
import Testing
@testable import PBIXKit

/// Golden Desktop 2.160 của đợt 024 (`vm/pbip-params-steps/NN-…`, QUAN-SAT §6): dự án sau từng thao tác Power Query.
enum ParamsSteps {
    static let root = PhaseP2Fixtures.evidence.appendingPathComponent("vm/pbip-params-steps", isDirectory: true)
    static let steps = ["01-first-param", "02-param-add", "03-query-add", "04-param-value", "05-param-list-value", "06-query-edit",
                        "07-group-move", "08-query-reorder", "09-query-rename", "10-query-delete", "11-all-delete"]

    static func definition(_ step: String) -> URL {
        root.appendingPathComponent("\(step)/cvproj.SemanticModel/definition", isDirectory: true)
    }

    /// Tệp TMDL của một bước (đường dẫn tương đối dưới `definition/` → chữ).
    static func files(_ step: String) throws -> [String: String] {
        let dir = definition(step)
        try #require(FileManager.default.fileExists(atPath: dir.path), "Thiếu golden \(dir.path)")
        var out: [String: String] = [:]
        let walker = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "tmdl" else { continue }
            let rel = String(url.standardizedFileURL.path.dropFirst(dir.standardizedFileURL.path.count + 1))
            out[rel] = try String(contentsOf: url, encoding: .utf8)
        }
        return out
    }

    /// Mô hình đọc từ `cache.abf` Desktop ghi ở bước đó.
    static func metadata(_ step: String) throws -> ModelMetadata {
        let cache = try PhaseP2Fixtures.data(root.appendingPathComponent("\(step)/cvproj.SemanticModel/.pbi/cache.abf"))
        let (abf, _) = try DataModelStream.decompress(cache)
        return try ModelMetadata(sqlite: try ABFBackup(data: abf).contents(named: "metadata.sqlitedb"))
    }
}

/// specs/024 T004: `ModelMetadata` đọc `LineageTag` và annotation (ObjectType 41) của dòng `Expression`.
@Suite("024 — ModelMetadata đọc lineageTag và annotation của truy vấn dùng chung")
struct ModelMetadataExpressionTests {
    @Test("pbip-params: lineageTag và annotation từng truy vấn, theo thứ tự ID, như Desktop ghi trong expressions.tmdl")
    func lineageTagsAndAnnotations() throws {
        let meta = try ParamsSteps.metadata("03-query-add")
        #expect(meta.expressions == ["Threshold", "Region", "Countries"])
        #expect(meta.expressionLineageTags == [
            "Threshold": "24d2f291-672d-4552-871a-69fa166445ac",
            "Region": "1fdc3a6e-ee35-47d6-beb9-5bcd369a4458",
            "Countries": "093c5140-46a6-4bda-a45a-e6d22b5346cc",
        ])
        #expect(meta.expressionAnnotations["Threshold"]?.map(\.name) == ["PBI_NavigationStepName", "PBI_ResultType"])
        #expect(meta.expressionAnnotations["Threshold"]?.map(\.value) == ["Navigation", "Number"])
        #expect(meta.expressionAnnotations["Region"]?.map(\.value) == ["Navigation", "Text"])
        #expect(meta.expressionAnnotations["Countries"]?.map(\.value) == ["Navigation", "Table"])
    }

    @Test("Mô hình không có truy vấn dùng chung: hai bảng tra rỗng")
    func noExpressions() throws {
        let meta = try ParamsSteps.metadata("11-all-delete")
        #expect(meta.expressions.isEmpty)
        #expect(meta.expressionLineageTags.isEmpty)
        #expect(meta.expressionAnnotations.isEmpty)
    }

    @Test("Sao chép mô hình (sửa một measure) giữ lineageTag và annotation của truy vấn")
    func copyingKeepsExpressionMetadata() throws {
        let meta = try ParamsSteps.metadata("03-query-add")
        let copy = ModelMetadata(copying: meta)
        #expect(copy.expressionLineageTags == meta.expressionLineageTags)
        #expect(copy.expressionAnnotations["Countries"]?.map(\.value) == ["Navigation", "Table"])
    }
}
