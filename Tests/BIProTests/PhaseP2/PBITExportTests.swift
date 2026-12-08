import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T054 (specs/022, QUAN-SAT §3.2): xuất `.pbit` như Desktop — tham số giữ bản ghi `meta`, giá trị hiện tại thành `null`;
/// `Version` và `DataModelSchema` UTF-16LE không BOM; cột/bảng tính toán ghi đúng loại; đọc lại dựng được mô hình.
@Suite("Phase P2 — Xuất .pbit")
@MainActor
struct PBITExportTests {
    private func builtDot4() async throws -> Data {
        let pkg = try PBITReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.dot4PBIT))
        let loaded = try await PBITTemplateLoader.load(pkg, values: ["pMinAmount": "200", "pRegion": "North"], progress: nil)
        defer { UntitledDocuments.discard(loaded.url) }
        return try Data(contentsOf: loaded.url)
    }

    private func export(_ pbix: Data) throws -> (url: URL, package: PBITPackage) {
        let archive = try ZipArchive(data: pbix)
        let workspace = try Workspace(data: pbix)
        let pkg = try PBITWriter.exportFromPBIX(archive: archive, metadata: workspace.metadata)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-p2-\(UUID().uuidString).pbit")
        try PBITWriter.write(pkg, to: url)
        return (url, try PBITReader.read(pbitURL: url))
    }

    @Test("dot4 nạp 200/North rồi xuất lại: tham số null meta, DefaultValue/List giữ nguyên, mã hoá như Desktop")
    func exportsParametersLikeDesktop() async throws {
        let (url, reread) = try export(try await builtDot4())

        #expect(reread.parameters.map(\.name) == ["pMinAmount", "pRegion"])
        #expect(reread.parameters[0].defaultValue == "100")
        #expect(reread.parameters[0].allowedValues == ["50", "100", "200"])
        #expect(reread.parameters[1].defaultValue == nil)
        #expect(reread.parameters[1].type == .text)

        let archive = try ZipArchive(url: url)
        let version = try archive.read(try #require(archive.entry("Version")))
        #expect(version == Data([0x31, 0x00, 0x2E, 0x00, 0x33, 0x00, 0x32, 0x00]))
        let schema = try archive.read(try #require(archive.entry("DataModelSchema")))
        #expect(schema.prefix(2) == Data([0x7B, 0x00]))   // "{" UTF-16LE, không BOM
        #expect(archive.entry("DataModel") == nil)

        let def = try ModelDefinition(tomJSON: schema)
        #expect(def.expressions.first { $0.name == "pMinAmount" }?.expression
            == #"null meta [IsParameterQuery=true, List={50, 100, 200}, DefaultValue=100, Type="Number", IsParameterQueryRequired=true]"#)
        #expect(Set(def.tables.map(\.name)) == ["T_ParamFiltered", "T_EnteredData", "T_ParamScaled"])
        #expect(def.annotations["__PBI_TimeIntelligenceEnabled"] == "1")
        // Cổng T059: Desktop hiện (i) mô tả cho từng tham số; mô tả phải đi qua Load rồi xuất lại.
        #expect(def.expressions.first { $0.name == "pMinAmount" }?.description == "Minimum order threshold")
        #expect(def.expressions.first { $0.name == "pRegion" }?.description == "Target region filter")
    }

    @Test("Cột tính toán, bảng tính toán, measure, quan hệ: ghi đúng loại và dựng lại được từ mẫu đã xuất")
    func exportsCalculatedObjects() async throws {
        var def = ModelDefinition()
        def.tables = [
            .init(name: "Sales", columns: [
                .init(name: "Key", dataType: "int64", sourceColumn: "Key"),
                .init(name: "Amount", dataType: "double", sourceColumn: "Amount"),
                .init(name: "Double", dataType: "double", expression: "Sales[Amount] * 2"),
            ], measures: [.init(name: "Total", expression: "SUM(Sales[Amount])", formatString: "#,0")],
                  partition: .m(#"#table(type table [Key = Int64.Type, Amount = number], {{1, 10}, {2, 20}})"#)),
            .init(name: "Keys", columns: [.init(name: "Key", dataType: "int64", sourceColumn: "Key")],
                  partition: .m(#"#table(type table [Key = Int64.Type], {{1}, {2}})"#)),
            .init(name: "Big", partition: .dax("FILTER(Sales, Sales[Amount] > 15)")),
        ]
        def.relationships = [.init(name: "r1", fromTable: "Sales", fromColumn: "Key", toTable: "Keys", toColumn: "Key", crossFilteringBehavior: 2)]
        def.annotations["__PBI_TimeIntelligenceEnabled"] = "0"
        let built = try await ModelBuilder.build(def, reportParts: [:], progress: nil)

        let (_, reread) = try export(built.data)
        let again = try ModelDefinition(tomJSON: reread.dataModelSchemaJSON)
        let sales = try #require(again.tables.first { $0.name == "Sales" })
        #expect(sales.columns.first { $0.name == "Double" }?.expression == "Sales[Amount] * 2")
        #expect(sales.measures.map(\.name) == ["Total"])
        guard case .dax(let big) = again.tables.first(where: { $0.name == "Big" })?.partition else {
            Issue.record("bảng Big phải là bảng tính toán"); return
        }
        #expect(big == "FILTER(Sales, Sales[Amount] > 15)")
        #expect(again.relationships.first?.crossFilteringBehavior == 2)

        let rebuilt = try await ModelBuilder.build(again, reportParts: [:], progress: nil)
        #expect(rebuilt.tableErrors.isEmpty)
        #expect(rebuilt.warnings.isEmpty)
        let model = try #require(try Workspace(data: rebuilt.data).metadata)
        #expect(Set(model.userTables.map(\.name)) == ["Sales", "Keys", "Big"])
    }
}
