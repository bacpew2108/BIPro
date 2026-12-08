import DAXEngine
import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T007, T009 (specs/022, research R3): `ModelBuilder` dựng mô hình có dữ liệu từ `ModelDefinition`, đánh giá M theo thứ tự phụ thuộc.
/// Giá trị mong đợi tính tay từ truy vấn M của `dot4-desktop.pbit` (QUAN-SAT §3), không lấy từ code.
@Suite("Phase P2 — ModelBuilder")
@MainActor
struct ModelBuilderTests {
    private func dot4Definition(minAmount: String, region: String) throws -> (ModelDefinition, [String: Data]) {
        let archive = try ZipArchive(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.dot4PBIT))
        var def = try ModelDefinition(tomJSON: try archive.read(try #require(archive.entry("DataModelSchema"))))
        for i in def.expressions.indices {
            let value = def.expressions[i].name == "pMinAmount" ? minAmount : region
            def.expressions[i].expression = def.expressions[i].expression.replacingOccurrences(of: "null meta", with: "\(value) meta")
        }
        var parts: [String: Data] = [:]
        for entry in archive.entries where entry.path.hasPrefix("Report/") || entry.path == "DiagramLayout" {
            parts[entry.path] = try archive.read(entry)
        }
        return (def, parts)
    }

    private func rows(_ workspace: Workspace, _ table: String) async throws -> [[String]] {
        let result = try await workspace.daxEngine().execute("EVALUATE '\(table)'")
        return try #require(result.tables.first).rows.map { $0.map(Self.text) }
    }

    private static func text(_ value: Value) -> String {
        switch value {
        case .blank: ""
        case .integer(let v): String(v)
        case .double(let v): v == v.rounded() ? String(Int64(v)) : String(v)
        case .currency(let v): String(Double(v) / 10_000)
        case .string(let s): s
        case .boolean(let b): b ? "true" : "false"
        case .dateTime(let d): String(d)
        }
    }

    @Test("dot4 với pMinAmount = 200, pRegion = North: ba bảng đúng dữ liệu, bảng tham chiếu bảng khác nạp sau bảng nó cần")
    func buildsDot4WithParameters() async throws {
        let (def, parts) = try dot4Definition(minAmount: "200", region: "\"North\"")
        let built = try await ModelBuilder.build(def, reportParts: parts, progress: nil)
        #expect(built.tableErrors.isEmpty)

        let workspace = try Workspace(data: built.data)
        let model = try #require(workspace.metadata)
        #expect(Set(model.userTables.map(\.name)) == ["T_ParamFiltered", "T_EnteredData", "T_ParamScaled"])
        #expect(try await rows(workspace, "T_ParamFiltered") == [["4", "North", "300", "100"]])
        #expect(try await rows(workspace, "T_EnteredData").sorted { $0[0] < $1[0] } == [["A1", "15", "First"], ["B2", "42", "Second"]])
        #expect(try await rows(workspace, "T_ParamScaled").sorted { $0[0] < $1[0] }
            == [["A1", "15", "First", "215"], ["B2", "42", "Second", "242"]])
        // Tham số được ghi lại thành truy vấn của mô hình, giữ `meta [...]` như Desktop.
        #expect(model.expressionBodies["pMinAmount"]?.hasPrefix("200 meta [IsParameterQuery=true") == true)
        // Báo cáo của mẫu đi theo tài liệu.
        #expect(workspace.report.pages.isEmpty == false)
    }

