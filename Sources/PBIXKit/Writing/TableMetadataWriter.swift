import Foundation
import SQLite3

/// Adds the metadata rows of one VertiPaq table (T3, WP5) to `metadata.sqlitedb`.
///
/// `MetadataWriter` (WP4) only adds measures. This writer adds a whole table: `Table`, `Column`,
/// `Partition` and the storage rows (`TableStorage`, `StorageFolder`, `PartitionStorage`,
/// `SegmentMapStorage`, `ColumnStorage`, `DictionaryStorage`, `ColumnPartitionStorage`,
/// `SegmentStorage`, `StorageFile`, `AttributeHierarchy`, `AttributeHierarchyStorage`).
/// Storage object IDs come from the shared counter (`DBPROPERTIES.MAXID + 1`, then up); the table,
/// partition and column IDs are chosen by the caller and must be above `MAXID`.
///
/// Works on an in-memory copy. The bytes given to `init` are not changed. `addTable` is one
/// transaction: a failed call leaves the copy as it was.
public struct TableMetadataWriter {
    /// `DBPROPERTIES.MAXID` as stored. Equals the largest ID in the database (checked in `init`).
    public private(set) var maxID: Int

    private let database: TableMetadataDatabase

    /// Files of the `H$` system tables added by `addTable`. They go into the ABF next to `EncodedTable.files`.
    public private(set) var systemFiles: [VertiPaqWriter.EncodedFile] = []

    /// Opens the database and checks it. Throws `WriteError.invalid` for empty, non-SQLite or
    /// incomplete input, and `WriteError.verificationFailed` when `MAXID` is not the largest ID.
    public init(sqlite: Data) throws {
        database = try TableMetadataDatabase(bytes: sqlite)
        try database.requireIntegrity()
        for table in ["DBPROPERTIES", "Model", "Table", "Column", "Partition", "PartitionStorage", "TableStorage",
                      "ColumnStorage", "DictionaryStorage", "ColumnPartitionStorage", "SegmentStorage",
                      "SegmentMapStorage", "StorageFile", "StorageFolder", "AttributeHierarchy",
                      "AttributeHierarchyStorage"] where !database.tableExists(table) {
            throw WriteError.invalid("metadata.sqlitedb has no \(table) table")
        }
        let stored = try database.storedMaxID()
        let actual = try database.actualMaxID()
        // MAXID is a counter: after objects are deleted it can exceed the largest ID left (Desktop does the same).
        guard stored >= actual else {
            throw WriteError.verificationFailed("DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)")
        }
        maxID = stored
    }

