import ColumnStore
import Connectors
import Foundation
import Testing
@testable import BIPro

@Suite("Phase O Nhóm 4 — XLSX OOXML Exporter (O4-02)")
struct XLSXExporterTests {
    @Test func exportedXLSXRoundTripsThroughExcelSourceWithVietnameseAndXMLChars() async throws {
        let spec = XLSXWorksheetSpec(
            sheetName: "Báo cáo: 2026/Q1?",
            headers: ["Sản phẩm", "Ghi chú", "Doanh thu", "Đạt"],
            rows: [
                [.text("Cà phê <Đặc biệt>"), .text("A & B \"Top\""), .number(125000.5), .bool(true)],
                [.text("Trà xanh"), .empty, .number(-42), .bool(false)],
            ]
        )
        // Sanitized sheet name removes illegal Excel chars : / ?
        #expect(!spec.sheetName.contains(":"))
        #expect(!spec.sheetName.contains("/"))
        #expect(!spec.sheetName.contains("?"))

        let bytes = try XLSXExporter.export(spec: spec)
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("bipro-xlsx-\(UUID().uuidString).xlsx")
        try bytes.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let excel = ExcelSource(url: tmp)
        let items = try await excel.items()
        #expect(items.count == 1)
        let loaded = try await items[0].load(progress: nil)
        #expect(loaded.columns.map(\.name) == ["Sản phẩm", "Ghi chú", "Doanh thu", "Đạt"])
        #expect(loaded.rowCount == 2)
        #expect(loaded.value(row: 0, column: 0) == .string("Cà phê <Đặc biệt>"))
        #expect(loaded.value(row: 0, column: 1) == .string("A & B \"Top\""))
        #expect(loaded.value(row: 0, column: 2) == .double(125000.5))
        #expect(loaded.value(row: 1, column: 2) == .double(-42))
    }

    @Test func exportsTableDataToValidXLSX() async throws {
        let table = try TableData(columns: [
            TableColumn(name: "Region", data: ColumnBuilder.strings(["North", "South"])),
            TableColumn(name: "Revenue", data: ColumnBuilder.integers([100, 250])),
        ])
        let bytes = try XLSXExporter.export(table: table, sheetName: "Summary")
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("bipro-table-\(UUID().uuidString).xlsx")
        try bytes.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let items = try await ExcelSource(url: tmp).items()
        #expect(items.first?.name == "Summary")
        let loaded = try await items[0].load(progress: nil)
        #expect(loaded.rowCount == 2)
        #expect(loaded.value(row: 1, column: 0) == .string("South"))
    }
}