    @Test("Bảng nguồn lỗi chỉ làm hỏng bảng đó; quan hệ tới nó bị bỏ kèm cảnh báo; measure, cột tính toán, quan hệ còn lại có mặt")
    func failingTableIsIsolated() async throws {
        var def = ModelDefinition()
        def.tables = [
            .init(name: "Sales", columns: [
                .init(name: "Key", dataType: "int64", sourceColumn: "Key"),
                .init(name: "Amount", dataType: "double", sourceColumn: "Amount", formatString: "#,0.00"),
                .init(name: "Double", dataType: "double", expression: "Sales[Amount] * 2"),
            ], measures: [.init(name: "Total", expression: "SUM(Sales[Amount])", formatString: "#,0")],
                  partition: .m(#"#table(type table [Key = Int64.Type, Amount = number], {{1, 10}, {2, 20}, {1, 5}})"#)),
            .init(name: "Keys", columns: [.init(name: "Key", dataType: "int64", sourceColumn: "Key")],
                  partition: .m(#"#table(type table [Key = Int64.Type], {{1}, {2}})"#)),
            .init(name: "Broken", columns: [.init(name: "Key", dataType: "int64", sourceColumn: "Key")],
                  partition: .m(#"error "nguồn hỏng""#)),
        ]
        def.relationships = [
            .init(name: "r1", fromTable: "Sales", fromColumn: "Key", toTable: "Keys", toColumn: "Key"),
            .init(name: "r2", fromTable: "Sales", fromColumn: "Key", toTable: "Broken", toColumn: "Key", isActive: false),
        ]
        def.annotations["__PBI_TimeIntelligenceEnabled"] = "0"

        let built = try await ModelBuilder.build(def, reportParts: [:], progress: nil)
        #expect(Set(built.tableErrors.keys) == ["Broken"])
        #expect(built.tableErrors["Broken"]?.contains("nguồn hỏng") == true)
        #expect(built.warnings.contains { $0.contains("r2") })

        let workspace = try Workspace(data: built.data)
        let model = try #require(workspace.metadata)
        #expect(Set(model.userTables.map(\.name)) == ["Sales", "Keys"])
        #expect(model.relationships.map(\.name) == ["r1"])
        #expect(model.measures.first { $0.name == "Total" }?.formatString == "#,0")
        #expect(model.columns.first { $0.tableName == "Sales" && $0.name == "Amount" }?.formatString == "#,0.00")
        let total = try await workspace.daxEngine().execute(#"EVALUATE ROW("v", [Total], "d", SUM(Sales[Double]))"#)
        #expect(try #require(total.tables.first).rows.first.map { $0.map(Self.text) } == ["35", "70"])
    }

    @Test("Auto date/time bật: cột ngày có bảng ngày cục bộ do AutoDateTime tạo, bảng ngày trong định nghĩa không phát lại")
    func autoDateTablesAreRegenerated() async throws {
        var def = ModelDefinition()
        def.tables = [
            .init(name: "Orders", columns: [.init(name: "When", dataType: "dateTime", sourceColumn: "When")],
                  partition: .m(#"#table(type table [When = date], {{#date(2026, 1, 5)}, {#date(2027, 3, 1)}})"#)),
            .init(name: "LocalDateTable_00000000-0000-0000-0000-000000000001", isHidden: true,
                  columns: [.init(name: "Date", dataType: "dateTime", sourceColumn: "[Date]")],
                  partition: .dax("Calendar(Date(2026,1,1), Date(2027,12,31))"), isAutoDateTable: true),
        ]
        def.relationships = [.init(name: "d1", fromTable: "Orders", fromColumn: "When",
                                   toTable: "LocalDateTable_00000000-0000-0000-0000-000000000001", toColumn: "Date",
                                   joinOnDateBehavior: "datePartOnly")]
        def.annotations["__PBI_TimeIntelligenceEnabled"] = "1"

        let built = try await ModelBuilder.build(def, reportParts: [:], progress: nil)
        #expect(built.tableErrors.isEmpty)
        let model = try #require(try Workspace(data: built.data).metadata)
        let local = model.tables.map(\.name).filter { $0.hasPrefix("LocalDateTable_") }
        #expect(local.count == 1)
        #expect(local.first != "LocalDateTable_00000000-0000-0000-0000-000000000001")
        #expect(model.tables.contains { $0.name.hasPrefix("DateTableTemplate_") })
    }

    @Test("Tài liệu dựng từ mẫu ghi lại được bằng đường lưu T3 và mở lại không lỗi")
    func builtDocumentRoundTrips() async throws {
        let (def, parts) = try dot4Definition(minAmount: "100", region: "\"South\"")
        let built = try await ModelBuilder.build(def, reportParts: parts, progress: nil)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-p2-\(UUID().uuidString).pbix")
        try built.data.write(to: url)
        let reopened = try Workspace(data: try Data(contentsOf: url))
        #expect(reopened.modelError == nil)
        #expect(try await rows(reopened, "T_ParamFiltered") == [["3", "South", "250", "150"]])
    }
}