    /// Adds the table described by `table`. Its `tableID`, `partitionID` and column IDs must be
    /// above `maxID` and unused. Storage IDs are allocated after the largest of them.
    ///
    /// Throws `WriteError.invalid` when the table name exists, an ID is already used, or a
    /// required value is missing. A failed call leaves the database unchanged.
    ///
    /// `reusingIDs` (thay bảng đã có, T063b): ID bảng, phân vùng và cột lấy lại của bảng cũ vừa xoá nên có thể không lớn hơn `maxID`;
    /// vẫn phải chưa dùng trong `Table`, `Partition`, `Column`.
    public mutating func addTable(_ table: VertiPaqWriter.EncodedTable, queryExpression: String? = nil, lineageTag: String? = nil,
                                  reusingIDs: Bool = false) throws {
        let db = database
        let callerIDs = [table.tableID, table.partitionID] + table.columns.map(\.id)
        guard reusingIDs || callerIDs.allSatisfy({ $0 > maxID }) else {
            throw WriteError.invalid("table, partition and column IDs must be above MAXID \(maxID)")
        }
        guard Set(callerIDs).count == callerIDs.count else { throw WriteError.invalid("object IDs repeat") }
        guard try db.int("SELECT COUNT(*) FROM [Table] WHERE Name = ? COLLATE NOCASE", [.text(table.name)]) == 0 else {
            throw WriteError.invalid("a table named '\(table.name)' already exists")
        }
        for id in callerIDs {
            for name in ["Table", "Partition", "Column"] {
                guard try !db.objectIDExists(id, inTable: name) else {
                    throw WriteError.invalid("ID \(id) is already used in \(name)")
                }
            }
        }
        guard let modelID = try db.int("SELECT MIN(ID) FROM Model") else {
            throw WriteError.invalid("metadata.sqlitedb has no Model row")
        }

        var next = max(maxID, callerIDs.max() ?? maxID) + 1
        func allocate() -> Int64 {
            defer { next += 1 }
            return Int64(next)
        }

        let now = Self.fileTimeNow()
        let refreshedNever: Int64 = 31_240_512_000_000_000 // sentinel used for "never refreshed"
        let tableStorageID = allocate()
        let tableFolderID = allocate()
        let partitionStorageID = allocate()
        let partitionFolderID = allocate()
        let segmentMapID = allocate()
        let tableID = Int64(table.tableID)
        let partitionID = Int64(table.partitionID)

        let systemFilesBefore = systemFiles.count
        try db.exec("BEGIN IMMEDIATE")
        do {
            try db.run("""
                INSERT INTO StorageFolder (ID, OwnerID, OwnerType, Path) VALUES (?, ?, 18, ?)
                """, [.int(tableFolderID), .int(tableStorageID), .text(table.tableFolderPath)])
            try db.run("""
                INSERT INTO TableStorage (ID, TableID, Name, Version, Settings, RIViolationCount, StorageFolderID)
                VALUES (?, ?, ?, 0, 4353, 0, ?)
                """, [.int(tableStorageID), .int(tableID), .text("\(table.name) (\(table.tableID))"), .int(tableFolderID)])
            try db.run("""
                INSERT INTO [Table] (ID, ModelID, Name, DataCategory, Description, IsHidden, TableStorageID,
                    ModifiedTime, StructureModifiedTime, SystemFlags, ShowAsVariationsOnly, IsPrivate,
                    DefaultDetailRowsDefinitionID, AlternateSourcePrecedence, RefreshPolicyID, CalculationGroupID,
                    ExcludeFromModelRefresh, LineageTag, SourceLineageTag, SystemManaged,
                    ExcludeFromAutomaticAggregations, DirectLakeIndexingBehavior)
                VALUES (?, ?, ?, NULL, NULL, 0, ?, ?, ?, 0, 0, 0, 0, 0, 0, 0, 0, ?, NULL, 0, 0, 3)
                """, [.int(tableID), .int(modelID), .text(table.name), .int(tableStorageID), .int(now), .int(now),
                      .text(lineageTag ?? UUID().uuidString.lowercased())])

            try db.run("""
                INSERT INTO StorageFolder (ID, OwnerID, OwnerType, Path) VALUES (?, ?, 20, ?)
                """, [.int(partitionFolderID), .int(partitionStorageID), .text(table.partitionFolderPath)])
            try db.run("""
                INSERT INTO PartitionStorage (ID, PartitionID, Name, StoragePosition, SegmentMapStorageID, DataObjectId,
                    StorageFolderID, DeltaTableMetadataStorageID) VALUES (?, ?, ?, 0, ?, 0, ?, 0)
                """, [.int(partitionStorageID), .int(partitionID), .text("\(table.name) (\(table.partitionID))"),
                      .int(segmentMapID), .int(partitionFolderID)])
            try db.run("""
                INSERT INTO SegmentMapStorage (ID, PartitionStorageID, Type, RecordCount, SegmentCount, RecordsPerSegment)
                VALUES (?, ?, ?, ?, ?, ?)
                """, [.int(segmentMapID), .int(partitionStorageID), .int(table.segmentCount > 1 ? 1 : 3),
                      .int(Int64(table.rowCount)), .int(Int64(table.segmentCount)),
                      .int(Int64(table.recordsPerSegment))])
            // The partition needs a valid M query: Desktop reports "Token Literal expected" for an empty one (gate F-T3, 2026-11-15).
            try db.run("""
                INSERT INTO Partition (ID, TableID, Name, Description, DataSourceID, QueryDefinition, State, Type,
                    PartitionStorageID, Mode, DataView, ModifiedTime, RefreshedTime, SystemFlags, ErrorMessage,
                    RetainDataTillForceCalculate, RangeStart, RangeEnd, RangeGranularity, RefreshBookmark,
                    QueryGroupID, ExpressionSourceID, MAttributes, DataCoverageDefinitionID, SchemaName)
                VALUES (?, ?, ?, NULL, 0, ?, 1, 4, ?, 0, 3, ?, ?, 0, NULL, 0, 0.0, 0.0, -1, NULL, 0, 0, NULL, 0, NULL)
                """, [.int(partitionID), .int(tableID), .text(table.name), .text(queryExpression ?? Self.emptyTableQuery(table)),
                      .int(partitionStorageID), .int(now), .int(now)])

            for column in table.columns {
                try insertColumn(column, table: table, tableID: tableID, now: now, refreshedNever: refreshedNever,
                                 tableFolderID: tableFolderID, partitionFolderID: partitionFolderID,
                                 partitionStorageID: partitionStorageID, allocate: allocate)
            }

            try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(Int64(next - 1))])
            try db.exec("COMMIT")
        } catch {
            db.rollbackIfOpen()
            systemFiles.removeSubrange(systemFilesBefore...)
            throw error
        }
        maxID = next - 1
    }

    // MARK: - Cột tính toán (Phase F, T084)

    /// Thêm cột tính toán `columnName` (ID `columnID`, phải bằng `MAXID + 1`) vào bảng đã có `table`: mã hoá `values` thành một cột của
    /// phân vùng hiện có (vị trí lưu kế tiếp, cùng thư mục bảng/phân vùng), kèm bảng `H$`, rồi ghi dòng `Column` như Desktop
    /// (`Type = 2`, `Expression`, `SourceColumn` rỗng; Nhom6, `docs/phase-f-evidence/vm-f6/QUAN-SAT.md`). Chỉ bảng một phân vùng; bảng nhiều
    /// đoạn thì cột mới cắt theo `RecordsPerSegment` của bảng (T057). Trả các tệp cần thêm vào ABF (kể cả `systemFiles` mới).
    public mutating func addCalculatedColumn(table: String, columnID: Int, columnName: String, expression: String,
                                             values: VertiPaqWriter.Values) throws -> [VertiPaqWriter.EncodedFile] {
        guard columnID == maxID + 1 else { throw WriteError.invalid(lt("ID cột tính toán phải là MAXID + 1 (\(maxID + 1))", "The calculated column ID must be MAXID + 1 (\(maxID + 1))")) }
        guard try database.int("""
            SELECT COUNT(*) FROM [Column] c JOIN [Table] t ON t.ID = c.TableID
            WHERE t.Name = ? COLLATE NOCASE AND COALESCE(c.ExplicitName, c.InferredName) = ? COLLATE NOCASE
            """, [.text(table), .text(columnName)]) == 0 else {
            throw WriteError.invalid(lt("bảng «\(table)» đã có cột «\(columnName)»", "table «\(table)» already has a column «\(columnName)»"))
        }
        return try writeCalculatedColumn(table: table, columnID: columnID, columnName: columnName, expression: expression,
                                         values: values, existing: nil)
    }

    /// Ghi lại dữ liệu của cột tính toán có sẵn `columnID` (T116, sửa công thức như Desktop ở VM-F9): dòng `Column` giữ ID và thuộc tính,
    /// đổi `Expression`, kiểu, `ColumnStorageID`, `AttributeHierarchyID`, `ModifiedTime`, `RefreshedTime`; dữ liệu lưu trữ và bảng `H$` mới
    /// được cấp ID mới ở vị trí lưu `storagePosition`. Bên gọi đã xoá dữ liệu lưu trữ cũ của cột. Trả các tệp cần thêm vào ABF.
    public mutating func rewriteCalculatedColumn(table: String, columnID: Int, storagePosition: Int, expression: String,
                                                 values: VertiPaqWriter.Values) throws -> [VertiPaqWriter.EncodedFile] {
        let db = database
        guard let name = try db.strings("SELECT COALESCE(ExplicitName, InferredName) FROM [Column] WHERE ID = ? AND Type = 2",
                                        [.int(Int64(columnID))]).first else {
            throw WriteError.invalid(lt("không có cột tính toán mã \(columnID) để ghi lại", "there is no calculated column with ID \(columnID) to write back"))
        }
        guard (try db.int("SELECT COUNT(*) FROM ColumnStorage WHERE ColumnID = ?", [.int(Int64(columnID))]) ?? 0) == 0 else {
            throw WriteError.invalid(lt("cột «\(name)» còn dữ liệu lưu trữ cũ", "column «\(name)» still has old stored data"))
        }
        return try writeCalculatedColumn(table: table, columnID: columnID, columnName: name, expression: expression, values: values,
                                         existing: Int64(storagePosition))
    }

    /// `existing`: nil khi thêm cột mới (ID `MAXID + 1`), hoặc vị trí lưu của cột có sẵn đang ghi lại.
    private mutating func writeCalculatedColumn(table: String, columnID: Int, columnName: String, expression: String,
                                                values: VertiPaqWriter.Values, existing: Int64?) throws -> [VertiPaqWriter.EncodedFile] {
        let db = database
        guard let tableID = try db.int("SELECT ID FROM [Table] WHERE Name = ? COLLATE NOCASE", [.text(table)]) else {
            throw WriteError.invalid(lt("không có bảng «\(table)» để ghi cột tính toán", "there is no table «\(table)» to write the calculated column to"))
        }
        let partitions = try db.strings("SELECT ID FROM Partition WHERE TableID = ?", [.int(tableID)])
        guard partitions.count == 1, let partitionID = Int64(partitions[0]),
              let partitionStorageID = try db.int("SELECT PartitionStorageID FROM Partition WHERE ID = ?", [.int(partitionID)]),
              let tableStorageID = try db.int("SELECT TableStorageID FROM [Table] WHERE ID = ?", [.int(tableID)]),
              let tableStorageName = try db.strings("SELECT Name FROM TableStorage WHERE ID = ?", [.int(tableStorageID)]).first,
              let tableFolderID = try db.int("SELECT ID FROM StorageFolder WHERE OwnerType = 18 AND OwnerID = ?", [.int(tableStorageID)]),
              let tableFolder = try db.strings("SELECT Path FROM StorageFolder WHERE ID = ?", [.int(tableFolderID)]).first,
              let partitionFolderID = try db.int("SELECT ID FROM StorageFolder WHERE OwnerType = 20 AND OwnerID = ?", [.int(partitionStorageID)]),
              let partitionFolder = try db.strings("SELECT Path FROM StorageFolder WHERE ID = ?", [.int(partitionFolderID)]).first,
              let segmentMapID = try db.int("SELECT SegmentMapStorageID FROM PartitionStorage WHERE ID = ?", [.int(partitionStorageID)]),
              let segments = try db.int("SELECT SegmentCount FROM SegmentMapStorage WHERE ID = ?", [.int(segmentMapID)]),
              let records = try db.int("SELECT RecordCount FROM SegmentMapStorage WHERE ID = ?", [.int(segmentMapID)]) else {
            throw WriteError.invalid(lt("Chưa lưu được cột tính toán của bảng «\(table)»: bảng có nhiều phân vùng hoặc thiếu dữ liệu lưu trữ", "Can't save the calculated column of table «\(table)» yet: the table has several partitions or no stored data"))
        }
        // Bảng nhiều đoạn (T057, T068): cắt đúng số đoạn và `RecordsPerSegment` của bảng có sẵn (kể cả bảng do Desktop ghi).
        let perSegment = try segments > 1 ? (db.int("SELECT RecordsPerSegment FROM SegmentMapStorage WHERE ID = ?", [.int(segmentMapID)]) ?? records) : records
        guard Int64(values.count) == records else {
            throw WriteError.invalid(lt("cột tính toán «\(columnName)» có \(values.count) dòng, bảng «\(table)» có \(records)", "calculated column «\(columnName)» has \(values.count) rows but table «\(table)» has \(records)"))
        }
        let targetSegments: [Int]
        if segments <= 1 {
            targetSegments = [Int(records)]
        } else {
            let full = Int(segments - 1), last = Int(records) - full * Int(perSegment)
            guard perSegment > 0, last > 0, last <= Int(perSegment) else {
                throw WriteError.invalid(lt("Chưa lưu được cột tính toán của bảng «\(table)»: bố cục đoạn dữ liệu không đều (\(segments) đoạn, \(perSegment) dòng/đoạn, tổng \(records))", "Couldn't save the calculated column of table «\(table)»: uneven data segment layout (\(segments) segments, \(perSegment) rows/segment, \(records) total)"))
            }
            targetSegments = Array(repeating: Int(perSegment), count: full) + [last]
        }
        let position = try existing ?? ((db.int("""
            SELECT MAX(cs.StoragePosition) FROM ColumnStorage cs JOIN [Column] c ON c.ColumnStorageID = cs.ID WHERE c.TableID = ?
            """, [.int(tableID)]) ?? 0) + 1)

        // Tên bảng trong tên tệp như Desktop (`TableStorage.Name` bỏ đuôi " (ID)").
        let suffix = " (\(tableID))"
        let storageBase = tableStorageName.hasSuffix(suffix) ? String(tableStorageName.dropLast(suffix.count)) : tableStorageName
        let encodedTable = try VertiPaqWriter.encodeTable(name: storageBase, tableID: Int(tableID), partitionID: Int(partitionID),
                                                          rowNumberID: columnID + 1_000_000, columns: [.init(id: columnID, name: columnName, values: values)],
                                                          segmentSize: max(1, Int(perSegment)), segmentRecords: targetSegments)
        guard encodedTable.segmentCount == Int(segments) else {
            throw WriteError.invalid(lt("cột tính toán «\(columnName)» cắt ra \(encodedTable.segmentCount) đoạn, bảng «\(table)» có \(segments)", "calculated column «\(columnName)» splits into \(encodedTable.segmentCount) segments but table «\(table)» has \(segments)"))
        }
        let raw = encodedTable.columns[1]
        func moved(_ file: VertiPaqWriter.EncodedFile, to folder: String) -> VertiPaqWriter.EncodedFile {
            VertiPaqWriter.EncodedFile(path: folder + "\\" + file.fileName, fileName: file.fileName, folder: file.folder, data: file.data)
        }
        let column = VertiPaqWriter.EncodedColumn(
            kind: .data, id: raw.id, explicitName: raw.explicitName, storageName: raw.storageName, dataType: raw.dataType,
            storagePosition: Int(position), operatesOn32: raw.operatesOn32, dictionary: raw.dictionary.map { moved($0, to: tableFolder) },
            dictionaryCount: raw.dictionaryCount, dictionaryByteCount: raw.dictionaryByteCount,
            idf: moved(raw.idf, to: partitionFolder), idfmeta: moved(raw.idfmeta, to: partitionFolder),
            rowCount: raw.rowCount, distinctCount: raw.distinctCount, minDataID: raw.minDataID, maxDataID: raw.maxDataID,
            originalMinDataID: raw.originalMinDataID, hasNulls: raw.hasNulls, bitWidth: raw.bitWidth,
            rleRuns: raw.rleRuns, bitPackedRuns: raw.bitPackedRuns, minValueText: raw.minValueText, maxValueText: raw.maxValueText, stringValueMaxLength: raw.stringValueMaxLength,
            hierarchy: raw.hierarchy)

        var next = existing == nil ? columnID + 1 : maxID + 1
        func allocate() -> Int64 {
            defer { next += 1 }
            return Int64(next)
        }
        let now = Self.fileTimeNow()
        let systemFilesBefore = systemFiles.count
        try db.exec("BEGIN IMMEDIATE")
        do {
            try insertColumn(column, table: encodedTable, tableID: tableID, now: now, refreshedNever: 31_240_512_000_000_000,
                             tableFolderID: tableFolderID, partitionFolderID: partitionFolderID,
                             partitionStorageID: partitionStorageID, existingRow: existing != nil, allocate: allocate)
            if existing == nil {
                try db.run("""
                    UPDATE [Column] SET Type = 2, Expression = ?, SourceColumn = NULL, InferredDataType = ExplicitDataType, ExpressionContext = 1
                    WHERE ID = ?
                    """, [.text(expression), .int(Int64(columnID))])
            } else {
                try db.run("UPDATE [Column] SET Expression = ?, InferredDataType = ExplicitDataType WHERE ID = ?",
                           [.text(expression), .int(Int64(columnID))])
                try db.run("UPDATE [Table] SET StructureModifiedTime = ? WHERE ID = ?", [.int(now), .int(tableID)])
            }
            try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(Int64(next - 1))])
            try db.exec("COMMIT")
        } catch {
            db.rollbackIfOpen()
            systemFiles.removeSubrange(systemFilesBefore...)
            throw error
        }
        maxID = next - 1
        return (column.dictionary.map { [$0] } ?? []) + [column.idf, column.idfmeta] + systemFiles[systemFilesBefore...]
    }

    /// Đổi bảng vừa thêm (`addTable`) thành bảng tính toán như Desktop (w8.3): `SystemFlags = 2`, phân vùng `Type = 2` với biểu thức DAX,
    /// cột dữ liệu thành cột của bảng tính toán (`Type = 4`, tên ở `InferredName`, `SourceColumn = [tên]`, kiểu tự động).
    /// `sources`: tên cột → `SourceColumn` như Desktop (`Bảng[Cột]` thì `ColumnOriginID` là ID cột nguồn, VM-F9b); cột không có ở đây
    /// ghi `[tên]`.
    public mutating func markCalculatedTable(_ table: String, expression: String, sources: [String: String] = [:]) throws {
        let db = database
        guard let tableID = try db.int("SELECT ID FROM [Table] WHERE Name = ? COLLATE NOCASE", [.text(table)]) else {
            throw WriteError.invalid(lt("không có bảng «\(table)»", "there is no table «\(table)»"))
        }
        try db.exec("BEGIN IMMEDIATE")
        do {
            try db.run("UPDATE [Table] SET SystemFlags = 2 WHERE ID = ?", [.int(tableID)])
            try db.run("UPDATE Partition SET Type = 2, QueryDefinition = ? WHERE TableID = ?", [.text(expression), .int(tableID)])
            try db.run("""
                UPDATE [Column] SET Type = 4, InferredName = ExplicitName, ExplicitName = NULL, SourceColumn = '[' || ExplicitName || ']',
                    InferredDataType = ExplicitDataType, ExplicitDataType = 1
                WHERE TableID = ? AND Type = 1
                """, [.int(tableID)])
            for (column, source) in sources {
                var origin: Int64 = 0
                if !source.hasPrefix("["), let open = source.lastIndex(of: "["), source.hasSuffix("]") {
                    var owner = String(source[..<open])
                    if owner.hasPrefix("'") && owner.hasSuffix("'") && owner.count >= 2 { owner = String(owner.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'") }
                    let name = String(source[source.index(after: open)..<source.index(before: source.endIndex)])
                    origin = try db.int("""
                        SELECT c.ID FROM [Column] c JOIN [Table] t ON t.ID = c.TableID
                        WHERE t.Name = ? COLLATE NOCASE AND COALESCE(c.ExplicitName, c.InferredName) = ? COLLATE NOCASE AND c.TableID <> ?
                        """, [.text(owner), .text(name), .int(tableID)]) ?? 0
                }
                try db.run("UPDATE [Column] SET SourceColumn = ?, ColumnOriginID = ? WHERE TableID = ? AND InferredName = ? AND Type = 4",
                           [.text(source), .int(origin), .int(tableID), .text(column)])
            }
            try db.exec("COMMIT")
        } catch {
            db.rollbackIfOpen()
            throw error
        }
    }

    /// Đổi bảng vừa thêm (`addTable`, hai cột: `columnName` chứa tên mục, `Ordinal`) thành nhóm tính toán như Desktop 2.160
    /// (specs/025, hợp đồng T3, golden `calcgroup-steps/*.pbix`): phân vùng `Type = 7` không truy vấn; cột tên `SourceColumn = 'Name'`
    /// sắp theo `Ordinal`; `Ordinal` cộng gộp, định dạng `0`; cả hai không ẩn, chú thích `SummarizationSetBy = Automatic`; một dòng
    /// `CalculationGroup`, mỗi mục một dòng `CalculationItem` (`Ordinal` theo thứ tự `items`), chuỗi định dạng động một dòng
    /// `FormatStringDefinition` (`ObjectType = 47`). Dòng nhóm cũ của bảng (nếu có) được bỏ trước.
    /// `reusing`: ID của nhóm cũ (sửa nhóm) để giữ như Desktop: `groupID` và ID mục theo tên (không phân biệt hoa thường).
    public mutating func markCalculationGroup(_ table: String, columnName: String, precedence: Int,
                                              items: [ModelMetadata.CalculationItemDefinition],
                                              reusing: (groupID: Int64, itemIDs: [String: Int64])? = nil) throws {
        let db = database
        for name in ["CalculationGroup", "CalculationItem", "FormatStringDefinition", "Annotation"] where !db.tableExists(name) {
            throw WriteError.invalid(lt("file không có bảng \(name), chưa lưu được nhóm tính toán", "the file has no \(name) table, so calculation groups can't be saved"))
        }
        guard let tableID = try db.int("SELECT ID FROM [Table] WHERE Name = ? COLLATE NOCASE", [.text(table)]) else {
            throw WriteError.invalid(lt("không có bảng «\(table)»", "there is no table «\(table)»"))
        }
        func columnID(_ name: String) throws -> Int64 {
            guard let id = try db.int("SELECT ID FROM [Column] WHERE TableID = ? AND Type = 1 AND ExplicitName = ? COLLATE NOCASE",
                                      [.int(tableID), .text(name)]) else {
                throw WriteError.invalid(lt("bảng «\(table)» không có cột «\(name)»", "table «\(table)» has no column «\(name)»"))
            }
            return id
        }
        let nameID = try columnID(columnName), ordinalID = try columnID("Ordinal")
        let now = Self.fileTimeNow()
        var next = Int64(maxID) + 1
        func allocate() -> Int64 { defer { next += 1 }; return next }
        try db.exec("BEGIN IMMEDIATE")
        do {
            try Self.clearCalculationGroup(db, tableID: tableID)
            try db.run("UPDATE Partition SET Type = 7, QueryDefinition = NULL, DataSourceID = 0, Mode = 0, DataView = 3 WHERE TableID = ?",
                       [.int(tableID)])
            try db.run("UPDATE [Column] SET SourceColumn = 'Name', SummarizeBy = 2, SortByColumnID = ?, IsHidden = 0, FormatString = NULL WHERE ID = ?",
                       [.int(ordinalID), .int(nameID)])
            try db.run("UPDATE [Column] SET SourceColumn = 'Ordinal', SummarizeBy = 3, SortByColumnID = 0, IsHidden = 0, FormatString = '0' WHERE ID = ?",
                       [.int(ordinalID)])
            for id in [nameID, ordinalID] {
                try db.run("DELETE FROM Annotation WHERE ObjectID = ? AND ObjectType = 4 AND Name = 'SummarizationSetBy'", [.int(id)])
                try db.run("INSERT INTO Annotation (ID, ObjectID, ObjectType, Name, Value, ModifiedTime) VALUES (?, ?, 4, 'SummarizationSetBy', 'Automatic', ?)",
                           [.int(allocate()), .int(id), .int(now)])
            }
            let groupID = reusing?.groupID ?? allocate()
            try db.run("INSERT INTO CalculationGroup (ID, TableID, Description, ModifiedTime, Precedence) VALUES (?, ?, NULL, ?, ?)",
                       [.int(groupID), .int(tableID), .int(now), .int(Int64(precedence))])
            try db.run("UPDATE [Table] SET CalculationGroupID = ? WHERE ID = ?", [.int(groupID), .int(tableID)])
            for (ordinal, item) in items.enumerated() {
                let itemID = reusing?.itemIDs[item.name.lowercased()] ?? allocate()
                let formatID = item.formatStringExpression == nil ? 0 : allocate()
                try db.run("""
                    INSERT INTO CalculationItem (ID, CalculationGroupID, FormatStringDefinitionID, Name, Description, ModifiedTime, State,
                        ErrorMessage, Expression, Ordinal)
                    VALUES (?, ?, ?, ?, NULL, ?, 1, NULL, ?, ?)
                    """, [.int(itemID), .int(groupID), .int(formatID), .text(item.name), .int(now), .text(item.expression), .int(Int64(ordinal))])
                if let format = item.formatStringExpression {
                    try db.run("""
                        INSERT INTO FormatStringDefinition (ID, ObjectID, ObjectType, Expression, ModifiedTime, State, ErrorMessage)
                        VALUES (?, ?, 47, ?, ?, 1, NULL)
                        """, [.int(formatID), .int(itemID), .text(format), .int(now)])
                }
            }
            try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(next - 1)])
            try db.exec("COMMIT")
        } catch {
            db.rollbackIfOpen()
            throw error
        }
        maxID = Int(next - 1)
    }

    /// Bỏ dòng `CalculationGroup`, `CalculationItem` và `FormatStringDefinition` của bảng; `Table.CalculationGroupID` về 0.
    static func clearCalculationGroup(_ db: TableMetadataDatabase, tableID: Int64) throws {
        guard db.tableExists("CalculationGroup"), db.tableExists("CalculationItem") else { return }
        let groups = "SELECT ID FROM CalculationGroup WHERE TableID = \(tableID)"
        if db.tableExists("FormatStringDefinition") {
            try db.run("DELETE FROM FormatStringDefinition WHERE ObjectType = 47 AND ObjectID IN (SELECT ID FROM CalculationItem WHERE CalculationGroupID IN (\(groups)))")
        }
        try db.run("DELETE FROM CalculationItem WHERE CalculationGroupID IN (\(groups))")
        try db.run("DELETE FROM CalculationGroup WHERE TableID = ?", [.int(tableID)])
        try db.run("UPDATE [Table] SET CalculationGroupID = 0 WHERE ID = ?", [.int(tableID)])
    }

    /// The edited database as a `metadata.sqlitedb` file.
    public func serialize() throws -> Data {
        try database.serialize()
    }

    // MARK: - Column rows

    private mutating func insertColumn(_ column: VertiPaqWriter.EncodedColumn, table: VertiPaqWriter.EncodedTable,
                              tableID: Int64, now: Int64, refreshedNever: Int64, tableFolderID: Int64,
                              partitionFolderID: Int64, partitionStorageID: Int64, existingRow: Bool = false,
                              allocate: () -> Int64) throws {
        let db = database
        let columnStorageID = allocate()
        let dictionaryStorageID = allocate()
        let attributeID = allocate()
        let attributeStorageID = allocate()
        let columnPartitionID = allocate()
        let segmentStorageID = allocate()
        let idfFileID = allocate()
        let idfmetaFileID = allocate()
        let dictionaryFileID: Int64? = column.dictionary == nil ? nil : allocate()
        let isRowNumber = column.kind == .rowNumber
        let columnID = Int64(column.id)
        let dataType = Int64(column.dataType.rawValue)
        let systemTableID: Int64? = column.hierarchy == nil ? nil : allocate()
        // Bảng 0 dòng (T066, golden Desktop `T_Empty`): một trạng thái (NULL), từ điển không tệp và không nullable, thuộc tính chưa
        // vật chất hoá (MaterializationType 2, không bảng `H$`).
        let empty = table.rowCount == 0

        let dbType: Int64 = isRowNumber ? 20 : (column.dataType == .string ? 130 : (column.dataType == .double ? 5 : (column.dataType == .dateTime ? 7 : (column.dataType == .boolean ? 11 : (column.dataType == .decimal ? 6 : 20)))))
        try db.run("""
            INSERT INTO ColumnStorage (ID, ColumnID, Name, StoragePosition, DictionaryStorageID, Settings, ColumnFlags,
                Collation, OrderByColumn, Locale, BinaryCharacters, Statistics_DistinctStates, Statistics_MinDataID,
                Statistics_MaxDataID, Statistics_OriginalMinSegmentDataID, Statistics_RLESortOrder, Statistics_RowCount,
                Statistics_HasNulls, Statistics_RLERuns, Statistics_OthersRLERuns, Statistics_Usage, Statistics_DBType,
                Statistics_XMType, Statistics_CompressionType, Statistics_CompressionParam, Statistics_EncodingHint,
                IsDeltaPartitionColumn, DeltaColumnMappingPhysicalName, DeltaColumnMappingId, FramedSourceColumn,
                DeltaColumnPrimitiveType, DeltaTableColumnStorageID, StringIndexStorageID, ColumnIndexStorageID\(db.fullTextColumn))
            VALUES (?, ?, ?, ?, ?, 1, ?, NULL, NULL, 1033, 0, ?, ?, ?, ?, -1, ?, ?, ?, ?, 3, ?, ?, 0, 0, ?,
                0, NULL, -1, NULL, 0, 0, 0, 0\(db.fullTextValue("NULL")))
            """, [
                .int(columnStorageID), .int(columnID), .text(column.storageName), .int(Int64(column.storagePosition)),
                .int(dictionaryStorageID), .int(isRowNumber ? 31 : 8),
                .int(empty ? 1 : Int64(column.distinctCount)), .int(Int64(column.minDataID)), .int(Int64(column.maxDataID)),
                .int(Int64(VertiPaqWriter.nullDataID)), .int(Int64(column.rowCount)),
                .int(column.hasNulls ? 1 : 0), .int(isRowNumber ? 0 : Int64(column.rleRuns)), .int(isRowNumber ? 0 : Int64(column.bitPackedRuns)), .int(dbType),
                .int(column.dataType == .string ? 2 : (column.dataType == .double || column.dataType == .dateTime ? 1 : 0)), .int(isRowNumber ? 1 : 0),
            ])

        try db.run("""
            INSERT INTO DictionaryStorage (ID, ColumnStorageID, Type, DataType, DataVersion, BaseId, Magnitude, LastId,
                IsNullable, IsUnique, IsOperatingOn32, DictionaryFlags, StorageFileID, Size)
            VALUES (?, ?, ?, ?, 0, ?, ?, ?, ?, 0, ?, ?, ?, ?)
            """, [
                .int(dictionaryStorageID), .int(columnStorageID), .int(Int64(column.dictionaryType)),
                // Desktop: the dictionary of a date column holds doubles, so its DataType is 8 (Marketing `Ngày`).
                .int(column.dataType == .dateTime ? 8 : (column.dataType == .boolean || column.dataType == .decimal ? 6 : dataType)),
                .int(Int64(column.dictionaryBaseID)), .double(column.magnitude),
                // Value-encoded columns have no dictionary file: Desktop writes LastId 2 and Size 144 for all of them.
                .int(isRowNumber ? 2 : Int64(column.maxDataID)),
                .int(isRowNumber ? 1 : (column.dataType == .string || empty ? (column.hasNulls ? 1 : 0) : 1)), .int(column.operatesOn32 ? 1 : 0),
                .int(column.dataType == .string ? 3 : 0),
                .int(dictionaryFileID ?? 0), .int(isRowNumber ? 144 : Int64(column.dictionaryByteCount)),
            ])
        if let dictionary = column.dictionary, let dictionaryFileID {
            try insertStorageFile(id: dictionaryFileID, owner: dictionaryStorageID, ownerType: 22,
                                  folder: tableFolderID, fileName: dictionary.fileName)
        }

        try db.run("""
            INSERT INTO AttributeHierarchy (ID, ColumnID, State, AttributeHierarchyStorageID, ModifiedTime, RefreshedTime)
            VALUES (?, ?, 1, ?, ?, ?)
            """, [.int(attributeID), .int(columnID), .int(attributeStorageID), .int(now), .int(now)])
        let materialization: Int64 = empty ? 2 : (isRowNumber ? 3 : 0)
        let positionToData: Int64 = isRowNumber || empty ? -1 : 0
        let dataToPosition: Int64 = isRowNumber || empty ? -1 : 1
        let maxLength = Int64(column.stringValueMaxLength)
        try db.run("""
            INSERT INTO AttributeHierarchyStorage (ID, AttributeHierarchyID, SortOrder, OptimizationLevel,
                MaterializationType, ColumnPositionToData, ColumnDataToPosition, DistinctDataCount, DataVersion,
                StorageFileID, SystemTableID, HasStatistics, MinValue, MaxValue, StringValueMaxLength)
            VALUES (?, ?, 0, 0, ?, ?, ?, ?, 1, 0, ?, 1, ?, ?, ?)
            """, [
                .int(attributeStorageID), .int(attributeID), .int(materialization), .int(positionToData),
                .int(dataToPosition), .int(empty ? 0 : Int64(column.hierarchy?.cardinality ?? column.distinctCount)),
                .int(systemTableID ?? 0),
                Self.optionalText(empty ? nil : column.minValueText), Self.optionalText(empty ? nil : column.maxValueText), .int(maxLength),
            ])

        try db.run("""
            INSERT INTO ColumnPartitionStorage (ID, ColumnStorageID, PartitionStorageID, DataVersion, State,
                SegmentStorageID, StorageFileID) VALUES (?, ?, ?, 0, 1, ?, ?)
            """, [.int(columnPartitionID), .int(columnStorageID), .int(partitionStorageID),
                  .int(segmentStorageID), .int(idfFileID)])
        try db.run("""
            INSERT INTO SegmentStorage (ID, ColumnPartitionStorageID, SegmentCount, StorageFileID)
            VALUES (?, ?, ?, ?)
            """, [.int(segmentStorageID), .int(columnPartitionID), .int(Int64(table.segmentCount)), .int(idfmetaFileID)])
        try insertStorageFile(id: idfFileID, owner: columnPartitionID, ownerType: 23, folder: partitionFolderID,
                              fileName: column.idf.fileName)
        try insertStorageFile(id: idfmetaFileID, owner: segmentStorageID, ownerType: 24, folder: partitionFolderID,
                              fileName: column.idfmeta.fileName)

        if let hierarchy = column.hierarchy, let systemTableID {
            try insertHierarchyTable(hierarchy, id: systemTableID, tableName: table.name, tableID: table.tableID,
                                     column: column, now: now, refreshedNever: refreshedNever, allocate: allocate)
        }

        // The Column row last, so it can refer to the storage IDs above.
        let isData = !isRowNumber
        if existingRow {
            // Cột tính toán có sẵn (T116): giữ dòng và thuộc tính; kiểu đổi thì định dạng và tổng hợp về mặc định của kiểu mới.
            let oldType = try db.int("SELECT ExplicitDataType FROM [Column] WHERE ID = ?", [.int(columnID)])
            try db.run("""
                UPDATE [Column] SET ExplicitDataType = ?, ColumnStorageID = ?, AttributeHierarchyID = ?, ModifiedTime = ?, RefreshedTime = ?,
                    ErrorMessage = NULL WHERE ID = ?
                """, [.int(dataType), .int(columnStorageID), .int(attributeID), .int(now), .int(now), .int(columnID)])
            if oldType != dataType {
                try db.run("UPDATE [Column] SET FormatString = ?, SummarizeBy = ? WHERE ID = ?",
                           [Self.optionalText(Self.formatString(column.dataType)),
                            .int(Self.summarizeBy(column.dataType, name: column.explicitName, isRowNumber: false)), .int(columnID)])
            }
            return
        }
        try db.run("""
            INSERT INTO [Column] (ID, TableID, ExplicitName, InferredName, ExplicitDataType, InferredDataType,
                DataCategory, Description, IsHidden, State, IsUnique, IsKey, IsNullable, Alignment,
                TableDetailPosition, IsDefaultLabel, IsDefaultImage, SummarizeBy, ColumnStorageID, Type, SourceColumn,
                ColumnOriginID, Expression, FormatString, IsAvailableInMDX, SortByColumnID, AttributeHierarchyID,
                ModifiedTime, StructureModifiedTime, RefreshedTime, SystemFlags, KeepUniqueRows, DisplayOrdinal,
                ErrorMessage, SourceProviderType, DisplayFolder, EncodingHint, RelatedColumnDetailsID, AlternateOfID,
                LineageTag, SourceLineageTag, ExpressionContext, StringIndexingBehavior, FullTextIndexingBehavior)
            VALUES (?, ?, ?, NULL, ?, 19, NULL, NULL, ?, 1, ?, ?, ?, 1, -1, 0, 0, ?, ?, ?, ?, 0, NULL, ?, 1, 0, ?,
                ?, ?, ?, 0, 0, 0, NULL, NULL, NULL, 0, 0, 0, ?, NULL, 1, 1, 0)
            """, [
                .int(columnID), .int(tableID), .text(column.explicitName), .int(dataType),
                .int(isRowNumber ? 1 : 0), .int(isRowNumber ? 1 : 0), .int(isRowNumber ? 1 : 0),
                .int(isRowNumber ? 0 : 1),
                .int(Self.summarizeBy(column.dataType, name: column.explicitName, isRowNumber: isRowNumber)),
                .int(columnStorageID), .int(isRowNumber ? 3 : 1), Self.optionalText(isData ? column.explicitName : nil),
                Self.optionalText(isData ? Self.formatString(column.dataType) : nil),
                .int(attributeID), .int(now), .int(now), .int(refreshedNever),
                .text(UUID().uuidString.lowercased()),
            ])
    }

    /// The `H$<table> (<id>)$<column> (<id>)` system table of one dictionary column, with the rows Desktop writes for it
    /// (`f1probe.pbix`, 2026-11-15): Table (hidden, SystemFlags 1), TableStorage, Partition (Type 3, Mode 2), two columns
    /// `POS_TO_ID` and `ID_TO_POS`, and for each column a ColumnStorage, DictionaryStorage, ColumnPartitionStorage,
    /// SegmentStorage (two segments) and the `.idf` and `.idfmeta` files.
    private mutating func insertHierarchyTable(_ hierarchy: VertiPaqWriter.EncodedHierarchy, id tableID: Int64, tableName: String,
                                      tableID parentTableID: Int, column: VertiPaqWriter.EncodedColumn, now: Int64,
                                      refreshedNever: Int64, allocate: () -> Int64) throws {
        let db = database
        let name = "H$\(tableName) (\(parentTableID))$\(column.explicitName) (\(column.id))"
        let tableStorageID = allocate(), tableFolderID = allocate()
        let partitionID = allocate(), partitionStorageID = allocate(), partitionFolderID = allocate(), segmentMapID = allocate()
        let tableFolder = "\(name)$(\(tableID)).tbl"
        let partitionFolder = "\(tableFolder)\\\(partitionID).prt"

        try db.run("INSERT INTO StorageFolder (ID, OwnerID, OwnerType, Path) VALUES (?, ?, 18, ?)",
                   [.int(tableFolderID), .int(tableStorageID), .text(tableFolder)])
        try db.run("""
            INSERT INTO TableStorage (ID, TableID, Name, Version, Settings, RIViolationCount, StorageFolderID)
            VALUES (?, ?, ?, 1, 4, 0, ?)
            """, [.int(tableStorageID), .int(tableID), .text(name), .int(tableFolderID)])
        try db.run("""
            INSERT INTO [Table] (ID, ModelID, Name, DataCategory, Description, IsHidden, TableStorageID,
                ModifiedTime, StructureModifiedTime, SystemFlags, ShowAsVariationsOnly, IsPrivate,
                DefaultDetailRowsDefinitionID, AlternateSourcePrecedence, RefreshPolicyID, CalculationGroupID,
                ExcludeFromModelRefresh, LineageTag, SourceLineageTag, SystemManaged,
                ExcludeFromAutomaticAggregations, DirectLakeIndexingBehavior)
            VALUES (?, 0, ?, NULL, NULL, 1, ?, ?, ?, 1, 0, 0, 0, 0, 0, 0, 0, NULL, NULL, 0, 0, 3)
            """, [.int(tableID), .text(name), .int(tableStorageID), .int(now), .int(now)])
        try db.run("INSERT INTO StorageFolder (ID, OwnerID, OwnerType, Path) VALUES (?, ?, 20, ?)",
                   [.int(partitionFolderID), .int(partitionStorageID), .text(partitionFolder)])
        try db.run("""
            INSERT INTO PartitionStorage (ID, PartitionID, Name, StoragePosition, SegmentMapStorageID, DataObjectId,
                StorageFolderID, DeltaTableMetadataStorageID) VALUES (?, ?, ?, 0, ?, 0, ?, 0)
            """, [.int(partitionStorageID), .int(partitionID), .text(name), .int(segmentMapID), .int(partitionFolderID)])
        try db.run("""
            INSERT INTO SegmentMapStorage (ID, PartitionStorageID, Type, RecordCount, SegmentCount, RecordsPerSegment)
            VALUES (?, ?, 2, ?, ?, ?)
            """, [.int(segmentMapID), .int(partitionStorageID), .int(Int64(hierarchy.recordCount)), .int(Int64(hierarchy.segmentCount)),
                  .int(Int64(hierarchy.cardinality))])
        try db.run("""
            INSERT INTO Partition (ID, TableID, Name, Description, DataSourceID, QueryDefinition, State, Type,
                PartitionStorageID, Mode, DataView, ModifiedTime, RefreshedTime, SystemFlags, ErrorMessage,
                RetainDataTillForceCalculate, RangeStart, RangeEnd, RangeGranularity, RefreshBookmark,
                QueryGroupID, ExpressionSourceID, MAttributes, DataCoverageDefinitionID, SchemaName)
            VALUES (?, ?, ?, NULL, 0, NULL, 1, 3, ?, 2, 3, ?, ?, 1, NULL, 0, 0.0, 0.0, -1, NULL, 0, 0, NULL, 0, NULL)
            """, [.int(partitionID), .int(tableID), .text(name), .int(partitionStorageID), .int(now), .int(refreshedNever)])

        let columns: [(String, Int64, Int64, VertiPaqWriter.Hierarchy.Blob)] = [
            ("POS_TO_ID", 0, 7, hierarchy.positionToID), ("ID_TO_POS", 1, 5, hierarchy.idToPosition)]
        for (columnName, position, settings, blob) in columns {
            let columnID = allocate(), columnStorageID = allocate(), dictionaryID = allocate()
            let columnPartitionID = allocate(), segmentStorageID = allocate(), idfFileID = allocate(), idfmetaFileID = allocate()
            try db.run("""
                INSERT INTO ColumnStorage (ID, ColumnID, Name, StoragePosition, DictionaryStorageID, Settings, ColumnFlags,
                    Collation, OrderByColumn, Locale, BinaryCharacters, Statistics_DistinctStates, Statistics_MinDataID,
                    Statistics_MaxDataID, Statistics_OriginalMinSegmentDataID, Statistics_RLESortOrder, Statistics_RowCount,
                    Statistics_HasNulls, Statistics_RLERuns, Statistics_OthersRLERuns, Statistics_Usage, Statistics_DBType,
                    Statistics_XMType, Statistics_CompressionType, Statistics_CompressionParam, Statistics_EncodingHint,
                    IsDeltaPartitionColumn, DeltaColumnMappingPhysicalName, DeltaColumnMappingId, FramedSourceColumn,
                    DeltaColumnPrimitiveType, DeltaTableColumnStorageID, StringIndexStorageID, ColumnIndexStorageID\(db.fullTextColumn))
                VALUES (?, ?, ?, ?, ?, ?, 0, NULL, NULL, 0, 0, 1, 2, 2, 2, -1, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0,
                    0, NULL, -1, NULL, 0, 0, 0, 0\(db.fullTextValue("0")))
                """, [.int(columnStorageID), .int(columnID), .text(columnName), .int(position), .int(dictionaryID), .int(settings)])
            try db.run("""
                INSERT INTO DictionaryStorage (ID, ColumnStorageID, Type, DataType, DataVersion, BaseId, Magnitude, LastId,
                    IsNullable, IsUnique, IsOperatingOn32, DictionaryFlags, StorageFileID, Size)
                VALUES (?, ?, 0, 19, 0, 0, 0.0, 0, 0, 0, 0, 0, 0, 0)
                """, [.int(dictionaryID), .int(columnStorageID)])
            try db.run("""
                INSERT INTO ColumnPartitionStorage (ID, ColumnStorageID, PartitionStorageID, DataVersion, State,
                    SegmentStorageID, StorageFileID) VALUES (?, ?, ?, 0, 3, ?, ?)
                """, [.int(columnPartitionID), .int(columnStorageID), .int(partitionStorageID), .int(segmentStorageID), .int(idfFileID)])
            try db.run("""
                INSERT INTO SegmentStorage (ID, ColumnPartitionStorageID, SegmentCount, StorageFileID)
                VALUES (?, ?, ?, ?)
                """, [.int(segmentStorageID), .int(columnPartitionID), .int(Int64(hierarchy.segmentCount)), .int(idfmetaFileID)])
            let idfName = "0.\(name).\(columnName).0.idf", metaName = idfName + "meta"
            try insertStorageFile(id: idfFileID, owner: columnPartitionID, ownerType: 23, folder: partitionFolderID, fileName: idfName)
            try insertStorageFile(id: idfmetaFileID, owner: segmentStorageID, ownerType: 24, folder: partitionFolderID, fileName: metaName)
            systemFiles.append(VertiPaqWriter.EncodedFile(path: partitionFolder + "\\" + idfName, fileName: idfName, folder: .partition, data: blob.idf))
            systemFiles.append(VertiPaqWriter.EncodedFile(path: partitionFolder + "\\" + metaName, fileName: metaName, folder: .partition, data: blob.idfmeta))
            try db.run("""
                INSERT INTO [Column] (ID, TableID, ExplicitName, InferredName, ExplicitDataType, InferredDataType,
                    DataCategory, Description, IsHidden, State, IsUnique, IsKey, IsNullable, Alignment,
                    TableDetailPosition, IsDefaultLabel, IsDefaultImage, SummarizeBy, ColumnStorageID, Type, SourceColumn,
                    ColumnOriginID, Expression, FormatString, IsAvailableInMDX, SortByColumnID, AttributeHierarchyID,
                    ModifiedTime, StructureModifiedTime, RefreshedTime, SystemFlags, KeepUniqueRows, DisplayOrdinal,
                    ErrorMessage, SourceProviderType, DisplayFolder, EncodingHint, RelatedColumnDetailsID, AlternateOfID,
                    LineageTag, SourceLineageTag, ExpressionContext, StringIndexingBehavior, FullTextIndexingBehavior)
                VALUES (?, ?, ?, NULL, 6, 19, NULL, NULL, 0, 1, 0, 0, 1, 1, -1, 0, 0, 1, ?, 1, NULL, 0, NULL, NULL, 1, 0, 0,
                    ?, ?, ?, 1, 0, 0, NULL, NULL, NULL, 0, 0, 0, NULL, NULL, 1, 1, 0)
                """, [.int(columnID), .int(tableID), .text(columnName), .int(columnStorageID), .int(now), .int(now), .int(refreshedNever)])
        }
    }

    private func insertStorageFile(id: Int64, owner: Int64, ownerType: Int64, folder: Int64, fileName: String) throws {
        try database.run("""
            INSERT INTO StorageFile (ID, OwnerID, OwnerType, StorageFolderID, FileName) VALUES (?, ?, ?, ?, ?)
            """, [.int(id), .int(owner), .int(ownerType), .int(folder), .text(fileName)])
    }

    /// `Column.SummarizeBy` as observed in Desktop (`f1csvxlsx.pbix`, VM-F3 `pk.pbix`, 2026-11-15): strings and dates 2, numbers 3 (sum),
    /// RowNumber 1; a number whose name ends in "ID" is 6 (count), or 2 (none) when the column is in a relationship (CustomerID after
    /// Desktop's auto-detect). BI Pro does not set 2 on relationship creation yet.
    static func summarizeBy(_ type: ModelMetadata.DataType, name: String, isRowNumber: Bool) -> Int64 {
        if isRowNumber { return 1 }
        if type == .string || type == .dateTime || type == .boolean { return 2 }
        return name.lowercased().hasSuffix("id") ? 6 : 3
    }

    /// `let Source = #table(type table [...], {}) in Source`: a valid M query for a table whose data does not come from M.
    static func emptyTableQuery(_ table: VertiPaqWriter.EncodedTable) -> String {
        func typeName(_ type: ModelMetadata.DataType) -> String {
            switch type {
            case .int64: "Int64.Type"
            case .double: "number"
            case .dateTime: "date"
            case .boolean: "logical"
            case .decimal: "Currency.Type"
            case .string: "text"
            default: "any"
            }
        }
        let columns = table.columns.filter { $0.kind == .data }
            .map { "#\"\($0.explicitName.replacingOccurrences(of: "\"", with: "\"\""))\" = \(typeName($0.dataType))" }
        return "let\n    Source = #table(type table [\(columns.joined(separator: ", "))], {})\nin\n    Source"
    }

    /// `Column.FormatString` of a new column (observed in `f1csvxlsx.pbix`): whole numbers `0`, dates `Long Date`; others none.
    static func formatString(_ type: ModelMetadata.DataType) -> String? {
        switch type {
        case .int64: "0"
        case .dateTime: "Long Date"
        case .boolean: "\"TRUE\";\"TRUE\";\"FALSE\""
        // Fixed decimal (Desktop 2.159, `f9currency-desktop.pbix`).
        case .decimal: #"\$#,0.###############;(\$#,0.###############);\$#,0.###############"#
        default: nil
        }
    }

    static func optionalText(_ value: String?) -> TableMetadataDatabase.Value {
        guard let value else { return .null }
        return .text(value)
    }

    /// Windows FILETIME: 100 ns ticks since 1601-01-01 UTC.
    static func fileTimeNow() -> Int64 {
        Int64((Date().timeIntervalSince1970 + 11_644_473_600) * 10_000_000)
    }
}

