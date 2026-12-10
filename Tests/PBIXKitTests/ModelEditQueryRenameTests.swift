import Foundation
import Testing
@testable import PBIXKit

/// specs/024 T012: `setQuery(previousName:)` đổi tên dòng `Expression` tại chỗ, như Desktop đổi tên truy vấn (QUAN-SAT §6 bước
/// `09-query-rename`: `lineageTag` giữ nguyên, tên trong `PBI_QueryOrder` sửa tại chỗ).
@Suite("024 — setQuery(previousName:) đổi tên truy vấn giữ lineageTag")
struct ModelEditQueryRenameTests {
    static func sqlite(_ step: String) throws -> Data {
        let cache = try PhaseP2Fixtures.data(ParamsSteps.root.appendingPathComponent("\(step)/cvproj.SemanticModel/.pbi/cache.abf"))
        let (abf, _) = try DataModelStream.decompress(cache)
        return try ABFBackup(data: abf).contents(named: "metadata.sqlitedb")
    }

    static func written(_ edits: [ModelEdit], step: String = "08-query-reorder") throws -> ModelMetadata {
        var writer = try MetadataWriter(sqlite: try sqlite(step))
        try writer.apply(ModelEdits(edits))
        return try ModelMetadata(sqlite: try writer.serialize())
    }

    static let newM = "let\n    Source = Financials,\n    Countries = Table.Distinct(Table.SelectColumns(Source, {\"Country\"})),\n"
        + "    Sorted = Table.Sort(Countries, {{\"Country\", Order.Ascending}})\nin\n    Sorted"

    @Test("Đổi tên giữ ID, LineageTag, annotation, thư mục; PBI_QueryOrder đổi tại chỗ; trùng mô hình Desktop sau bước 09")
    func renameInPlace() throws {
        let before = try ModelMetadata(sqlite: try Self.sqlite("08-query-reorder"))
        let after = try Self.written([.setQuery(name: "CountryList", expression: Self.newM, previousName: "Countries")])
        let desktop = try ParamsSteps.metadata("09-query-rename")
        #expect(after.expressions == desktop.expressions)
        #expect(after.expressionLineageTags == desktop.expressionLineageTags)
        #expect(after.expressionLineageTags["CountryList"] == before.expressionLineageTags["Countries"])
        #expect(after.expressionAnnotations == desktop.expressionAnnotations)
        #expect(after.queryGroupFolders["CountryList"] == "Helpers")
        #expect(after.modelAnnotations["PBI_QueryOrder"] == desktop.modelAnnotations["PBI_QueryOrder"])
        #expect(after.expressionBodies["CountryList"] == Self.newM)
    }

    @Test("previousName trùng tên mới thì chỉ sửa M như cũ")
    func sameNameIsPlainUpdate() throws {
        let after = try Self.written([.setQuery(name: "Countries", expression: "1", previousName: "Countries")])
        #expect(after.expressions == ["Threshold", "Region", "Countries"])
        #expect(after.expressionBodies["Countries"] == "1")
    }

    @Test("previousName không còn thì lỗi, không áp dụng")
    func missingPreviousNameFails() throws {
        #expect(throws: (any Error).self) {
            _ = try Self.written([.setQuery(name: "X", expression: "1", previousName: "Không có")])
        }
        let meta = try ModelMetadata(sqlite: try Self.sqlite("08-query-reorder"))
        #expect(throws: ModelEditError.self) {
            _ = try meta.applying(ModelEdits([.setQuery(name: "X", expression: "1", previousName: "Không có")]))
        }
    }

    @Test("Tên mới trùng truy vấn khác hoặc bảng thì lỗi")
    func duplicateNameFails() throws {
        #expect(throws: (any Error).self) {
            _ = try Self.written([.setQuery(name: "Region", expression: "1", previousName: "Countries")])
        }
        #expect(throws: (any Error).self) {
            _ = try Self.written([.setQuery(name: "Financials", expression: "1", previousName: "Countries")])
        }
        let meta = try ModelMetadata(sqlite: try Self.sqlite("08-query-reorder"))
        #expect(throws: ModelEditError.self) {
            _ = try meta.applying(ModelEdits([.setQuery(name: "Region", expression: "1", previousName: "Countries")]))
        }
    }

    @Test("Mô hình trong bộ nhớ khớp MetadataWriter: tên, thứ tự, M, lineageTag, annotation, thư mục, PBI_QueryOrder")
    func inMemoryMatchesWriter() throws {
        let edit = ModelEdit.setQuery(name: "CountryList", expression: Self.newM, previousName: "Countries")
        let memory = try ModelMetadata(sqlite: try Self.sqlite("08-query-reorder")).applying(ModelEdits([edit]))
        let written = try Self.written([edit])
        #expect(memory.expressions == written.expressions)
        #expect(memory.expressionBodies == written.expressionBodies)
        #expect(memory.expressionLineageTags == written.expressionLineageTags)
        #expect(memory.expressionAnnotations == written.expressionAnnotations)
        #expect(memory.expressionDescriptions == written.expressionDescriptions)
        #expect(memory.queryGroupFolders == written.queryGroupFolders)
        #expect(memory.modelAnnotations["PBI_QueryOrder"] == written.modelAnnotations["PBI_QueryOrder"])
    }

    @Test("dropQuery trong bộ nhớ bỏ cả lineageTag, annotation, mô tả, thư mục như bản ghi SQLite (review 024)")
    func inMemoryDropMatchesWriter() throws {
        let before = try ModelMetadata(sqlite: try Self.sqlite("08-query-reorder"))
        let memory = try before.applying(ModelEdits([.dropQuery(name: "Countries")]))
        let written = try Self.written([.dropQuery(name: "Countries")])
        #expect(memory.expressionLineageTags == written.expressionLineageTags)
        #expect(memory.expressionAnnotations == written.expressionAnnotations)
        #expect(memory.expressionDescriptions == written.expressionDescriptions)
        #expect(memory.queryGroupFolders == written.queryGroupFolders)
        #expect(memory.modelAnnotations["PBI_QueryOrder"] == written.modelAnnotations["PBI_QueryOrder"])
    }

    @Test("T032: removeModelAnnotation xoá dòng Annotation của mô hình; bộ nhớ và SQLite như nhau; tên không có thì lỗi")
    func removeModelAnnotation() throws {
        let before = try ModelMetadata(sqlite: try Self.sqlite("03-query-add"))
        #expect(before.modelAnnotations["PBI_ProTooling"] != nil)
        let written = try Self.written([.removeModelAnnotation(name: "PBI_ProTooling")], step: "03-query-add")
        let memory = try before.applying(ModelEdits([.removeModelAnnotation(name: "PBI_ProTooling")]))
        #expect(written.modelAnnotations["PBI_ProTooling"] == nil)
        #expect(written.modelAnnotations == memory.modelAnnotations)
        #expect(written.modelAnnotationOrder == before.modelAnnotationOrder.filter { $0 != "PBI_ProTooling" })
        #expect(throws: (any Error).self) { try Self.written([.removeModelAnnotation(name: "Missing")], step: "03-query-add") }
        #expect(throws: (any Error).self) { try before.applying(ModelEdits([.removeModelAnnotation(name: "Missing")])) }
    }
}

