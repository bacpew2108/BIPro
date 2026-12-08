// Phase P T066: bảng 0 dòng (truy vấn rỗng như `#table(type table [...], {})`, Financials của dự án Desktop) lưu được như Desktop.
// Golden: bảng `T_Empty` (Txt, Num, Dbl, Dt, Flag; 0 dòng) do Desktop 2.160 ghi trong `cv-empty.pbix`, các tệp cột trong
// `docs/phase-p-evidence/vm/empty-table/` (mọi cột dữ liệu cùng một cặp tệp, RowNumber một cặp riêng).
import Foundation
import Testing
@testable import PBIXKit

@Suite struct EmptyTableWriteTests {
    private static let golden = PhaseP2Fixtures.evidence.appendingPathComponent("vm/empty-table", isDirectory: true)
    private static func file(_ name: String) throws -> Data { try Data(contentsOf: golden.appendingPathComponent(name)) }

    private static func encode() throws -> VertiPaqWriter.EncodedTable {
        try VertiPaqWriter.encodeTable(name: "T_Empty", tableID: 1125, partitionID: 1133, rowNumberID: 1126, columns: [
            .init(id: 1128, name: "Txt", values: .string([])),
            .init(id: 1129, name: "Num", values: .int64([])),
            .init(id: 1130, name: "Dbl", values: .double([])),
            .init(id: 1131, name: "Dt", values: .dateTime([])),
            .init(id: 1132, name: "Flag", values: .boolean([])),
        ])
    }

    @Test func tepCotKhopDesktopTungByte() throws {
        let table = try Self.encode()
        #expect(table.rowCount == 0)
        let rowNumber = try #require(table.columns.first)
        #expect(rowNumber.kind == .rowNumber)
        #expect(rowNumber.idf.data == (try Self.file("rownumber.idf")))
        #expect(rowNumber.idfmeta.data == (try Self.file("rownumber.idfmeta")))
        for column in table.columns.dropFirst() {
            #expect(column.idf.data == (try Self.file("data.idf")), "\(column.explicitName)")
            #expect(column.idfmeta.data == (try Self.file("data.idfmeta")), "\(column.explicitName)")
            // Desktop: không tệp từ điển, không bảng hệ thống `H$` cho cột của bảng 0 dòng.
            #expect(column.dictionary == nil)
            #expect(column.hierarchy == nil)
            #expect(column.dictionaryType == 1)
        }
        #expect(table.files.count == 12)
    }

    /// Các dòng siêu dữ liệu như Desktop ghi cho `T_Empty`: từ điển Type 1 không tệp (Size theo kiểu), thuộc tính MaterializationType 2
    /// không bảng `H$`, thống kê cột 1 trạng thái, mã 2..2, phân vùng 0 dòng một đoạn.
    @Test(.enabled(if: FileManager.default.fileExists(atPath: DesktopGolden.path.path)))
    func dongSieuDuLieuNhuDesktop() throws {
        let abf = try PBIXFile(url: DesktopGolden.path).loadDataModel().0
        var writer = try TableMetadataWriter(sqlite: try abf.contents(named: "metadata.sqlitedb"))
        let base = writer.maxID
        let table = try VertiPaqWriter.encodeTable(name: "T_Empty", tableID: base + 1, partitionID: base + 2, rowNumberID: base + 3, columns: [
            .init(id: base + 4, name: "Txt", values: .string([])),
            .init(id: base + 5, name: "Num", values: .int64([])),
            .init(id: base + 6, name: "Dbl", values: .double([])),
        ])
        let systemBefore = writer.systemFiles.count
        try writer.addTable(table)
        #expect(writer.systemFiles.count == systemBefore)
        let db = try TableMetadataDatabase(bytes: try writer.serialize())
        let t = Int64(base + 1)
        #expect(try db.int("SELECT COUNT(*) FROM [Table] WHERE Name LIKE 'H$T_Empty%'") == 0)
        #expect(try db.strings("""
            SELECT d.Type || ',' || d.BaseId || ',' || d.LastId || ',' || d.IsNullable || ',' || d.IsOperatingOn32 || ',' || d.StorageFileID || ',' || d.Size
            FROM [Column] c JOIN ColumnStorage s ON s.ID = c.ColumnStorageID JOIN DictionaryStorage d ON d.ID = s.DictionaryStorageID
            WHERE c.TableID = ? ORDER BY s.StoragePosition
            """, [.int(t)]) == ["2,-3,2,1,0,0,144", "1,2,2,0,0,0,16904", "1,2,2,0,1,0,1296", "1,2,2,0,0,0,2280"])
        #expect(try db.strings("""
            SELECT s.Statistics_DistinctStates || ',' || s.Statistics_MinDataID || ',' || s.Statistics_MaxDataID || ',' || s.Statistics_RowCount
                || ',' || s.Statistics_RLERuns || ',' || s.Statistics_OthersRLERuns
            FROM [Column] c JOIN ColumnStorage s ON s.ID = c.ColumnStorageID WHERE c.TableID = ? ORDER BY s.StoragePosition
            """, [.int(t)]) == ["1,2,2,0,0,0", "1,2,2,0,0,1", "1,2,2,0,0,1", "1,2,2,0,0,1"])
        #expect(try db.strings("""
            SELECT h.MaterializationType || ',' || h.ColumnPositionToData || ',' || h.ColumnDataToPosition || ',' || h.DistinctDataCount
                || ',' || h.SystemTableID || ',' || ifnull(h.MinValue, 'NULL') || ',' || ifnull(h.MaxValue, 'NULL')
            FROM [Column] c JOIN AttributeHierarchy a ON a.ID = c.AttributeHierarchyID
            JOIN AttributeHierarchyStorage h ON h.ID = a.AttributeHierarchyStorageID WHERE c.TableID = ?
            """, [.int(t)]) == Array(repeating: "2,-1,-1,0,0,NULL,NULL", count: 4))
        #expect(try db.strings("""
            SELECT m.Type || ',' || m.RecordCount || ',' || m.SegmentCount || ',' || m.RecordsPerSegment FROM Partition p
            JOIN PartitionStorage ps ON ps.ID = p.PartitionStorageID JOIN SegmentMapStorage m ON m.ID = ps.SegmentMapStorageID
            WHERE p.TableID = ?
            """, [.int(t)]) == ["3,0,1,0"])
    }
}