// MARK: - SQLite access

/// One in-memory SQLite connection holding a serialized `metadata.sqlitedb`.
final class TableMetadataDatabase {
    enum Value {
        case int(Int64)
        case double(Double)
        case text(String)
        case null
    }

    private var handle: OpaquePointer?

    init(bytes: Data) throws {
        guard !bytes.isEmpty else { throw WriteError.invalid("metadata.sqlitedb is empty") }
        guard sqlite3_open_v2(":memory:", &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK else {
            throw WriteError.invalid("sqlite3_open failed")
        }
        let size = bytes.count
        guard let buffer = sqlite3_malloc64(sqlite3_uint64(size)) else {
            throw WriteError.invalid("sqlite3_malloc failed")
        }
        bytes.copyBytes(to: buffer.assumingMemoryBound(to: UInt8.self), count: size)
        let flags = UInt32(SQLITE_DESERIALIZE_FREEONCLOSE | SQLITE_DESERIALIZE_RESIZEABLE)
        let rc = sqlite3_deserialize(handle, "main", buffer.assumingMemoryBound(to: UInt8.self),
                                     sqlite3_int64(size), sqlite3_int64(size), flags)
        guard rc == SQLITE_OK else { throw WriteError.invalid("sqlite3_deserialize failed (\(rc))") }
    }

    deinit { sqlite3_close(handle) }

    private static var transient: sqlite3_destructor_type {
        unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    }

    private func failure() -> WriteError {
        WriteError.invalid("sqlite: " + String(cString: sqlite3_errmsg(handle)))
    }

    func run(_ sql: String, _ values: [Value] = []) throws {
        try query(sql, values) { _ in }
    }

    func exec(_ sql: String) throws {
        try run(sql)
    }

    func strings(_ sql: String, _ values: [Value] = []) throws -> [String] {
        var result: [String] = []
        try query(sql, values) { statement in
            if let text = sqlite3_column_text(statement, 0) { result.append(String(cString: text)) }
        }
        return result
    }

    func int(_ sql: String, _ values: [Value] = []) throws -> Int64? {
        var result: Int64?
        try query(sql, values) { statement in
            if result == nil, sqlite3_column_type(statement, 0) != SQLITE_NULL {
                result = sqlite3_column_int64(statement, 0)
            }
        }
        return result
    }

    private func query(_ sql: String, _ values: [Value], _ row: (OpaquePointer?) -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
        defer { sqlite3_finalize(statement) }
        for (index, value) in values.enumerated() {
            let position = Int32(index + 1)
            let rc: Int32
            switch value {
            case .int(let number): rc = sqlite3_bind_int64(statement, position, number)
            case .double(let number): rc = sqlite3_bind_double(statement, position, number)
            case .text(let text): rc = sqlite3_bind_text(statement, position, text, -1, Self.transient)
            case .null: rc = sqlite3_bind_null(statement, position)
            }
            guard rc == SQLITE_OK else { throw failure() }
        }
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw failure() }
            row(statement)
        }
    }

    func requireIntegrity() throws {
        let results = try strings("PRAGMA integrity_check")
        guard results == ["ok"] else {
            throw WriteError.invalid("PRAGMA integrity_check: \(results.prefix(3).joined(separator: "; "))")
        }
    }

    func tableExists(_ name: String) -> Bool {
        ((try? int("SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = ?", [.text(name)])) ?? 0) == 1
    }

    func hasColumn(_ table: String, _ column: String) -> Bool {
        ((try? strings("SELECT name FROM pragma_table_info('\(table)')")) ?? []).contains(column)
    }

    /// `ColumnStorage.FullTextIndexStorageID` có ở lược đồ Nhom6 nhưng không có ở file trống Desktop 2.159 tạo (cùng SCHEMAVERSION 126, VM-F5):
    /// chỉ ghi cột này khi bảng có.
    var fullTextColumn: String { hasColumn("ColumnStorage", "FullTextIndexStorageID") ? ", FullTextIndexStorageID" : "" }
    func fullTextValue(_ value: String) -> String { fullTextColumn.isEmpty ? "" : ", \(value)" }

    func objectIDExists(_ id: Int, inTable table: String) throws -> Bool {
        try (int("SELECT COUNT(*) FROM [\(table)] WHERE ID = ?", [.int(Int64(id))]) ?? 0) > 0
    }

    func storedMaxID() throws -> Int {
        guard let value = try int("SELECT VALUE FROM DBPROPERTIES WHERE NAME = 'MAXID'") else {
            throw WriteError.verificationFailed("DBPROPERTIES has no MAXID")
        }
        return Int(value)
    }

    /// The largest ID in every table that has an `ID` column.
    func actualMaxID() throws -> Int {
        let tables = try strings("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'")
        var parts: [String] = []
        for table in tables {
            let columns = try strings("SELECT name FROM pragma_table_info(?)", [.text(table)])
            guard columns.contains("ID") else { continue }
            parts.append("SELECT MAX(\"ID\") AS m FROM \"\(table.replacingOccurrences(of: "\"", with: "\"\""))\"")
        }
        guard !parts.isEmpty else { throw WriteError.verificationFailed("no table with an ID column") }
        let maximum = try int("SELECT MAX(m) FROM (\(parts.joined(separator: " UNION ALL ")))")
        return Int(maximum ?? 0)
    }

    func rollbackIfOpen() {
        if sqlite3_get_autocommit(handle) == 0 {
            try? exec("ROLLBACK")
        }
    }

    func serialize() throws -> Data {
        var size: sqlite3_int64 = 0
        guard let pointer = sqlite3_serialize(handle, "main", &size, 0) else {
            throw WriteError.invalid("sqlite3_serialize failed")
        }
        defer { sqlite3_free(pointer) }
        return Data(bytes: pointer, count: Int(size))
    }
}
