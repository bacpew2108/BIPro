import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T004–T005 (specs/022): định nghĩa mô hình đọc từ `DataModelSchema` của `.pbit` và từ TMDL của dự án `.pbip`, cả hai do Desktop 2.160 lưu.
@Suite("Phase P2 — ModelDefinition")
struct ModelDefinitionTests {
    private func dot4Schema() throws -> Data {
        let archive = try ZipArchive(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.dot4PBIT))
        let entry = try #require(archive.entry("DataModelSchema"))
        return try archive.read(entry)
    }

    @Test("TOM JSON của dot4-desktop.pbit: bảng, cột, phân vùng M, tham số, chú thích")
    func readsTOMJSON() throws {
        let def = try ModelDefinition(tomJSON: try dot4Schema())

        #expect(def.tables.map(\.name) == ["T_ParamFiltered", "T_EnteredData", "T_ParamScaled"])
        let filtered = try #require(def.tables.first { $0.name == "T_ParamFiltered" })
        #expect(filtered.columns.map(\.name) == ["ID", "Region", "Amount", "OverThreshold"])
        #expect(filtered.columns.map(\.dataType) == ["int64", "string", "double", "double"])
        #expect(filtered.columns.allSatisfy { $0.sourceColumn == $0.name && $0.expression == nil })
        guard case .m(let source) = filtered.partition else { Issue.record("phân vùng phải là M"); return }
        #expect(source.hasPrefix("let\n    Source = #table("))
        #expect(source.contains("[Amount] >= pMinAmount and [Region] = pRegion"))
        #expect(!filtered.isAutoDateTable)

        let scaled = try #require(def.tables.first { $0.name == "T_ParamScaled" })
        guard case .m(let scaledSource) = scaled.partition else { Issue.record("phân vùng phải là M"); return }
        #expect(scaledSource.contains("Source = T_EnteredData"))

        #expect(def.expressions.map(\.name) == ["pMinAmount", "pRegion"])
        #expect(def.expressions.allSatisfy { $0.isParameter })
        #expect(def.expressions.first?.description == "Minimum order threshold")
        #expect(def.expressions.first?.expression.hasPrefix("null meta [IsParameterQuery=true, List={50, 100, 200}") == true)
        #expect(def.relationships.isEmpty)
        #expect(def.annotations["__PBI_TimeIntelligenceEnabled"] == "1")
    }

    @Test("TMDL của dự án Desktop cvproj: đủ bảng, cột, measure, quan hệ như tệp gốc")
    func readsTMDL() throws {
        let folder = PhaseP2Fixtures.pbipDesktop.deletingLastPathComponent()
            .appendingPathComponent("cvproj.SemanticModel/definition", isDirectory: true)
        try #require(FileManager.default.fileExists(atPath: folder.path))
        var documents: [(path: String, text: String)] = []
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "tmdl" else { continue }
            documents.append((String(url.path.dropFirst(folder.path.count + 1)), try String(contentsOf: url, encoding: .utf8)))
        }
        let def = try ModelDefinition(tmdl: try TMDLParser.parse(documents: documents))

        let names = Set(def.tables.map(\.name))
        #expect(names.contains("Financials"))
        #expect(names.count == 3)
        let financials = try #require(def.tables.first { $0.name == "Financials" })
        #expect(financials.columns.count == 16)
        #expect(financials.measures.map(\.name) == ["Total Sales", "Total Profit", "Profit Margin %"])
        #expect(financials.measures[2].formatString == "0.0%")
        #expect(financials.columns.first { $0.name == "Date" }?.dataType == "dateTime")
        #expect(financials.columns.first { $0.name == "Discount Band" }?.sourceColumn == "Discount Band")
        guard case .m(let source) = financials.partition else { Issue.record("Financials phải có phân vùng M"); return }
        #expect(source.hasPrefix("let\n"))
        #expect(source.contains("Source = #table(type table [#\"Segment\" = text"))
        #expect(!financials.isAutoDateTable)

        #expect(def.tables.filter { $0.isAutoDateTable }.count == 2)
        let local = try #require(def.tables.first { $0.name.hasPrefix("LocalDateTable_") })
        guard case .dax(let calendar) = local.partition else { Issue.record("bảng ngày cục bộ là bảng tính toán"); return }
        #expect(calendar.hasPrefix("Calendar(Date(Year(MIN('Financials'[Date]))"))

        #expect(def.relationships.count == 1)
        #expect(def.relationships.first?.fromTable == "Financials")
        #expect(def.relationships.first?.toColumn == "Date")
        #expect(def.relationships.first?.joinOnDateBehavior == "datePartOnly")
        #expect(def.annotations["__PBI_TimeIntelligenceEnabled"] == "1")
    }
}
