import Foundation
import SQLite3

/// Adds measures to a model's `metadata.sqlitedb` (T2).
///
/// Works on an in-memory copy of the database. The bytes passed to `init` are never changed;
/// `serialize()` returns the edited database. Every `addMeasure` call is one transaction: it either
/// commits completely or leaves the in-memory copy as it was.
public struct MetadataWriter {
    /// `Measure.DataType` for new measures. Nhom6 samples: 2 = string (labels, colors), 6 = int64
    /// (counts with `#,0`), 8 = double (ratios, amounts). The default 8 is a guess for measures whose
    /// result type is not known; it is not verified in Power BI Desktop.
    public var measureDataType: Int = 8

    /// When true, `addMeasure` also sets the timestamps that Power BI is suspected to bump on save:
    /// `Table.ModifiedTime` / `StructureModifiedTime` of the target table, `Model.ModifiedTime` /
    /// `StructureModifiedTime`, and `DBPROPERTIES` LASTCOMMITTED, LASTCUBESCHEMACHANGE and
    /// LASTMETADATACHANGEFORSYNCCOMMITTED. Off by default until a reference file made in Power BI
    /// Desktop confirms the behaviour. `LASTCUBEDATACHANGE` is never changed by a measure.
    public var updateTimestamps: Bool = false

    /// Cho `addRelationship` biết các giá trị `INDEX` và số dòng bảng phía một (đọc từ dữ liệu cột trong ABF). Bắt buộc khi thêm
    /// quan hệ: Desktop không mở được file có quan hệ thiếu chỉ mục (VM-E3).
    public var relationshipIndexProvider: ((NewRelationship) throws -> (values: [Int], toRowCount: Int))?
    /// Cho `addHierarchy` dữ liệu các cột cấp (mã dữ liệu và thứ tự sắp, `HierarchyIndex.level`) của bảng `table`; mỗi cấp kèm tên cột
    /// "sắp theo" nếu có. Cột tính toán có giá trị trong `calculatedValues` thì không cần. Chỉ mục `U$` dựng từ dữ liệu.
    public var hierarchyLevelsProvider: ((_ table: String, _ levels: [(column: String, sortBy: String?)]) throws -> [HierarchyIndex.Level])?
    /// Tệp ABF mới do các thao tác đã áp (chỉ mục quan hệ): để `PBIXWriter` thêm vào ABF.
    public private(set) var addedFiles: [ABFPayload] = []
    /// Đường dẫn tệp ABF mà các thao tác đã áp muốn xoá (chỉ mục của quan hệ bị xoá).
    public private(set) var removedFiles: [String] = []
    /// Tệp ABF đã có mà thao tác thay bảng ghi lại cùng đường dẫn (nội dung mới): `PBIXWriter` đưa vào `replacing`.
    public private(set) var replacedFiles: [ABFPayload] = []

    private var database: MetadataDatabase

    /// Opens the database and checks that it is readable and has the tables this writer needs.
    /// Throws `WriteError.invalid` for empty, non-SQLite or incomplete input.
    public init(sqlite: Data) throws {
        database = try MetadataDatabase(bytes: sqlite)
        try database.requireIntegrity()
        for table in ["DBPROPERTIES", "Model", "Table", "Column", "Measure"] where !database.tableExists(table) {
            throw WriteError.invalid("metadata.sqlitedb has no \(table) table")
        }
    }

    /// Adds a measure and returns its new object ID (`MAXID + 1`, which also becomes the new `MAXID`).
    ///
    /// Throws `WriteError.invalid` for an unknown table, a duplicate name in the table, or empty
    /// required fields. Throws `WriteError.verificationFailed` when `DBPROPERTIES.MAXID` does not match
    /// the largest ID in the database. A failed call leaves the database unchanged.
    @discardableResult
    public mutating func addMeasure(_ measure: NewMeasure) throws -> Int {
        let name = measure.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let expression = measure.expression.trimmingCharacters(in: .whitespacesAndNewlines)
        let tableName = measure.table.trimmingCharacters(in: .whitespacesAndNewlines)
        for (label, value) in [("table", tableName), ("name", name), ("expression", expression)] {
            guard !value.isEmpty else { throw WriteError.invalid("measure \(label) is empty") }
            guard !value.contains("\0") else { throw WriteError.invalid("measure \(label) contains a NUL character") }
        }
        guard let dataType = ModelMetadata.DataType(rawValue: measure.dataType ?? measureDataType),
              dataType != .automatic, dataType != .unknown else {
            throw WriteError.invalid("measure data type \(measure.dataType ?? measureDataType) is not a known DataType")
        }

        let db = database
        let timestamps = updateTimestamps
        let now = Self.fileTimeNow()

        try db.exec("BEGIN IMMEDIATE")
        do {
            let tableID = try db.userTableID(named: tableName)
            if try db.measureNameExists(name, tableID: tableID) {
                throw WriteError.invalid("table '\(tableName)' already has a measure named '\(name)'")
            }
            if try db.columnNameExists(name, tableID: tableID) {
                throw WriteError.invalid("table '\(tableName)' already has a column named '\(name)'")
            }

            // Shared counter: MAXID must equal the largest ID in any table that has an ID column.
            let storedMaxID = try db.storedMaxID()
            let actualMaxID = try db.actualMaxID()
            // MAXID là bộ đếm: sau khi xoá đối tượng nó có thể lớn hơn ID lớn nhất còn lại (Desktop cũng vậy); nhỏ hơn thì sai.
            guard storedMaxID >= actualMaxID else {
                throw WriteError.verificationFailed("DBPROPERTIES.MAXID is \(storedMaxID) but the largest ID is \(actualMaxID)")
            }
            let newID = storedMaxID + 1
            // newID is above every existing ID, so this cannot collide; checked anyway.
            guard try !db.objectIDExists(newID, inTable: "Measure") else {
                throw WriteError.verificationFailed("measure ID \(newID) already exists")
            }

            try db.run("""
                INSERT INTO [Measure] (ID, TableID, Name, Description, DataType, Expression, FormatString, IsHidden,
                    State, ModifiedTime, StructureModifiedTime, KPIID, IsSimpleMeasure, ErrorMessage, DisplayFolder,
                    DetailRowsDefinitionID, DataCategory, FormatStringDefinitionID, LineageTag, SourceLineageTag)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, 0, 0, NULL, ?, 0, NULL, 0, ?, NULL)
                """, [
                    .int(Int64(newID)),
                    .int(Int64(tableID)),
                    .text(name),
                    Self.optionalText(measure.description),
                    .int(Int64(dataType.rawValue)),
                    .text(expression),
                    Self.optionalText(measure.formatString),
                    .int(measure.isHidden ? 1 : 0),
                    .int(now),
                    .int(now),
                    Self.optionalText(measure.displayFolder),
                    .text(UUID().uuidString.lowercased()),
                ])

            if timestamps {
                try db.run("UPDATE [Table] SET ModifiedTime = ?, StructureModifiedTime = ? WHERE ID = ?",
                           [.int(now), .int(now), .int(Int64(tableID))])
                try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
                for property in ["LASTCOMMITTED", "LASTCUBESCHEMACHANGE", "LASTMETADATACHANGEFORSYNCCOMMITTED"] {
                    try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = ?", [.int(now), .text(property)])
                }
            }

            try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(Int64(newID))])
            try db.exec("COMMIT")
            return newID
        } catch {
            db.rollbackIfOpen()
            throw error
        }
    }

    /// Adds a loaded table (T3): VertiPaq files for every column, `H$` system tables and the metadata rows. Every column needs
    /// `values`. A table with "Enable load" off adds nothing. Files go to `addedFiles`.
    /// Tên bảng nối vào cuối `PBI_QueryOrder` như Desktop (VM-F8 mục 3), khi file có chú thích này.
    public mutating func addTable(_ table: NewTable) throws {
        try addTable(table, reusing: nil)
        guard table.enableLoad else { return }
        try transaction { db, now in
            try Self.editQueryOrder(db, now: now) { order in if !order.contains(table.name) { order.append(table.name) } }
        }
    }

    /// ID của bảng cũ dùng lại khi thay bảng: giữ ID bảng, phân vùng, cột RowNumber và cột cùng tên (quan hệ, measure, annotation
    /// trỏ vào ID nên không đứt).
    struct ReusedIDs {
        var tableID: Int
        var partitionID: Int
        var rowNumberID: Int?
        var columnIDs: [String: Int]
    }

    private mutating func addTable(_ table: NewTable, reusing old: ReusedIDs?) throws {
        guard table.enableLoad else { return }
        var columns: [(name: String, values: VertiPaqWriter.Values)] = []
        for column in table.columns {
            guard let values = column.values else {
                throw WriteError.invalid(lt("cột «\(column.name)» của bảng «\(table.name)» chưa có dữ liệu mã hoá để ghi", "column «\(column.name)» of table «\(table.name)» has no encoded data to write"))
            }
            columns.append((column.name, values))
        }
        var writer = try TableMetadataWriter(sqlite: try database.serialize())
        let base = writer.maxID
        var fresh = base + 4
        let ids = columns.map { column -> Int in
            if let id = old?.columnIDs[column.name] { return id }
            defer { fresh += 1 }
            return fresh
        }
        let encoded = try VertiPaqWriter.encodeTable(name: table.name, tableID: old?.tableID ?? base + 1, partitionID: old?.partitionID ?? base + 2,
                                                     rowNumberID: old?.rowNumberID ?? base + 3,
                                                     columns: columns.enumerated().map { .init(id: ids[$0.offset], name: $0.element.name, values: $0.element.values) })
        try writer.addTable(encoded, queryExpression: table.queryExpression, lineageTag: table.lineageTag, reusingIDs: old != nil)
        database = try MetadataDatabase(bytes: try writer.serialize())
        addedFiles += (encoded.files + writer.systemFiles).map { ABFPayload(path: $0.path, data: $0.data) }
        try transaction { db, now in
            if table.isPrivate || table.showAsVariationsOnly || !table.annotations.isEmpty {
                try Self.setTableFlags(db, tableID: Int64(try db.userTableID(named: table.name)),
                                       isPrivate: table.isPrivate ? true : nil, showAsVariationsOnly: table.showAsVariationsOnly ? true : nil,
                                       annotations: table.annotations.mapValues { .set($0) }, now: now)
            }
            try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
            try Self.bumpProperties(db, now)
        }
    }

    // MARK: Cột và bảng tính toán (Phase F, T084)

    /// Giá trị đã tính của cột tính toán và cột của bảng tính toán, khoá `Bảng[Cột]` (ứng dụng tính bằng engine rồi đưa qua
    /// `PBIXChanges.calculatedData`). Desktop lưu sẵn dữ liệu VertiPaq của chúng nên file mở không cần làm mới (VM-F6).
    public var calculatedValues: [String: VertiPaqWriter.Values] = [:]

    /// Dữ liệu các cấp của phân cấp mới: cột sắp theo đọc từ cơ sở dữ liệu đang sửa; giá trị từ `calculatedValues` khi mọi cột cần đều có,
    /// không thì qua `hierarchyLevelsProvider`.
    private func hierarchyLevels(_ hierarchy: NewHierarchy) throws -> [HierarchyIndex.Level] {
        let db = database
        let tableID = Int64(try db.userTableID(named: hierarchy.table))
        let levels = try hierarchy.levels.map { level -> (column: String, sortBy: String?) in
            let id = try Self.columnID(db, table: hierarchy.table, name: level.column)
            let sortBy = try db.strings("""
                SELECT COALESCE(s.ExplicitName, s.InferredName) FROM [Column] c JOIN [Column] s ON s.ID = c.SortByColumnID
                WHERE c.ID = ? AND s.TableID = ?
                """, [.int(Int64(id)), .int(tableID)]).first
            return (level.column, sortBy)
        }
        let key = { (column: String) in "\(hierarchy.table)[\(column)]" }
        if levels.allSatisfy({ calculatedValues[key($0.column)] != nil && ($0.sortBy.map { calculatedValues[key($0)] != nil } ?? true) }) {
            return try levels.map { try HierarchyIndex.level(calculatedValues[key($0.column)]!, sortBy: $0.sortBy.map { calculatedValues[key($0)]! }) }
        }
        guard let provider = hierarchyLevelsProvider else { throw WriteError.invalid(lt("thiếu nguồn dữ liệu cấp cho phân cấp \(hierarchy.name)", "missing level data source for hierarchy \(hierarchy.name)")) }
        return try provider(hierarchy.table, levels)
    }

    private func calculated(_ table: String, _ column: String) throws -> VertiPaqWriter.Values {
        guard let values = calculatedValues["\(table)[\(column)]"] else {
            throw WriteError.invalid(lt("chưa có giá trị đã tính của cột «\(table)[\(column)]» để ghi", "there are no computed values of column «\(table)[\(column)]» to write"))
        }
        return values
    }

    mutating func addCalculatedColumn(table: String, name: String, expression: String) throws {
        let values = try calculated(table, name)
        var writer = try TableMetadataWriter(sqlite: try database.serialize())
        let files = try writer.addCalculatedColumn(table: table, columnID: writer.maxID + 1, columnName: name, expression: expression, values: values)
        database = try MetadataDatabase(bytes: try writer.serialize())
        addedFiles += files.map { ABFPayload(path: $0.path, data: $0.data) }
        try transaction { db, now in
            try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
            try Self.bumpProperties(db, now)
        }
    }

    mutating func addCalculatedTable(name: String, expression: String, columns: [ColumnSignature]) throws {
        var data: [NewTableColumn] = []
        for column in columns { data.append(NewTableColumn(name: column.name, values: try calculated(name, column.name))) }
        // Như bảng nạp (không vào `PBI_QueryOrder`: bảng tính toán không phải truy vấn), rồi đổi các dòng thành dạng bảng tính toán.
        try addTable(NewTable(name: name, columns: data, queryExpression: expression), reusing: nil)
        var writer = try TableMetadataWriter(sqlite: try database.serialize())
        try writer.markCalculatedTable(name, expression: expression, sources: Self.sources(columns))
        database = try MetadataDatabase(bytes: try writer.serialize())
    }

    // MARK: Sửa và xoá cột, bảng tính toán có trong file (Phase F, T116, VM-F9)

    /// Sửa công thức cột tính toán như Desktop: giữ dòng `Column` (ID, thuộc tính, `LineageTag`), bỏ dữ liệu lưu trữ cũ cùng bảng `H$`,
    /// ghi dữ liệu mới (giá trị đã tính trong `calculatedValues`) ở cùng vị trí lưu. Quan hệ và phân cấp dùng cột đã được `PBIXWriter` gỡ
    /// trước và thêm lại sau (dựng `R$`/`U$` mới, US4). Lỗi thì cơ sở dữ liệu và danh sách tệp như trước.
    mutating func updateCalculatedColumn(table: String, name: String, expression: String) throws {
        let values = try calculated(table, name)
        let snapshot = try database.serialize()
        let before = (addedFiles, removedFiles, replacedFiles)
        do {
            var removed: [String] = [], columnID = 0, position = 0
            try transaction { db, _ in
                columnID = try Self.calculatedColumnID(db, table: table, name: name)
                guard let stored = try db.int("""
                    SELECT cs.StoragePosition FROM ColumnStorage cs JOIN [Column] c ON c.ColumnStorageID = cs.ID WHERE c.ID = ?
                    """, [.int(Int64(columnID))]) else {
                    throw WriteError.invalid(lt("cột tính toán «\(table)[\(name)]» không có dữ liệu lưu trữ", "calculated column «\(table)[\(name)]» has no stored data"))
                }
                position = Int(stored)
                removed = try Self.removeColumnStorage(db, columnID: Int64(columnID))
            }
            var writer = try TableMetadataWriter(sqlite: try database.serialize())
            let files = try writer.rewriteCalculatedColumn(table: table, columnID: columnID, storagePosition: position,
                                                           expression: expression, values: values)
            database = try MetadataDatabase(bytes: try writer.serialize())
            try transaction { db, now in
                try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
                try Self.bumpProperties(db, now)
            }
            record(removed: removed, added: files.map { ABFPayload(path: $0.path, data: $0.data) })
        } catch {
            database = try MetadataDatabase(bytes: snapshot)
            (addedFiles, removedFiles, replacedFiles) = before
            throw error
        }
    }

    /// Xoá cột tính toán như Desktop: dòng `Column`, dữ liệu lưu trữ, bảng `H$`, chú thích và tệp ABF của cột.
    mutating func deleteCalculatedColumn(table: String, name: String) throws {
        var removed: [String] = []
        try transaction { db, now in
            let columnID = try Self.calculatedColumnID(db, table: table, name: name)
            // Quan hệ, cấp phân cấp và cột sắp xếp dùng cột này đã được `PBIXWriter` bỏ hoặc dựng lại trước (US4, T049).
            try Self.requireNoIndexes(db, columnID: columnID, table: table, name: name, action: lt("xoá", "deleting"))
            removed = try Self.removeColumnStorage(db, columnID: Int64(columnID))
            try Self.deleteDependents(db, objectID: columnID)
            try db.run("DELETE FROM [Column] WHERE ID = ?", [.int(Int64(columnID))])
            try db.run("UPDATE [Table] SET ModifiedTime = ?, StructureModifiedTime = ? WHERE ID = ?",
                       [.int(now), .int(now), .int(Int64(try db.userTableID(named: table)))])
            try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
            try Self.bumpProperties(db, now)
        }
        record(removed: removed, added: [])
    }

    /// Sửa công thức bảng tính toán: thay dữ liệu như `replaceTable` (giữ ID bảng, phân vùng, cột cùng tên và thuộc tính của chúng,
    /// measure của bảng), rồi đưa các dòng về dạng bảng tính toán. [SUY ĐOÁN] chưa quan sát Desktop (VM-F9 mục 5).
    mutating func updateCalculatedTable(name: String, expression: String, columns: [ColumnSignature]) throws {
        var data: [NewTableColumn] = []
        for column in columns { data.append(NewTableColumn(name: column.name, values: try calculated(name, column.name))) }
        let snapshot = try database.serialize()
        let before = (addedFiles, removedFiles, replacedFiles)
        do {
            try replaceTable(name, with: NewTable(name: name, columns: data, queryExpression: expression), calculated: true)
            var writer = try TableMetadataWriter(sqlite: try database.serialize())
            try writer.markCalculatedTable(name, expression: expression, sources: Self.sources(columns))
            database = try MetadataDatabase(bytes: try writer.serialize())
        } catch {
            database = try MetadataDatabase(bytes: snapshot)
            (addedFiles, removedFiles, replacedFiles) = before
            throw error
        }
    }

    /// Ghi nhận tệp bỏ và tệp mới của một thao tác: tệp vừa thêm trong cùng đợt thì chỉ bỏ khỏi danh sách thêm; đường dẫn cũ trùng đường
    /// dẫn mới thì ghi đè (`replacedFiles`).
    private mutating func record(removed: [String], added files: [ABFPayload]) {
        let newByPath = Dictionary(files.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        var fresh = Set(newByPath.keys)
        for path in removed {
            if let index = addedFiles.firstIndex(where: { $0.path == path }) { addedFiles.remove(at: index); continue }
            replacedFiles.removeAll { $0.path == path }
            if let file = newByPath[path] {
                replacedFiles.append(file)
                fresh.remove(path)
            } else {
                removedFiles.append(path)
            }
        }
        addedFiles += files.filter { fresh.contains($0.path) }
    }

    /// `SourceColumn` của từng cột kết quả bảng tính toán (VM-F9b).
    private static func sources(_ columns: [ColumnSignature]) -> [String: String] {
        Dictionary(columns.compactMap { c in c.sourceColumn.map { (c.name, $0) } }, uniquingKeysWith: { a, _ in a })
    }

    private static func calculatedColumnID(_ db: MetadataDatabase, table: String, name: String) throws -> Int {
        let id = try columnID(db, table: table, name: name)
        guard try db.int("SELECT Type FROM [Column] WHERE ID = ?", [.int(Int64(id))]) == 2 else {
            throw WriteError.invalid(lt("cột «\(table)[\(name)]» không phải cột tính toán", "column «\(table)[\(name)]» isn't a calculated column"))
        }
        return id
    }

    /// Còn chỗ dùng sau khi `PBIXWriter` đã dọn (US4): xoá cột mà còn quan hệ, cấp phân cấp hay cột sắp theo nó là lỗi của bộ ghi.
    private static func requireNoIndexes(_ db: MetadataDatabase, columnID: Int, table: String, name: String, action: String) throws {
        let id = MetadataDatabase.Value.int(Int64(columnID))
        if (try db.int("SELECT COUNT(*) FROM Relationship WHERE FromColumnID = ? OR ToColumnID = ?", [id, id]) ?? 0) > 0 {
            throw WriteError.invalid(lt("Chưa lưu được việc \(action) cột «\(table)[\(name)]»: cột nằm trong quan hệ (chỉ mục quan hệ chưa dựng lại được)", "Can't save \(action) of column «\(table)[\(name)]» yet: the column is in a relationship (relationship indexes can't be rebuilt yet)"))
        }
        if db.tableExists("Level"), (try db.int("SELECT COUNT(*) FROM Level WHERE ColumnID = ?", [id]) ?? 0) > 0 {
            throw WriteError.invalid(lt("Chưa lưu được việc \(action) cột «\(table)[\(name)]»: cột là cấp của một phân cấp", "Can't save \(action) of column «\(table)[\(name)]» yet: the column is a level of a hierarchy"))
        }
        if (try db.int("SELECT COUNT(*) FROM [Column] WHERE SortByColumnID = ? AND ID <> ?", [id, id]) ?? 0) > 0 {
            throw WriteError.invalid(lt("Chưa lưu được việc \(action) cột «\(table)[\(name)]»: cột khác sắp xếp theo cột này", "Can't save \(action) of column «\(table)[\(name)]» yet: another column is sorted by this column"))
        }
    }

    // MARK: Thay và xoá bảng đã có trong file (Phase F, T063b)

    /// Xoá bảng người dùng khỏi file: dòng siêu dữ liệu, bảng hệ thống `H$` của cột và tệp ABF. Chỉ làm được khi bảng không dính quan hệ
    /// (chỉ mục quan hệ `R$` phải dựng lại theo dữ liệu mới, chưa cài), không có phân cấp, cột tính toán hay measure (xoá).
    public mutating func dropTable(_ name: String) throws {
        let snapshot = try database.serialize()
        let (addedBefore, removedBefore) = (addedFiles, removedFiles)
        do {
            var removed: [String] = []
            try transaction { db, now in
                let id = try db.userTableID(named: name)
                try Self.requireReplaceable(db, tableID: id, name: name, action: lt("xoá", "deleting"), allowedTypes: nil)
                if (try db.int("SELECT COUNT(*) FROM Measure WHERE TableID = ?", [.int(Int64(id))]) ?? 0) > 0 {
                    throw WriteError.invalid(lt("Không thể xoá bảng «\(name)»: còn chứa measure", "Couldn't delete table «\(name)»: it still contains measures"))
                }
                try Self.deleteAnnotations(db, tableID: id, keeping: [])
                removed = try Self.removeUserTable(db, tableID: Int64(id))
                try Self.editQueryOrder(db, now: now) { order in order.removeAll { $0.caseInsensitiveCompare(name) == .orderedSame } }
                try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
                try Self.bumpProperties(db, now)
            }
            removedFiles += removed
        } catch {
            database = try MetadataDatabase(bytes: snapshot)
            (addedFiles, removedFiles) = (addedBefore, removedBefore)
            throw error
        }
    }

    /// Thay dữ liệu và truy vấn của bảng đã có, giữ ID bảng, phân vùng, cột cùng tên và thuộc tính của chúng (ẩn, định dạng, thư mục
    /// hiển thị…), measure của bảng. Cùng điều kiện với `dropTable` (trừ measure). Lỗi thì cơ sở dữ liệu và danh sách tệp như trước.
    public mutating func replaceTable(_ name: String, with table: NewTable) throws {
        try replaceTable(name, with: table, calculated: false)
    }

    /// `calculated`: bảng tính toán (T116), cột kết quả `Type = 4` được giữ ID như cột dữ liệu.
    private mutating func replaceTable(_ name: String, with table: NewTable, calculated: Bool) throws {
        guard table.enableLoad else { return try dropTable(name) }
        let snapshot = try database.serialize()
        let (addedBefore, removedBefore, replacedBefore) = (addedFiles, removedFiles, replacedFiles)
        do {
            var reused = ReusedIDs(tableID: 0, partitionID: 0, rowNumberID: nil, columnIDs: [:])
            var removed: [String] = []
            var oldColumns: [OldColumn] = []
            var tableProperties: (hidden: Int64, description: String?, category: String?, lineage: String?) = (0, nil, nil, nil)
            try transaction { db, now in
                let id = try db.userTableID(named: name)
                try Self.requireReplaceable(db, tableID: id, name: name, action: calculated ? lt("sửa công thức", "editing the formula") : lt("thay dữ liệu", "replacing data"),
                                            allowedTypes: calculated ? [1, 3, 4] : [1, 3])
                let partitions = try db.strings("SELECT ID FROM Partition WHERE TableID = ?", [.int(Int64(id))])
                guard partitions.count == 1, let partitionID = Int(partitions[0]) else {
                    throw WriteError.invalid(lt("Chưa lưu được việc thay dữ liệu của bảng «\(name)»: bảng có nhiều phân vùng", "Can't save replacing the data of table «\(name)» yet: the table has several partitions"))
                }
                reused = ReusedIDs(tableID: id, partitionID: partitionID,
                                   rowNumberID: try db.strings("SELECT ID FROM [Column] WHERE TableID = ? AND Type = 3", [.int(Int64(id))]).first.flatMap(Int.init),
                                   columnIDs: [:])
                for column in table.columns where reused.columnIDs[column.name] == nil {
                    let ids = try db.strings("""
                        SELECT ID FROM [Column] WHERE TableID = ? AND Type IN (1, 4) AND COALESCE(ExplicitName, InferredName) = ?
                        """, [.int(Int64(id)), .text(column.name)])
                    if ids.count == 1, let columnID = Int(ids[0]) { reused.columnIDs[column.name] = columnID }
                }
                tableProperties = (try db.int("SELECT IsHidden FROM [Table] WHERE ID = ?", [.int(Int64(id))]) ?? 0,
                                   try db.strings("SELECT Description FROM [Table] WHERE ID = ?", [.int(Int64(id))]).first,
                                   try db.strings("SELECT DataCategory FROM [Table] WHERE ID = ?", [.int(Int64(id))]).first,
                                   try db.strings("SELECT LineageTag FROM [Table] WHERE ID = ?", [.int(Int64(id))]).first)
                oldColumns = try Self.captureColumns(db, tableID: id)
                try Self.deleteAnnotations(db, tableID: id, keeping: Set(reused.columnIDs.values))
                removed = try Self.removeUserTable(db, tableID: Int64(id))
            }
            let added = addedFiles.count
            try addTable(table, reusing: reused)
            try transaction { db, now in
                try Self.restoreProperties(db, tableID: reused.tableID, old: oldColumns, table: tableProperties, now: now)
                if table.name != name {
                    try Self.editQueryOrder(db, now: now) { order in
                        if let i = order.firstIndex(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { order[i] = table.name }
                    }
                }
            }
            // Đường dẫn cũ trùng đường dẫn mới (cùng ID bảng, cột): ABF ghi đè tệp thay vì xoá rồi thêm.
            let newPaths = Dictionary(addedFiles[added...].enumerated().map { ($1.path, added + $0) }, uniquingKeysWith: { a, _ in a })
            var overwritten = Set<Int>()
            for path in removed {
                if let index = newPaths[path] {
                    replacedFiles.append(addedFiles[index])
                    overwritten.insert(index)
                } else {
                    removedFiles.append(path)
                }
            }
            addedFiles = addedFiles.enumerated().filter { !overwritten.contains($0.offset) }.map(\.element)
        } catch {
            database = try MetadataDatabase(bytes: snapshot)
            (addedFiles, removedFiles, replacedFiles) = (addedBefore, removedBefore, replacedBefore)
            throw error
        }
    }

    // MARK: Truy vấn không nạp (Enable load tắt, VM-F8)

    /// Ghi hoặc cập nhật truy vấn không nạp thành dòng `Expression` (M nguyên văn, `Kind` 0) như Desktop 2.159: chú thích `PBI_NavigationStepName`
    /// và `PBI_ResultType` (ObjectType 41) và tên truy vấn ở cuối `PBI_QueryOrder`. Tên không được trùng bảng đang nạp.
    /// `description`: mô tả (`Expression.Description`, Desktop hiện thành (i) trong hộp tham số); nil giữ mô tả đang có.
    public mutating func setQuery(name: String, expression: String, description: String? = nil, previousName: String? = nil) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let previousName = previousName?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw WriteError.invalid(lt("tên truy vấn trống", "the query name is empty")) }
        guard !expression.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !expression.contains("\0") else {
            throw WriteError.invalid(lt("biểu thức M của truy vấn «\(name)» trống hoặc chứa NUL", "the M expression of query «\(name)» is empty or contains NUL"))
        }
        try transaction { db, now in
            guard db.tableExists("Expression"), db.tableExists("Annotation") else {
                throw WriteError.invalid(lt("file không có bảng Expression, chưa lưu được truy vấn tắt Enable load", "the file has no Expression table, so a query with Enable load turned off can't be saved yet"))
            }
            if (try db.int("SELECT COUNT(*) FROM [Table] WHERE Name = ? COLLATE NOCASE", [.text(name)]) ?? 0) > 0 {
                throw WriteError.invalid(lt("không thể lưu truy vấn «\(name)» không nạp: trùng tên một bảng trong mô hình", "can't save the non-loaded query «\(name)»: it has the same name as a table in the model"))
            }
            // Đổi tên tại chỗ (specs/024 R4): giữ ID, LineageTag, annotation, QueryGroupID như Desktop.
            if let previousName, previousName != name {
                guard let renamed = try db.int("SELECT ID FROM Expression WHERE Name = ? COLLATE NOCASE", [.text(previousName)]) else {
                    throw WriteError.invalid(lt("không còn truy vấn «\(previousName)» để đổi tên", "there is no query «\(previousName)» to rename"))
                }
                if let other = try db.int("SELECT ID FROM Expression WHERE Name = ? COLLATE NOCASE", [.text(name)]), other != renamed {
                    throw WriteError.invalid(lt("không đổi tên được: đã có truy vấn «\(name)»", "can't rename: a query named «\(name)» already exists"))
                }
                try db.run("UPDATE Expression SET Name = ?, ModifiedTime = ? WHERE ID = ?", [.text(name), .int(now), .int(renamed)])
                try Self.editQueryOrder(db, now: now) { order in
                    order = order.map { $0.caseInsensitiveCompare(previousName) == .orderedSame ? name : $0 }
                }
            }
            if let existing = try db.int("SELECT ID FROM Expression WHERE Name = ? COLLATE NOCASE", [.text(name)]) {
                try db.run("UPDATE Expression SET Expression = ?, ModifiedTime = ? WHERE ID = ?", [.text(expression), .int(now), .int(existing)])
                if let description {
                    try db.run("UPDATE Expression SET Description = ? WHERE ID = ?", [description.isEmpty ? .null : .text(description), .int(existing)])
                }
            } else {
                let stored = try db.storedMaxID(), actual = try db.actualMaxID()
                guard stored >= actual else { throw WriteError.verificationFailed("DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)") }
                let id = Int64(stored + 1)
                try db.run("""
                    INSERT INTO Expression (ID, ModelID, Name, Description, Kind, Expression, ModifiedTime, QueryGroupID, ParameterValuesColumnID,
                        MAttributes, LineageTag, SourceLineageTag, RemoteParameterName, ExpressionSourceID)
                    VALUES (?, 1, ?, ?, 0, ?, ?, 0, 0, NULL, ?, NULL, NULL, 0)
                    """, [.int(id), .text(name), (description?.isEmpty == false ? .text(description!) : .null), .text(expression), .int(now),
                          .text(UUID().uuidString.lowercased())])
                var next = id + 1
                let resultType = Self.inferredExpressionResultType(expression)
                for (key, value) in [("PBI_NavigationStepName", "Navigation"), ("PBI_ResultType", resultType)] {
                    try db.run("INSERT INTO Annotation (ID, ObjectID, ObjectType, Name, Value, ModifiedTime) VALUES (?, ?, 41, ?, ?, ?)",
                               [.int(next), .int(id), .text(key), .text(value), .int(now)])
                    next += 1
                }
                try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(next - 1)])
            }
            try Self.editQueryOrder(db, now: now) { order in if !order.contains(name) { order.append(name) } }
            try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
            try Self.bumpProperties(db, now)
        }
    }

    /// Bỏ truy vấn không nạp (bật lại Enable load hoặc xoá truy vấn): xoá dòng `Expression`, chú thích và tên trong `PBI_QueryOrder`
    /// (truy vấn sắp nạp lại thành bảng sẽ được `addTable` thêm tên lại). Không có thì không làm gì.
    public mutating func dropQuery(name: String) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try transaction { db, now in
            guard db.tableExists("Expression"),
                  let id = try db.int("SELECT ID FROM Expression WHERE Name = ? COLLATE NOCASE", [.text(name)]) else { return }
            try Self.deleteDependents(db, objectID: Int(id))
            try db.run("DELETE FROM Expression WHERE ID = ?", [.int(id)])
            try Self.editQueryOrder(db, now: now) { order in order.removeAll { $0.caseInsensitiveCompare(name) == .orderedSame } }
            try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
            try Self.bumpProperties(db, now)
        }
    }

    private static func inferredExpressionResultType(_ expression: String) -> String {
        if expression.contains("IsParameterQuery") {
            let mapping: [(String, String)] = [
                ("\"Text\"", "Text"),
                ("\"Number\"", "Number"),
                ("\"Decimal Number\"", "Number"),
                ("\"Binary\"", "Binary"),
                ("\"Date\"", "Date"),
                ("\"DateTime\"", "DateTime"),
                ("\"DateTimeZone\"", "DateTimeZone"),
                ("\"Time\"", "Time"),
                ("\"Duration\"", "Duration"),
                ("\"Logical\"", "Logical"),
                ("\"Any\"", "Any"),
            ]
            for (token, pbiType) in mapping where expression.contains("Type=\(token)") || expression.contains("Type = \(token)") {
                return pbiType
            }
            return "Any"
        }
        return looksLikeFunctionExpression(expression) ? "Function" : "Table"
    }

    private static func looksLikeFunctionExpression(_ expression: String) -> Bool {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("("), trimmed.contains("=>") { return true }
        if trimmed.hasPrefix("let"), trimmed.contains("=>") {
            // `let Source = (...) => ... in Source`
            if let eqRange = trimmed.range(of: "=") {
                let afterEq = trimmed[eqRange.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                return afterEq.hasPrefix("(")
            }
        }
        return false
    }

    /// Đồng bộ bảng `QueryGroup` (+ chú thích `PBI_QueryGroupOrder`, ObjectType 42), `Partition.QueryGroupID`,
    /// `Expression.QueryGroupID`, mô tả bảng/biểu thức, `Table.ExcludeFromModelRefresh` và `PBI_QueryOrder`.
    public mutating func syncQueryMetadata(_ sync: ModelEdit.QueryMetadataSync) throws {
        try transaction { db, now in
            var folderToID: [String: Int64] = [:]
            var removedGroupIDs: [Int64] = []
            if db.tableExists("QueryGroup") {
                let modelID = try db.int("SELECT ID FROM Model ORDER BY ID LIMIT 1") ?? 1
                let existingRows = (try? db.idTextPairs("SELECT ID, Folder FROM [QueryGroup] ORDER BY ID")) ?? []
                var existingByFolder: [String: Int64] = [:]
                for (gid, folder) in existingRows where !folder.isEmpty {
                    existingByFolder[folder] = gid
                }
                let desiredFolders = Set(sync.groups.map(\.folder))
                // Xoá nhóm không còn tồn tại cùng chú thích ObjectType 51 (QueryGroup) của nó.
                for (folder, gid) in existingByFolder where !desiredFolders.contains(folder) {
                    if db.tableExists("Annotation") {
                        try db.run("DELETE FROM Annotation WHERE ObjectType = 51 AND ObjectID = ?", [.int(gid)])
                    }
                    try db.run("DELETE FROM [QueryGroup] WHERE ID = ?", [.int(gid)])
                    removedGroupIDs.append(gid)
                }
                var maxID = Int64(max(try db.storedMaxID(), try db.actualMaxID()))
                for (index, group) in sync.groups.enumerated() {
                    let gid: Int64
                    let descVal: MetadataDatabase.Value = (group.description?.isEmpty == false) ? .text(group.description!) : .null
                    if let existingID = existingByFolder[group.folder] {
                        gid = existingID
                        try db.run("UPDATE [QueryGroup] SET Description = ? WHERE ID = ?", [descVal, .int(gid)])
                    } else {
                        maxID += 1
                        gid = maxID
                        try db.run("INSERT INTO [QueryGroup] (ID, ModelID, Folder, Description) VALUES (?, ?, ?, ?)",
                                   [.int(gid), .int(modelID), .text(group.folder), descVal])
                    }
                    folderToID[group.folder] = gid
                    if db.tableExists("Annotation") {
                        let orderStr = String(group.order >= 0 ? group.order : index)
                        if (try db.int("SELECT COUNT(*) FROM Annotation WHERE ObjectType = 51 AND ObjectID = ? AND Name = 'PBI_QueryGroupOrder'", [.int(gid)]) ?? 0) > 0 {
                            try db.run("UPDATE Annotation SET Value = ?, ModifiedTime = ? WHERE ObjectType = 51 AND ObjectID = ? AND Name = 'PBI_QueryGroupOrder'",
                                       [.text(orderStr), .int(now), .int(gid)])
                        } else {
                            maxID += 1
                            try db.run("INSERT INTO Annotation (ID, ObjectID, ObjectType, Name, Value, ModifiedTime) VALUES (?, ?, 51, 'PBI_QueryGroupOrder', ?, ?)",
                                       [.int(maxID), .int(gid), .text(orderStr), .int(now)])
                        }
                    }
                }
                try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(maxID)])
            }

            // Cập nhật Partition.QueryGroupID, Table.Description, Table.ExcludeFromModelRefresh.
            let hasPartQG = db.hasColumn("Partition", "QueryGroupID")
            let hasExclude = db.hasColumn("Table", "ExcludeFromModelRefresh")
            let tableRows = sync.expressionsOnly ? [] : ((try? db.idTextPairs("SELECT ID, Name FROM [Table] WHERE SystemFlags = 0")) ?? [])
            if sync.expressionsOnly, hasPartQG {
                for gid in removedGroupIDs {
                    try db.run("UPDATE Partition SET QueryGroupID = 0, ModifiedTime = ? WHERE QueryGroupID = ?", [.int(now), .int(gid)])
                }
            }
            for (tid, name) in tableRows where !name.isEmpty {
                if hasPartQG {
                    let qgid = sync.queryGroupFolders[name].flatMap { folderToID[$0] } ?? 0
                    try db.run("UPDATE Partition SET QueryGroupID = ?, ModifiedTime = ? WHERE TableID = ? AND Type = 4",
                               [.int(qgid), .int(now), .int(tid)])
                }
                if let desc = sync.tableDescriptions[name] {
                    try db.run("UPDATE [Table] SET Description = ?, ModifiedTime = ? WHERE ID = ?",
                               [desc.isEmpty ? .null : .text(desc), .int(now), .int(tid)])
                }
                if hasExclude {
                    let excluded: Int64 = sync.excludedFromRefresh.contains(name) ? 1 : 0
                    try db.run("UPDATE [Table] SET ExcludeFromModelRefresh = ?, ModifiedTime = ? WHERE ID = ?",
                               [.int(excluded), .int(now), .int(tid)])
                }
            }

            // Cập nhật Expression.QueryGroupID & Expression.Description.
            if db.tableExists("Expression") {
                let hasExprQG = db.hasColumn("Expression", "QueryGroupID")
                let exprRows = (try? db.idTextPairs("SELECT ID, Name FROM [Expression]")) ?? []
                for (eid, name) in exprRows where !name.isEmpty {
                    if hasExprQG {
                        let qgid = sync.queryGroupFolders[name].flatMap { folderToID[$0] } ?? 0
                        try db.run("UPDATE [Expression] SET QueryGroupID = ?, ModifiedTime = ? WHERE ID = ?",
                                   [.int(qgid), .int(now), .int(eid)])
                    }
                    if let desc = sync.expressionDescriptions[name] {
                        try db.run("UPDATE [Expression] SET Description = ?, ModifiedTime = ? WHERE ID = ?",
                                   [desc.isEmpty ? .null : .text(desc), .int(now), .int(eid)])
                    }
                }
            }

            if let order = sync.queryOrder, db.tableExists("Annotation") {
                let data = try JSONSerialization.data(withJSONObject: order, options: [.withoutEscapingSlashes])
                let text = String(decoding: data, as: UTF8.self)
                if (try db.int("SELECT COUNT(*) FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = 'PBI_QueryOrder'") ?? 0) > 0 {
                    try db.run("UPDATE Annotation SET Value = ?, ModifiedTime = ? WHERE ObjectType = 1 AND ObjectID = 1 AND Name = 'PBI_QueryOrder'",
                               [.text(text), .int(now)])
                } else {
                    let next = Int64(max(try db.storedMaxID(), try db.actualMaxID()) + 1)
                    try db.run("INSERT INTO Annotation (ID, ObjectID, ObjectType, Name, Value, ModifiedTime) VALUES (?, 1, 1, 'PBI_QueryOrder', ?, ?)",
                               [.int(next), .text(text), .int(now)])
                    try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(next)])
                }
            }
            try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
            try Self.bumpProperties(db, now)
        }
    }
    /// Dùng cho tài liệu mới (`NewDocument`): tắt Auto date/time, thêm `PBI_QueryOrder` rỗng.
    public mutating func setModelAnnotation(name: String, value: String) throws {
        try transaction { db, now in
            if (try db.int("SELECT COUNT(*) FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = ?", [.text(name)]) ?? 0) > 0 {
                try db.run("UPDATE Annotation SET Value = ?, ModifiedTime = ? WHERE ObjectType = 1 AND ObjectID = 1 AND Name = ?",
                           [.text(value), .int(now), .text(name)])
            } else {
                let stored = try db.storedMaxID(), actual = try db.actualMaxID()
                guard stored >= actual else { throw WriteError.verificationFailed("DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)") }
                let id = Int64(stored + 1)
                try db.run("INSERT INTO Annotation (ID, ObjectID, ObjectType, Name, Value, ModifiedTime) VALUES (?, 1, 1, ?, ?, ?)",
                           [.int(id), .text(name), .text(value), .int(now)])
                try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(id)])
            }
            try Self.bumpProperties(db, now)
        }
    }

    // MARK: Nhóm tính toán (specs/025, hợp đồng T3, T4)

    /// Thêm hoặc sửa nhóm tính toán như Desktop 2.160: bảng hai cột (tên mục, `Ordinal`) có dữ liệu, rồi dòng TOM của nhóm
    /// (`TableMetadataWriter.markCalculationGroup`). Không vào `PBI_QueryOrder`; `PBI_ProTooling` thêm `"CalcGroup"`. Sửa (`previousName`
    /// hoặc cùng tên) thì thay bảng tại chỗ, giữ ID bảng và `LineageTag`. Nhóm dạng cũ (chú thích `BIPro_CalculationGroups`) được chuyển
    /// sang dạng thật và bỏ khỏi chú thích. Lỗi thì cơ sở dữ liệu và danh sách tệp như trước.
    private mutating func upsertCalculationGroup(previousName: String?, group: ModelMetadata.CalculationGroupDefinition) throws {
        let items = try Self.validatedItems(group)
        let current = previousName ?? group.tableName
        guard database.hasColumn("Model", "DiscourageImplicitMeasures"),
              (try database.int("SELECT DiscourageImplicitMeasures FROM Model ORDER BY ID LIMIT 1") ?? 0) != 0 else {
            throw WriteError.invalid(Self.discourageRequired)
        }
        let snapshot = try database.serialize()
        let before = (addedFiles, removedFiles, replacedFiles)
        do {
            let existing = try database.int("SELECT ID FROM [Table] WHERE Name = ? COLLATE NOCASE AND SystemFlags IN (0, 2)", [.text(current)])
            // Nhóm mới không được đè bảng sẵn có; sửa nhóm chỉ trên bảng đã là nhóm (thật hay dạng cũ), không biến bảng thường thành nhóm.
            if let existing {
                let real = database.tableExists("CalculationGroup")
                    ? (try database.int("SELECT COUNT(*) FROM CalculationGroup WHERE TableID = ?", [.int(existing)]) ?? 0) > 0 : false
                let legacy = try legacyCalculationGroups().contains { $0.tableName.caseInsensitiveCompare(current) == .orderedSame }
                let isGroup = real || legacy
                guard previousName != nil, isGroup else {
                    throw WriteError.invalid(lt("Không lưu được nhóm tính toán «\(group.tableName)»: đã có bảng cùng tên", "Couldn't save calculation group «\(group.tableName)»: a table with that name already exists"))
                }
            }
            if let other = try database.int("SELECT ID FROM [Table] WHERE Name = ? COLLATE NOCASE", [.text(group.tableName)]), other != existing {
                throw WriteError.invalid(lt("Không lưu được nhóm tính toán «\(group.tableName)»: đã có bảng cùng tên", "Couldn't save calculation group «\(group.tableName)»: a table with that name already exists"))
            }
            if database.tableExists("CalculationGroup"),
               (try database.int("SELECT COUNT(*) FROM CalculationGroup WHERE Precedence = ? AND TableID <> ?",
                                 [.int(Int64(group.precedence)), .int(existing ?? -1)]) ?? 0) > 0 {
                throw WriteError.invalid(lt("Không lưu được nhóm tính toán «\(group.tableName)»: đã có nhóm khác cùng precedence \(group.precedence)", "Couldn't save calculation group «\(group.tableName)»: another group already has precedence \(group.precedence)"))
            }
            var reusing: (groupID: Int64, itemIDs: [String: Int64])?
            if let existing, database.tableExists("CalculationGroup"),
               let groupID = try database.int("SELECT ID FROM CalculationGroup WHERE TableID = ?", [.int(existing)]) {
                var itemIDs: [String: Int64] = [:]
                for row in try database.strings("SELECT ID || '|' || Name FROM CalculationItem WHERE CalculationGroupID = ?", [.int(groupID)]) {
                    let parts = row.split(separator: "|", maxSplits: 1)
                    if parts.count == 2, let id = Int64(parts[0]) { itemIDs[String(parts[1]).lowercased()] = id }
                }
                reusing = (groupID, itemIDs)
            }
            // Dòng bảng theo thứ tự mục trong nhóm (ID: mục giữ lại theo ID cũ, mục mới nhận ID tăng dần theo thứ tự hiển thị nên đứng
            // sau), cột `Ordinal` mang thứ tự hiển thị: Desktop nối dòng thứ i với mục thứ i (cổng SC-002, `07-group2`).
            let rows = items.enumerated().sorted {
                (reusing?.itemIDs[$0.element.name.lowercased()] ?? Int64.max, $0.offset) < (reusing?.itemIDs[$1.element.name.lowercased()] ?? Int64.max, $1.offset)
            }
            let table = NewTable(name: group.tableName, columns: [
                NewTableColumn(name: group.columnName, values: .string(rows.map(\.element.name))),
                NewTableColumn(name: "Ordinal", values: .int64(rows.map { Int64($0.offset) })),
            ])
            if let existing {
                try transaction { db, _ in
                    try Self.clearCalculationGroup(db, tableID: Int(existing))
                    // Đổi tên cột tên mục tại chỗ để `replaceTable` giữ ID cột như Desktop.
                    try db.run("""
                        UPDATE [Column] SET ExplicitName = ? WHERE TableID = ? AND Type = 1
                            AND ID = (SELECT ID FROM [Column] WHERE TableID = ?2 AND Type = 1 AND COALESCE(ExplicitName, '') <> 'Ordinal'
                                      ORDER BY (SourceColumn = 'Name') DESC, ID LIMIT 1)
                        """, [.text(group.columnName), .int(existing)])
                }
                try replaceTable(current, with: table, calculated: false)
            } else {
                try addTable(table, reusing: nil)
            }
            var writer = try TableMetadataWriter(sqlite: try database.serialize())
            try writer.markCalculationGroup(group.tableName, columnName: group.columnName, precedence: group.precedence, items: items,
                                            reusing: reusing)
            database = try MetadataDatabase(bytes: try writer.serialize())
            try transaction { db, now in
                try Self.editQueryOrder(db, now: now) { order in
                    order.removeAll { $0.caseInsensitiveCompare(current) == .orderedSame || $0.caseInsensitiveCompare(group.tableName) == .orderedSame }
                }
                try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
                try Self.bumpProperties(db, now)
            }
            try addProTooling("CalcGroup")
            try removeLegacyCalculationGroups([current, group.tableName])
        } catch {
            database = try MetadataDatabase(bytes: snapshot)
            (addedFiles, removedFiles, replacedFiles) = before
            throw error
        }
    }

    /// Xoá nhóm tính toán: dòng TOM của nhóm rồi cả bảng (`dropTable`). Desktop giữ `PBI_ProTooling` và `discourageImplicitMeasures`
    /// khi xoá nhóm cuối (`calcgroup-steps/10-all-delete`). Nhóm dạng cũ thì bỏ cả khỏi chú thích `BIPro_CalculationGroups`.
    private mutating func deleteCalculationGroup(tableName: String) throws {
        let snapshot = try database.serialize()
        let before = (addedFiles, removedFiles, replacedFiles)
        do {
            if let id = try database.int("SELECT ID FROM [Table] WHERE Name = ? COLLATE NOCASE AND SystemFlags IN (0, 2)", [.text(tableName)]) {
                try transaction { db, _ in try Self.clearCalculationGroup(db, tableID: Int(id)) }
                try dropTable(tableName)
            }
            try removeLegacyCalculationGroups([tableName])
        } catch {
            database = try MetadataDatabase(bytes: snapshot)
            (addedFiles, removedFiles, replacedFiles) = before
            throw error
        }
    }

    /// Chuyển nhóm dạng cũ (R8): với mỗi nhóm trong `BIPro_CalculationGroups` chưa có dòng `CalculationGroup` mà bảng còn, đánh dấu bảng
    /// sẵn có thành nhóm (`markCalculationGroup`: giữ ID, `LineageTag`, dữ liệu), bỏ khỏi `PBI_QueryOrder`; bật `DiscourageImplicitMeasures`;
    /// thêm `"CalcGroup"` vào `PBI_ProTooling`; xoá chú thích cũ. Precedence trùng nhóm khác (Desktop từ chối) thì lấy lớn nhất + 1.
    private mutating func convertLegacyCalculationGroups() throws {
        let list = try legacyCalculationGroups()
        guard !list.isEmpty else { return }
        let snapshot = try database.serialize()
        let before = (addedFiles, removedFiles, replacedFiles)
        do {
            let hasGroups = database.tableExists("CalculationGroup")
            var used = Set(hasGroups ? try database.strings("SELECT CAST(Precedence AS TEXT) FROM CalculationGroup").compactMap { Int($0) } : [])
            var converted: [String] = []
            for group in list {
                guard let tableID = try database.int("SELECT ID FROM [Table] WHERE Name = ? COLLATE NOCASE AND SystemFlags IN (0, 2)", [.text(group.tableName)]) else { continue }
                if hasGroups, (try database.int("SELECT COUNT(*) FROM CalculationGroup WHERE TableID = ?", [.int(tableID)]) ?? 0) > 0 { continue }
                let items = try Self.validatedItems(group)
                let precedence = used.contains(group.precedence) ? (used.max() ?? 0) + 1 : group.precedence
                used.insert(precedence)
                if converted.isEmpty {
                    try transaction { db, now in
                        guard db.hasColumn("Model", "DiscourageImplicitMeasures") else {
                            throw WriteError.invalid(lt("file không có cột Model.DiscourageImplicitMeasures", "the file has no Model.DiscourageImplicitMeasures column"))
                        }
                        try db.run("UPDATE Model SET DiscourageImplicitMeasures = 1, ModifiedTime = ?", [.int(now)])
                    }
                }
                var writer = try TableMetadataWriter(sqlite: try database.serialize())
                try writer.markCalculationGroup(group.tableName, columnName: group.columnName, precedence: precedence, items: items)
                database = try MetadataDatabase(bytes: try writer.serialize())
                converted.append(group.tableName)
            }
            if !converted.isEmpty {
                try transaction { db, now in
                    try Self.editQueryOrder(db, now: now) { order in
                        order.removeAll { name in converted.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
                    }
                    try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
                    try Self.bumpProperties(db, now)
                }
                try addProTooling("CalcGroup")
            }
            try removeLegacyCalculationGroups(list.map(\.tableName))
        } catch {
            database = try MetadataDatabase(bytes: snapshot)
            (addedFiles, removedFiles, replacedFiles) = before
            throw error
        }
    }

    /// Desktop: "DiscourageImplicitMeasures cannot be changed from true to false until all calculation groups in the model are deleted".
    static let discourageInUse = lt("Không tắt được «Discourage implicit measures» khi mô hình còn nhóm tính toán",
                                    "Discourage implicit measures can't be turned off while the model has calculation groups")
    static let discourageRequired = lt("Nhóm tính toán cần bật «Discourage implicit measures» cho mô hình trước",
                                       "Calculation groups need Discourage implicit measures turned on for the model first")

    /// Mục theo thứ tự hiển thị (`ordinal`, giữ thứ tự danh sách khi bằng nhau); lỗi khi nhóm thiếu tên, không có mục, mục trùng tên
    /// hoặc trống tên, biểu thức trống (Desktop không xử lý được mô hình như vậy).
    static func validatedItems(_ group: ModelMetadata.CalculationGroupDefinition) throws -> [ModelMetadata.CalculationItemDefinition] {
        let name = group.tableName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !group.columnName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WriteError.invalid(lt("nhóm tính toán cần tên bảng và tên cột", "a calculation group needs a table name and a column name"))
        }
        guard group.columnName.caseInsensitiveCompare("Ordinal") != .orderedSame else {
            throw WriteError.invalid(lt("cột của nhóm tính toán «\(name)» không được tên Ordinal", "the column of calculation group «\(name)» can't be named Ordinal"))
        }
        guard !group.items.isEmpty else {
            throw WriteError.invalid(lt("nhóm tính toán «\(name)» chưa có mục nào", "calculation group «\(name)» has no calculation items"))
        }
        var seen = Set<String>()
        for item in group.items {
            let trimmed = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else {
                throw WriteError.invalid(lt("nhóm tính toán «\(name)» có mục trống tên hoặc trùng tên «\(item.name)»", "calculation group «\(name)» has an unnamed item or a duplicate item «\(item.name)»"))
            }
            guard !item.expression.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw WriteError.invalid(lt("mục «\(item.name)» của nhóm tính toán «\(name)» chưa có biểu thức", "calculation item «\(item.name)» of calculation group «\(name)» has no expression"))
            }
        }
        return group.items.enumerated().sorted { ($0.element.ordinal, $0.offset) < ($1.element.ordinal, $1.offset) }.map(\.element)
    }

    /// Bỏ dòng `CalculationGroup`, `CalculationItem`, `FormatStringDefinition` của bảng; `Table.CalculationGroupID` về 0.
    private static func clearCalculationGroup(_ db: MetadataDatabase, tableID: Int) throws {
        guard db.tableExists("CalculationGroup"), db.tableExists("CalculationItem") else { return }
        let groups = "SELECT ID FROM CalculationGroup WHERE TableID = \(tableID)"
        if db.tableExists("FormatStringDefinition") {
            try db.run("DELETE FROM FormatStringDefinition WHERE ObjectType = 47 AND ObjectID IN (SELECT ID FROM CalculationItem WHERE CalculationGroupID IN (\(groups)))")
        }
        try db.run("DELETE FROM CalculationItem WHERE CalculationGroupID IN (\(groups))")
        try db.run("DELETE FROM CalculationGroup WHERE TableID = ?", [.int(Int64(tableID))])
        try db.run("UPDATE [Table] SET CalculationGroupID = 0 WHERE ID = ?", [.int(Int64(tableID))])
    }

    /// Thêm `tool` vào mảng JSON `PBI_ProTooling` (chú thích mô hình) khi thiếu; chưa có chú thích thì tạo `["tool"]`.
    private mutating func addProTooling(_ tool: String) throws {
        let raw = try database.strings("SELECT Value FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = 'PBI_ProTooling' LIMIT 1").first
        var tools = raw.flatMap { $0.data(using: .utf8) }.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String] } ?? []
        guard !tools.contains(tool) else { return }
        tools.append(tool)
        try setModelAnnotation(name: "PBI_ProTooling", value: String(decoding: try JSONSerialization.data(withJSONObject: tools, options: [.withoutEscapingSlashes]), as: UTF8.self))
    }

    /// Bỏ các nhóm `names` khỏi chú thích dạng cũ `BIPro_CalculationGroups` (R8); danh sách rỗng thì xoá chú thích.
    /// Nhóm dạng cũ trong chú thích `BIPro_CalculationGroups` (0.5.3 trở về trước).
    private func legacyCalculationGroups() throws -> [ModelMetadata.CalculationGroupDefinition] {
        let key = ModelMetadata.CalculationGroupDefinition.annotationKey
        guard let raw = try database.strings("SELECT Value FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = ? LIMIT 1", [.text(key)]).first else { return [] }
        return raw.data(using: .utf8).flatMap { try? JSONDecoder().decode([ModelMetadata.CalculationGroupDefinition].self, from: $0) } ?? []
    }

    private mutating func removeLegacyCalculationGroups(_ names: [String]) throws {
        let key = ModelMetadata.CalculationGroupDefinition.annotationKey
        guard let raw = try database.strings("SELECT Value FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = ? LIMIT 1", [.text(key)]).first else { return }
        var list = raw.data(using: .utf8).flatMap { try? JSONDecoder().decode([ModelMetadata.CalculationGroupDefinition].self, from: $0) } ?? []
        list.removeAll { group in names.contains { $0.caseInsensitiveCompare(group.tableName) == .orderedSame } }
        if list.isEmpty {
            try transaction { db, now in
                try db.run("DELETE FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = ?", [.text(key)])
                try Self.bumpProperties(db, now)
            }
        } else {
            try setModelAnnotation(name: key, value: String(decoding: try JSONEncoder().encode(list), as: UTF8.self))
        }
    }

    /// Sửa mảng JSON `PBI_QueryOrder` (chú thích của mô hình). Không có chú thích thì không tạo.
    private static func editQueryOrder(_ db: MetadataDatabase, now: Int64, _ change: (inout [String]) -> Void) throws {
        guard let current = try db.strings("SELECT Value FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = 'PBI_QueryOrder'").first,
              let data = current.data(using: .utf8), var order = (try? JSONSerialization.jsonObject(with: data)) as? [String] else { return }
        change(&order)
        let text = String(decoding: try JSONSerialization.data(withJSONObject: order, options: [.withoutEscapingSlashes]), as: UTF8.self)
        try db.run("UPDATE Annotation SET Value = ?, ModifiedTime = ? WHERE ObjectType = 1 AND ObjectID = 1 AND Name = 'PBI_QueryOrder'", [.text(text), .int(now)])
    }

    /// Các quan hệ đang nối với bảng `name` (phía nào cũng được) để xoá rồi thêm lại quanh `replaceTable`: chỉ mục quan hệ `R$` phụ thuộc dữ liệu
    /// hai cột nên phải dựng lại theo bảng mới. Chỉ dựng lại được quan hệ nhiều-một mặc định (đúng loại `addRelationship` ghi); quan hệ có thuộc tính
    /// khác (tuỳ chỉnh ngày, tin cậy toàn vẹn tham chiếu, bảo mật dòng…) thì ném lỗi, không đoán. Một–một (T066) dựng lại được.
    public func relationshipsToRebuild(touching name: String) throws -> [NewRelationship] {
        let db = database
        guard let tableID = try? db.userTableID(named: name) else { return [] }
        let ids = try db.strings("SELECT ID FROM Relationship WHERE FromTableID = ? OR ToTableID = ? ORDER BY ID", [.int(Int64(tableID)), .int(Int64(tableID))])
        return try rebuildable(ids.compactMap(Int64.init), owner: lt("việc thay dữ liệu của bảng «\(name)»", "replacing the data of table «\(name)»"))
    }

    private func rebuildable(_ ids: [Int64], owner: String) throws -> [NewRelationship] {
        let db = database
        return try ids.map { id in
            func text(_ sql: String) throws -> String { try db.strings(sql, [.int(id)]).first ?? "" }
            func number(_ field: String) throws -> Int64 { try db.int("SELECT \(field) FROM Relationship WHERE ID = ?", [.int(id)]) ?? 0 }
            let relName = try text("SELECT Name FROM Relationship WHERE ID = ?")
            let fromCardinality = try number("FromCardinality")
            guard try number("Type") == 1, fromCardinality == 2 || fromCardinality == 1, try number("ToCardinality") == 1, try number("JoinOnDateBehavior") == 1,
                  try number("RelyOnReferentialIntegrity") == 0, try number("SecurityFilteringBehavior") == 1, try number("State") == 1 else {
                throw WriteError.invalid(lt("Chưa lưu được \(owner): quan hệ \(relName) có thuộc tính khác mặc định, chỉ mục quan hệ chưa dựng lại được", "Can't save \(owner) yet: relationship \(relName) has non-default properties, so its relationship index can't be rebuilt"))
            }
            func column(_ side: String) throws -> (table: String, column: String) {
                (try text("SELECT t.Name FROM Relationship r JOIN [Table] t ON t.ID = r.\(side)TableID WHERE r.ID = ?"),
                 try text("SELECT COALESCE(c.ExplicitName, c.InferredName) FROM Relationship r JOIN [Column] c ON c.ID = r.\(side)ColumnID WHERE r.ID = ?"))
            }
            let (fromTable, fromColumn) = try column("From"), (toTable, toColumn) = try column("To")
            return NewRelationship(name: relName, fromTable: fromTable, fromColumn: fromColumn, toTable: toTable, toColumn: toColumn,
                                   fromMany: fromCardinality == 2, toMany: false,
                                   isActive: try number("IsActive") == 1, crossFilteringBehavior: Int(try number("CrossFilteringBehavior")))
        }
    }

    // MARK: Chỗ dùng một cột (US4, T049)

    /// Quan hệ dùng cột `table[column]` (phía nào cũng được), cùng định dạng `relationshipsToRebuild` để xoá rồi thêm lại.
    public func relationships(using table: String, column: String) throws -> [NewRelationship] {
        let db = database
        guard (try? db.userTableID(named: table)) != nil else { return [] }
        let id = MetadataDatabase.Value.int(Int64(try Self.columnID(db, table: table, name: column)))
        let ids = try db.strings("SELECT ID FROM Relationship WHERE FromColumnID = ? OR ToColumnID = ? ORDER BY ID", [id, id]).compactMap(Int64.init)
        return try rebuildable(ids, owner: lt("việc sửa cột «\(table)[\(column)]»", "editing column «\(table)[\(column)]»"))
    }

    /// Tên các quan hệ dùng cột `table[column]` (xoá cột chỉ cần bỏ, không dựng lại, nên không xét thuộc tính).
    public func relationshipNames(using table: String, column: String) throws -> [String] {
        let db = database
        guard (try? db.userTableID(named: table)) != nil else { return [] }
        let id = MetadataDatabase.Value.int(Int64(try Self.columnID(db, table: table, name: column)))
        return try db.strings("SELECT Name FROM Relationship WHERE FromColumnID = ? OR ToColumnID = ? ORDER BY ID", [id, id])
    }

    /// Phân cấp người dùng của `table` có một cấp là `column` (tên, cấp theo thứ tự, ẩn, chú thích) để xoá rồi thêm lại.
    public func hierarchies(using table: String, column: String) throws -> [NewHierarchy] {
        let db = database
        guard db.tableExists("Hierarchy"), db.tableExists("Level"), let tableID = try? db.userTableID(named: table) else { return [] }
        let columnID = try Self.columnID(db, table: table, name: column)
        let ids = try db.strings("""
            SELECT DISTINCT h.ID FROM Hierarchy h JOIN Level l ON l.HierarchyID = h.ID WHERE h.TableID = ? AND l.ColumnID = ? ORDER BY h.ID
            """, [.int(Int64(tableID)), .int(Int64(columnID))]).compactMap(Int64.init)
        return try ids.map { id in
            let name = try db.strings("SELECT Name FROM Hierarchy WHERE ID = ?", [.int(id)]).first ?? ""
            let hidden = try db.int("SELECT IsHidden FROM Hierarchy WHERE ID = ?", [.int(id)]) ?? 0
            let levelNames = try db.strings("SELECT Name FROM Level WHERE HierarchyID = ? ORDER BY Ordinal", [.int(id)])
            let levelColumns = try db.strings("""
                SELECT COALESCE(c.ExplicitName, c.InferredName) FROM Level l JOIN [Column] c ON c.ID = l.ColumnID WHERE l.HierarchyID = ? ORDER BY l.Ordinal
                """, [.int(id)])
            var annotations: [String: String] = [:]
            if db.tableExists("Annotation") {
                let names = try db.strings("SELECT Name FROM Annotation WHERE ObjectID = ? AND ObjectType = 9 ORDER BY ID", [.int(id)])
                let values = try db.strings("SELECT Value FROM Annotation WHERE ObjectID = ? AND ObjectType = 9 ORDER BY ID", [.int(id)])
                for (k, v) in zip(names, values) { annotations[k] = v }
            }
            return NewHierarchy(table: table, name: name, levels: zip(levelNames, levelColumns).map { HierarchyLevel(name: $0, column: $1) },
                                isHidden: hidden != 0, annotations: annotations)
        }
    }

    /// Cột của `table` sắp xếp theo `column` (`SortByColumnID`), trừ chính nó.
    public func columnsSorted(by table: String, column: String) throws -> [String] {
        let db = database
        guard let tableID = try? db.userTableID(named: table) else { return [] }
        let columnID = try Self.columnID(db, table: table, name: column)
        return try db.strings("""
            SELECT COALESCE(ExplicitName, InferredName) FROM [Column] WHERE TableID = ? AND SortByColumnID = ? AND ID <> ? ORDER BY ID
            """, [.int(Int64(tableID)), .int(Int64(columnID)), .int(Int64(columnID))])
    }

    /// `allowedTypes`: loại cột (`Column.Type`) bảng được có; nil là bỏ qua (xoá bảng bỏ luôn cột tính toán của nó, như Desktop).
    private static func requireReplaceable(_ db: MetadataDatabase, tableID: Int, name: String, action: String,
                                           allowedTypes: [Int]? = [1, 3]) throws {
        let columns = "SELECT ID FROM [Column] WHERE TableID = \(tableID)"
        if (try db.int("SELECT COUNT(*) FROM Relationship WHERE FromColumnID IN (\(columns)) OR ToColumnID IN (\(columns))") ?? 0) > 0 {
            throw WriteError.invalid(lt("Chưa lưu được việc \(action) của bảng «\(name)» đã có trong file: bảng đang tham gia quan hệ (chỉ mục quan hệ chưa dựng lại được)", "Can't save \(action) of table «\(name)» that's already in the file: the table takes part in a relationship (relationship indexes can't be rebuilt yet)"))
        }
        if db.tableExists("Hierarchy"), (try db.int("SELECT COUNT(*) FROM Hierarchy WHERE TableID = ?", [.int(Int64(tableID))]) ?? 0) > 0 {
            throw WriteError.invalid(lt("Chưa lưu được việc \(action) của bảng «\(name)» đã có trong file: bảng có phân cấp", "Can't save \(action) of table «\(name)» that's already in the file: the table has hierarchies"))
        }
        if let allowedTypes, (try db.int("SELECT COUNT(*) FROM [Column] WHERE TableID = ? AND Type NOT IN (\(allowedTypes.map(String.init).joined(separator: ", ")))",
                                         [.int(Int64(tableID))]) ?? 0) > 0 {
            throw WriteError.invalid(lt("Chưa lưu được việc \(action) của bảng «\(name)» đã có trong file: bảng có cột tính toán", "Can't save \(action) of table «\(name)» that's already in the file: the table has calculated columns"))
        }
        if (try db.int("SELECT COUNT(*) FROM [Column] WHERE TableID <> ? AND SortByColumnID IN (\(columns))", [.int(Int64(tableID))]) ?? 0) > 0 {
            throw WriteError.invalid(lt("Chưa lưu được việc \(action) của bảng «\(name)» đã có trong file: cột của bảng khác sắp xếp theo cột của bảng này", "Can't save \(action) of table «\(name)» that's already in the file: a column of another table is sorted by a column of this table"))
        }
    }

    /// Xoá `Annotation` và `ExtendedProperty` của bảng và của các cột không nằm trong `keeping`.
    private static func deleteAnnotations(_ db: MetadataDatabase, tableID: Int, keeping: Set<Int>) throws {
        let ids = try db.strings("SELECT ID FROM [Column] WHERE TableID = ?", [.int(Int64(tableID))]).compactMap(Int.init)
        for id in ids where !keeping.contains(id) { try deleteDependents(db, objectID: id) }
        try deleteDependents(db, objectID: tableID)
    }

    private static func deleteDependents(_ db: MetadataDatabase, objectID: Int) throws {
        for dependent in ["Annotation", "ExtendedProperty"] where db.tableExists(dependent) {
            try db.run("DELETE FROM [\(dependent)] WHERE ObjectID = ?", [.int(Int64(objectID))])
        }
    }

    /// Xoá bảng người dùng cùng bảng `H$` của cột (`removeSystemTable` lo từ điển, phân cấp thuộc tính và tệp); trả đường dẫn ABF.
    private static func removeUserTable(_ db: MetadataDatabase, tableID: Int64) throws -> [String] {
        try removeSystemTable(db, tableID: tableID)
    }

    private struct OldColumn {
        var id: Int64, name: String, dataType: Int64, isHidden: Int64, isKey: Int64, summarizeBy: Int64, sortBy: Int64
        var description: String?, displayFolder: String?, dataCategory: String?, lineageTag: String?, formatString: String?
    }

    private static func captureColumns(_ db: MetadataDatabase, tableID: Int) throws -> [OldColumn] {
        try db.strings("SELECT ID FROM [Column] WHERE TableID = ? AND Type IN (1, 4)", [.int(Int64(tableID))]).compactMap(Int64.init).map { id in
            func text(_ field: String) throws -> String? { try db.strings("SELECT \(field) FROM [Column] WHERE ID = ?", [.int(id)]).first }
            func number(_ field: String) throws -> Int64 { try db.int("SELECT \(field) FROM [Column] WHERE ID = ?", [.int(id)]) ?? 0 }
            return OldColumn(id: id, name: try text("COALESCE(ExplicitName, InferredName)") ?? "",
                             dataType: try number("CASE WHEN Type = 4 THEN InferredDataType ELSE ExplicitDataType END"),
                             isHidden: try number("IsHidden"), isKey: try number("IsKey"), summarizeBy: try number("SummarizeBy"),
                             sortBy: try number("SortByColumnID"), description: try text("Description"),
                             displayFolder: try text("DisplayFolder"), dataCategory: try text("DataCategory"),
                             lineageTag: try text("LineageTag"), formatString: try text("FormatString"))
        }
    }

    /// Đưa thuộc tính của cột cùng tên (và của bảng) từ bản cũ sang bản mới: ẩn, mô tả, thư mục hiển thị, nhóm dữ liệu, khoá,
    /// cột sắp xếp (nếu còn), nhãn dòng gốc; định dạng và cách tổng hợp chỉ khi kiểu dữ liệu không đổi (như bản trong bộ nhớ).
    /// Cột cùng tên giữ nguyên ID nên `SortByColumnID` cũ còn đúng khi cột sắp xếp còn.
    private static func restoreProperties(_ db: MetadataDatabase, tableID: Int, old: [OldColumn],
                                          table: (hidden: Int64, description: String?, category: String?, lineage: String?),
                                          now: Int64) throws {
        let current = try db.strings("SELECT ID FROM [Column] WHERE TableID = ? AND Type = 1", [.int(Int64(tableID))]).compactMap(Int64.init)
        for column in old where current.contains(column.id) {
            let sameType = (try db.int("SELECT ExplicitDataType FROM [Column] WHERE ID = ?", [.int(column.id)])) == column.dataType
            var sets = ["IsHidden = ?", "IsKey = ?", "Description = ?", "DisplayFolder = ?", "DataCategory = ?", "LineageTag = COALESCE(?, LineageTag)", "ModifiedTime = ?"]
            var values: [MetadataDatabase.Value] = [.int(column.isHidden), .int(column.isKey), optionalText(column.description),
                                                    optionalText(column.displayFolder), optionalText(column.dataCategory),
                                                    optionalText(column.lineageTag), .int(now)]
            if sameType {
                sets += ["FormatString = ?", "SummarizeBy = ?"]
                values += [optionalText(column.formatString), .int(column.summarizeBy)]
            }
            if column.sortBy != 0, current.contains(column.sortBy) { sets.append("SortByColumnID = ?"); values.append(.int(column.sortBy)) }
            values.append(.int(column.id))
            try db.run("UPDATE [Column] SET \(sets.joined(separator: ", ")) WHERE ID = ?", values)
        }
        try db.run("UPDATE [Table] SET IsHidden = ?, Description = ?, DataCategory = ?, LineageTag = COALESCE(?, LineageTag) WHERE ID = ?",
                   [.int(table.hidden), optionalText(table.description), optionalText(table.category), optionalText(table.lineage), .int(Int64(tableID))])
    }

    /// The edited database as a `metadata.sqlitedb` file.
    public func serialize() throws -> Data {
        try database.serialize()
    }

    /// Windows FILETIME: 100 ns ticks since 1601-01-01 UTC.
    static func fileTimeNow() -> Int64 {
        Int64((Date().timeIntervalSince1970 + 11_644_473_600) * 10_000_000)
    }

    private static func optionalText(_ value: String?) -> MetadataDatabase.Value {
        guard let value, !value.isEmpty else { return .null }
        return .text(value)
    }
}

// MARK: - Phase E: áp `ModelEdit` (specs/009-e-mo-hinh-hoa-luu-t2, QUAN-SAT VM-E1)

extension MetadataWriter {
    /// Áp lần lượt từng thao tác; mỗi thao tác là một giao dịch (lỗi thì cơ sở dữ liệu giữ như trước thao tác đó).
    public mutating func apply(_ edits: ModelEdits) throws {
        for edit in edits.items { try apply(edit) }
    }

    public mutating func apply(_ edit: ModelEdit) throws {
        switch edit {
        case .addMeasure(let measure):
            try addMeasure(measure)
            try transaction { db, now in
                // Desktop cập nhật `Table.ModifiedTime` của bảng chứa khi thêm hoặc xoá measure (VM-E1, VM-E2).
                try db.run("UPDATE [Table] SET ModifiedTime = ? WHERE ID = ?", [.int(now), .int(Int64(try db.userTableID(named: measure.table)))])
                try Self.bumpProperties(db, now)
            }
        case .updateMeasure(let table, let name, let patch):
            try transaction { db, now in try Self.updateMeasure(db, table: table, name: name, patch: patch, now: now) }
        case .deleteMeasure(let table, let name):
            try transaction { db, now in try Self.deleteMeasure(db, table: table, name: name, now: now) }
        case .updateRelationship(let name, let patch):
            try transaction { db, now in try Self.updateRelationship(db, name: name, patch: patch, now: now) }
        case .updateColumn(let table, let name, let patch):
            try transaction { db, now in try Self.updateColumn(db, table: table, name: name, patch: patch, now: now) }
        case .updateTable(let name, let patch):
            try transaction { db, now in
                let id = try db.userTableID(named: name)
                if let renamed = patch.name?.trimmingCharacters(in: .whitespacesAndNewlines), renamed != name {
                    guard !renamed.isEmpty, !renamed.contains("\0") else { throw WriteError.invalid(lt("tên bảng không hợp lệ", "invalid table name")) }
                    let clash = try db.int("SELECT COUNT(*) FROM [Table] WHERE Name = ? COLLATE NOCASE AND ID <> ?",
                                           [.text(renamed), .int(Int64(id))]) ?? 0
                    guard clash == 0 else { throw WriteError.invalid(lt("mô hình đã có bảng tên '\(renamed)'", "the model already has a table named '\(renamed)'")) }
                    try db.run("UPDATE [Table] SET Name = ?, ModifiedTime = ? WHERE ID = ?", [.text(renamed), .int(now), .int(Int64(id))])
                }
                if let hidden = patch.isHidden {
                    try db.run("UPDATE [Table] SET IsHidden = ?, ModifiedTime = ? WHERE ID = ?", [.int(hidden ? 1 : 0), .int(now), .int(Int64(id))])
                }
                let dc = Self.assignment(patch.dataCategory)
                if dc.set {
                    try db.run("UPDATE [Table] SET DataCategory = ?, ModifiedTime = ? WHERE ID = ?", [dc.value, .int(now), .int(Int64(id))])
                }
                try Self.setTableFlags(db, tableID: Int64(id), isPrivate: patch.isPrivate, showAsVariationsOnly: patch.showAsVariationsOnly,
                                       annotations: patch.annotations, now: now)
                guard patch != TablePatch() else { return }
                try Self.bumpProperties(db, now)
            }
        case .addRelationship(let relationship):
            guard let provider = relationshipIndexProvider else { throw WriteError.invalid(lt("thiếu nguồn chỉ mục cho quan hệ mới", "missing index source for the new relationship")) }
            // Một–một: thêm chỉ mục ngược (phía "đến" → dòng phía "từ").
            var directions = [relationship]
            if !relationship.fromMany && !relationship.toMany {
                var reverse = relationship
                (reverse.fromTable, reverse.fromColumn, reverse.toTable, reverse.toColumn) = (relationship.toTable, relationship.toColumn, relationship.fromTable, relationship.fromColumn)
                directions.append(reverse)
            }
            let indexes = try directions.map { direction in
                let index = try provider(direction)
                return RelationshipIndexFiles(records: index.values.count, files: try RelationshipIndex.encode(values: index.values, toRowCount: index.toRowCount))
            }
            var payloads: [ABFPayload] = []
            try transaction { db, now in
                payloads = try Self.addRelationship(db, relationship, indexes: indexes, now: now)
            }
            addedFiles += payloads
        case .addTable(let table):
            try addTable(table)
        case .replaceTable(let name, let table):
            try replaceTable(name, with: table)
        case .dropTable(let name):
            try dropTable(name)
        case .setQuery(let name, let expression, let description, let previousName):
            try setQuery(name: name, expression: expression, description: description, previousName: previousName)
        case .dropQuery(let name):
            try dropQuery(name: name)
        case .addCalculatedColumn(let table, let name, let expression, _):
            try addCalculatedColumn(table: table, name: name, expression: expression)
        case .addCalculatedTable(let name, let expression, let columns):
            try addCalculatedTable(name: name, expression: expression, columns: columns)
        case .updateCalculatedColumn(let table, let name, let expression, _):
            try updateCalculatedColumn(table: table, name: name, expression: expression)
        case .deleteCalculatedColumn(let table, let name):
            try deleteCalculatedColumn(table: table, name: name)
        case .updateCalculatedTable(let name, let expression, let columns):
            try updateCalculatedTable(name: name, expression: expression, columns: columns)
        case .addHierarchy(let hierarchy):
            let nodes = try HierarchyIndex.build(try hierarchyLevels(hierarchy))
            var payloads: [ABFPayload] = []
            try transaction { db, now in payloads = try Self.addHierarchy(db, hierarchy, nodes: nodes, now: now) }
            addedFiles += payloads
        case .dropHierarchy(let table, let name):
            var removed: [String] = []
            try transaction { db, now in removed = try Self.dropHierarchy(db, table: table, name: name, now: now) }
            let alreadyAdded = Set(addedFiles.map(\.path))
            addedFiles.removeAll { removed.contains($0.path) }
            removedFiles += removed.filter { !alreadyAdded.contains($0) }
        case .addVariation(let table, let column, let relationship, let hierarchy):
            try transaction { db, now in
                try Self.addVariation(db, table: table, column: column, relationship: relationship, hierarchy: hierarchy, now: now)
            }
        case .dropVariation(let table, let column):
            try transaction { db, now in try Self.dropVariation(db, table: table, column: column, now: now) }
        case .setModelAnnotation(let name, let value):
            try setModelAnnotation(name: name, value: value)
        case .removeModelAnnotation(let name):
            try transaction { db, now in
                guard (try db.int("SELECT COUNT(*) FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = ?", [.text(name)]) ?? 0) > 0 else {
                    throw WriteError.verificationFailed("model annotation \(name) does not exist")
                }
                try db.run("DELETE FROM Annotation WHERE ObjectType = 1 AND ObjectID = 1 AND Name = ?", [.text(name)])
                try Self.bumpProperties(db, now)
            }
        case .upsertRole(let previousName, let role):
            try transaction { db, now in try Self.upsertRole(db, previousName: previousName, role: role, now: now) }
        case .deleteRole(let name):
            try transaction { db, now in try Self.deleteRole(db, name: name, now: now) }
        case .syncQueryMetadata(let sync):
            try syncQueryMetadata(sync)
        case .upsertCalculationGroup(let previousName, let group):
            try upsertCalculationGroup(previousName: previousName, group: group)
        case .deleteCalculationGroup(let tableName):
            try deleteCalculationGroup(tableName: tableName)
        case .convertLegacyCalculationGroups:
            try convertLegacyCalculationGroups()
        case .setDiscourageImplicitMeasures(let on):
            try transaction { db, now in
                guard db.hasColumn("Model", "DiscourageImplicitMeasures") else {
                    throw WriteError.invalid(lt("file không có cột Model.DiscourageImplicitMeasures", "the file has no Model.DiscourageImplicitMeasures column"))
                }
                if !on, db.tableExists("CalculationGroup"), (try db.int("SELECT COUNT(*) FROM CalculationGroup") ?? 0) > 0 {
                    throw WriteError.invalid(Self.discourageInUse)
                }
                try db.run("UPDATE Model SET DiscourageImplicitMeasures = ?, ModifiedTime = ?", [.int(on ? 1 : 0), .int(now)])
                try Self.bumpProperties(db, now)
            }
        case .deleteRelationship(let name):
            var removed: [String] = []
            try transaction { db, now in removed = try Self.deleteRelationship(db, name: name, now: now) }
            // Tệp vừa thêm trong cùng đợt thì bỏ khỏi danh sách thêm, không cần xoá khỏi ABF.
            let alreadyAdded = Set(addedFiles.map(\.path))
            addedFiles.removeAll { removed.contains($0.path) }
            removedFiles += removed.filter { !alreadyAdded.contains($0) }
        }
    }

    private func transaction(_ body: (MetadataDatabase, Int64) throws -> Void) throws {
        let db = database
        try db.exec("BEGIN IMMEDIATE")
        do {
            try body(db, Self.fileTimeNow())
            try db.exec("COMMIT")
        } catch {
            db.rollbackIfOpen()
            throw error
        }
    }

    /// Desktop cập nhật bốn thuộc tính này ở mọi lần lưu có đổi (QUAN-SAT mục 1 đến 3).
    private static func bumpProperties(_ db: MetadataDatabase, _ now: Int64) throws {
        for property in ["LASTCUBEDATACHANGE", "LASTCUBESCHEMACHANGE", "LASTCOMMITTED", "LASTMETADATACHANGEFORSYNCCOMMITTED"]
        where try db.int("SELECT COUNT(*) FROM DBPROPERTIES WHERE NAME = ?", [.text(property)]) == 1 {
            try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = ?", [.int(now), .text(property)])
        }
    }

    private static func text(_ value: String?) -> MetadataDatabase.Value { optionalText(value) }

    private static func assignment(_ value: Assignment<String>?) -> (set: Bool, value: MetadataDatabase.Value) {
        switch value {
        case .none: (false, .null)
        case .some(.clear): (true, .null)
        case .some(.set(let text)): (true, optionalText(text))
        }
    }

    private static func measureID(_ db: MetadataDatabase, table: String, name: String) throws -> Int {
        let ids = try db.strings("""
            SELECT m.ID FROM Measure m JOIN [Table] t ON t.ID = m.TableID
            WHERE t.Name = ? COLLATE NOCASE AND t.SystemFlags IN (0, 2) AND m.Name = ?
            """, [.text(table), .text(name)])
        guard ids.count == 1, let id = Int(ids[0]) else { throw WriteError.invalid(lt("không có measure \(table)[\(name)]", "there is no measure \(table)[\(name)]")) }
        return id
    }

    private static func updateMeasure(_ db: MetadataDatabase, table: String, name: String, patch: MeasurePatch, now: Int64) throws {
        let id = try measureID(db, table: table, name: name)
        let tableID = try db.userTableID(named: table)
        var sets: [String] = []
        var values: [MetadataDatabase.Value] = []
        if let renamed = patch.name?.trimmingCharacters(in: .whitespacesAndNewlines), renamed != name {
            guard !renamed.isEmpty, !renamed.contains("\0") else { throw WriteError.invalid(lt("tên measure không hợp lệ", "invalid measure name")) }
            let clash = try db.int("SELECT COUNT(*) FROM Measure WHERE TableID = ? AND Name = ? COLLATE NOCASE AND ID <> ?",
                                   [.int(Int64(tableID)), .text(renamed), .int(Int64(id))]) ?? 0
            guard clash == 0, try !db.columnNameExists(renamed, tableID: tableID) else {
                throw WriteError.invalid(lt("bảng '\(table)' đã có mục tên '\(renamed)'", "table '\(table)' already has an item named '\(renamed)'"))
            }
            sets.append("Name = ?"); values.append(.text(renamed))
        }
        if let expression = patch.expression?.trimmingCharacters(in: .whitespacesAndNewlines) {
            guard !expression.isEmpty, !expression.contains("\0") else { throw WriteError.invalid(lt("biểu thức không hợp lệ", "invalid expression")) }
            sets.append("Expression = ?"); values.append(.text(expression))
        }
        for (column, value) in [("FormatString", assignment(patch.formatString)), ("DisplayFolder", assignment(patch.displayFolder)),
                                ("Description", assignment(patch.description))] where value.set {
            sets.append("\(column) = ?"); values.append(value.value)
        }
        if let hidden = patch.isHidden { sets.append("IsHidden = ?"); values.append(.int(hidden ? 1 : 0)) }
        if let type = patch.dataType {
            guard type != .automatic, type != .unknown else { throw WriteError.invalid(lt("kiểu dữ liệu measure không hợp lệ", "invalid measure data type")) }
            sets.append("DataType = ?"); values.append(.int(Int64(type.rawValue)))
        }
        guard !sets.isEmpty else { return }
        sets.append("ModifiedTime = ?"); values.append(.int(now))
        values.append(.int(Int64(id)))
        try db.run("UPDATE Measure SET \(sets.joined(separator: ", ")) WHERE ID = ?", values)
        try bumpProperties(db, now)
    }

    /// Xoá measure cùng các dòng phụ thuộc (ID dùng chung toàn cơ sở dữ liệu nên `ObjectID` không nhầm loại).
    private static func deleteMeasure(_ db: MetadataDatabase, table: String, name: String, now: Int64) throws {
        let id = try measureID(db, table: table, name: name)
        if (try db.int("SELECT KPIID FROM Measure WHERE ID = ?", [.int(Int64(id))]) ?? 0) != 0 {
            throw WriteError.invalid(lt("measure '\(name)' có KPI, chưa hỗ trợ xoá", "measure '\(name)' has a KPI; deleting it isn't supported yet"))
        }
        if db.tableExists("Model"), (try db.int("SELECT COUNT(*) FROM Model WHERE DefaultMeasureID = ?", [.int(Int64(id))]) ?? 0) > 0 {
            throw WriteError.invalid(lt("measure '\(name)' là measure mặc định của mô hình", "measure '\(name)' is the model's default measure"))
        }
        for dependent in ["Annotation", "ExtendedProperty", "FormatStringDefinition", "DetailRowsDefinition", "ChangedProperty",
                          "ObjectTranslation", "PackageObjectReference", "ExcludedArtifact"] where db.tableExists(dependent) {
            try db.run("DELETE FROM [\(dependent)] WHERE ObjectID = ?", [.int(Int64(id))])
        }
        if db.tableExists("PerspectiveMeasure") { try db.run("DELETE FROM PerspectiveMeasure WHERE MeasureID = ?", [.int(Int64(id))]) }
        let tableID = try db.int("SELECT TableID FROM Measure WHERE ID = ?", [.int(Int64(id))]) ?? 0
        try db.run("DELETE FROM Measure WHERE ID = ?", [.int(Int64(id))])
        try db.run("UPDATE [Table] SET ModifiedTime = ? WHERE ID = ?", [.int(now), .int(tableID)])
        try bumpProperties(db, now)
    }

    private static func updateRelationship(_ db: MetadataDatabase, name: String, patch: RelationshipPatch, now: Int64) throws {
        guard (try db.int("SELECT COUNT(*) FROM Relationship WHERE Name = ?", [.text(name)]) ?? 0) == 1 else {
            throw WriteError.invalid(lt("không có quan hệ \(name)", "there is no relationship \(name)"))
        }
        var sets: [String] = []
        var values: [MetadataDatabase.Value] = []
        if let active = patch.isActive { sets.append("IsActive = ?"); values.append(.int(active ? 1 : 0)) }
        if let behavior = patch.crossFilteringBehavior {
            guard behavior == 1 || behavior == 2 else { throw WriteError.invalid(lt("hướng lọc chéo phải là 1 hoặc 2", "the cross-filter direction must be 1 or 2")) }
            sets.append("CrossFilteringBehavior = ?"); values.append(.int(Int64(behavior)))
        }
        guard !sets.isEmpty else { return }
        sets.append("ModifiedTime = ?"); values.append(.int(now))
        values.append(.text(name))
        try db.run("UPDATE Relationship SET \(sets.joined(separator: ", ")) WHERE Name = ?", values)
        try bumpProperties(db, now)
    }

    /// Chỉ mục một chiều của quan hệ: số mục cột `INDEX` (ba mã dành riêng cộng số mục từ điển cột được chỉ mục) và hai tệp.
    struct RelationshipIndexFiles {
        var records: Int
        var files: (idf: Data, meta: Data)
    }

    /// Thêm quan hệ đúng như Desktop ghi (QUAN-SAT VM-E3): dòng `Relationship`, `RelationshipStorage`, `RelationshipIndexStorage`, bảng hệ
    /// thống ẩn `R$…` cùng mọi dòng lưu trữ của nó, và hai tệp ABF `.idf`/`.idfmeta`. Nhiều–một: một chỉ mục (cột phía nhiều → dòng phía
    /// một). Một–một (T066, `w8.3.pbix`): thêm chỉ mục ngược (cột phía "đến" → dòng phía "từ") ở `RelationshipStorage2ID`, mỗi chỉ mục một
    /// bảng `R$<bảng được chỉ mục>$…`. Trả các tệp ABF mới.
    private static func addRelationship(_ db: MetadataDatabase, _ new: NewRelationship, indexes: [RelationshipIndexFiles],
                                        now: Int64) throws -> [ABFPayload] {
        let oneToOne = !new.fromMany && !new.toMany
        guard (new.fromMany && !new.toMany) || oneToOne else { throw WriteError.invalid(lt("chỉ ghi được quan hệ nhiều-một hoặc một-một", "only many-to-one or one-to-one relationships can be written")) }
        guard indexes.count == (oneToOne ? 2 : 1) else { throw WriteError.invalid(lt("số chỉ mục quan hệ không đúng", "the number of relationship indexes is wrong")) }
        let fromTable = try db.userTableID(named: new.fromTable), toTable = try db.userTableID(named: new.toTable)
        let fromColumn = try columnID(db, table: new.fromTable, name: new.fromColumn)
        let toColumn = try columnID(db, table: new.toTable, name: new.toColumn)
        guard (try db.int("SELECT COUNT(*) FROM Relationship WHERE Name = ?", [.text(new.name)]) ?? 0) == 0 else {
            throw WriteError.invalid(lt("đã có quan hệ \(new.name)", "relationship \(new.name) already exists"))
        }
        let stored = try db.storedMaxID(), actual = try db.actualMaxID()
        guard stored >= actual else { throw WriteError.verificationFailed(lt("DBPROPERTIES.MAXID là \(stored) nhưng ID lớn nhất là \(actual)", "DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)")) }
        func storageName(_ table: Int, _ name: String) throws -> String {
            guard let value = try db.strings("SELECT Name FROM TableStorage WHERE TableID = ?", [.int(Int64(table))]).first else {
                throw WriteError.invalid(lt("bảng \(name) không có TableStorage", "table \(name) has no TableStorage"))
            }
            return value
        }
        let indexedTables = [(fromTable, new.fromTable)] + (oneToOne ? [(toTable, new.toTable)] : [])
        let storageNames = try indexedTables.map { try storageName($0.0, $0.1) }
        guard let modelID = try db.int("SELECT MIN(ID) FROM Model") else { throw WriteError.invalid(lt("không có dòng Model", "there is no Model row")) }

        // Thứ tự cấp ID: quan hệ, từng cặp lưu trữ quan hệ + lưu trữ chỉ mục, rồi mỗi bảng R$ với các dòng lưu trữ của nó.
        var next = stored + 1
        func take() -> Int64 { defer { next += 1 }; return Int64(next) }
        let relID = take()
        let storageIDs = indexes.map { _ in (relStorageID: take(), indexStorageID: take()) }
        // Desktop thay cả `-` và `_` bằng khoảng trắng (`AutoDetected_…` → `AutoDetected …`, `w8.3.pbix`).
        let guidSpaces = new.name.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        let refreshedNever: Int64 = 31_240_512_000_000_000

        try db.run("""
            INSERT INTO Relationship (ID, ModelID, Name, IsActive, Type, CrossFilteringBehavior, JoinOnDateBehavior,
                RelyOnReferentialIntegrity, FromTableID, FromColumnID, FromCardinality, ToTableID, ToColumnID, ToCardinality,
                State, RelationshipStorageID, RelationshipStorage2ID, ModifiedTime, RefreshedTime, SecurityFilteringBehavior)
            VALUES (?, ?, ?, ?, 1, ?, ?, 0, ?, ?, ?, ?, ?, 1, 1, ?, ?, ?, ?, 1)
            """, [.int(relID), .int(Int64(modelID)), .text(new.name), .int(new.isActive ? 1 : 0), .int(Int64(new.crossFilteringBehavior)),
                  .int(Int64(new.joinOnDateBehavior)),
                  .int(Int64(fromTable)), .int(Int64(fromColumn)), .int(new.fromMany ? 2 : 1), .int(Int64(toTable)), .int(Int64(toColumn)),
                  .int(storageIDs[0].relStorageID), .int(storageIDs.count > 1 ? storageIDs[1].relStorageID : 0),
                  .int(now), .int(now)])
        var payloads: [ABFPayload] = []
        for (k, index) in indexes.enumerated() {
            let (relStorageID, indexStorageID) = storageIDs[k]
            let records = index.records
            // Quan hệ chỉ so phần ngày (bảng ngày cục bộ) có `DefinitionType` 2, quan hệ thường 0 (f11).
            try db.run("INSERT INTO RelationshipStorage (ID, RelationshipID, Name, DefinitionType, Cardinality, Flags, RelationshipIndexStorageID) VALUES (?, ?, ?, ?, 0, 0, ?)",
                       [.int(relStorageID), .int(relID), .text("\(guidSpaces) (\(relID))"), .int(new.joinOnDateBehavior == 2 ? 2 : 0), .int(indexStorageID)])
            let tableID = take(), tableStorageID = take(), tableFolderID = take(), partitionID = take(), partitionStorageID = take()
            let partitionFolderID = take(), segmentMapID = take(), columnID = take(), columnStorageID = take(), dictionaryID = take()
            let columnPartitionID = take(), segmentID = take(), idfFileID = take(), metaFileID = take()
            try db.run("INSERT INTO RelationshipIndexStorage (ID, RelationshipStorageID, IndexType, Flags, RecordCount, SecondaryRecordCount, StorageFolderID, StorageFileID, SystemTableID, SecondarySystemTableID) VALUES (?, ?, 1, 0, ?, 0, 0, 0, ?, 0)",
                       [.int(indexStorageID), .int(relStorageID), .int(Int64(records)), .int(tableID)])
            let tableName = "R$\(storageNames[k])$\(guidSpaces) (\(relID))"
            let tableFolder = "\(tableName)$(\(tableID)).tbl"
            let partitionFolder = "\(tableFolder)\\\(partitionID).prt"
            let fileBase = "0.\(tableName).INDEX.0"

            // Bảng hệ thống ẩn R$ (SystemFlags 1, IsHidden 1, ModelID 0) và cột INDEX.
            try db.run("""
                INSERT INTO StorageFolder (ID, OwnerID, OwnerType, Path) VALUES (?, ?, 18, ?)
                """, [.int(tableFolderID), .int(tableStorageID), .text(tableFolder)])
            try db.run("INSERT INTO TableStorage (ID, TableID, Name, Version, Settings, RIViolationCount, StorageFolderID) VALUES (?, ?, ?, 0, 2, 0, ?)",
                       [.int(tableStorageID), .int(tableID), .text(tableName), .int(tableFolderID)])
            try db.run("""
                INSERT INTO [Table] (ID, ModelID, Name, DataCategory, Description, IsHidden, TableStorageID, ModifiedTime,
                    StructureModifiedTime, SystemFlags, ShowAsVariationsOnly, IsPrivate, DefaultDetailRowsDefinitionID,
                    AlternateSourcePrecedence, RefreshPolicyID, CalculationGroupID, ExcludeFromModelRefresh, LineageTag,
                    SourceLineageTag, SystemManaged, ExcludeFromAutomaticAggregations, DirectLakeIndexingBehavior)
                VALUES (?, 0, ?, NULL, NULL, 1, ?, ?, ?, 1, 0, 0, 0, 0, 0, 0, 0, NULL, NULL, 0, 0, 3)
                """, [.int(tableID), .text(tableName), .int(tableStorageID), .int(now), .int(now)])
            try db.run("""
                INSERT INTO StorageFolder (ID, OwnerID, OwnerType, Path) VALUES (?, ?, 20, ?)
                """, [.int(partitionFolderID), .int(partitionStorageID), .text(partitionFolder)])
            try db.run("INSERT INTO PartitionStorage (ID, PartitionID, Name, StoragePosition, SegmentMapStorageID, DataObjectId, StorageFolderID, DeltaTableMetadataStorageID) VALUES (?, ?, ?, 0, ?, 0, ?, 0)",
                       [.int(partitionStorageID), .int(partitionID), .text(tableName), .int(segmentMapID), .int(partitionFolderID)])
            try db.run("INSERT INTO SegmentMapStorage (ID, PartitionStorageID, Type, RecordCount, SegmentCount, RecordsPerSegment) VALUES (?, ?, 3, ?, 1, ?)",
                       [.int(segmentMapID), .int(partitionStorageID), .int(Int64(records)), .int(Int64(records))])
            try db.run("""
                INSERT INTO Partition (ID, TableID, Name, Description, DataSourceID, QueryDefinition, State, Type, PartitionStorageID,
                    Mode, DataView, ModifiedTime, RefreshedTime, SystemFlags, ErrorMessage, RetainDataTillForceCalculate, RangeStart,
                    RangeEnd, RangeGranularity, RefreshBookmark, QueryGroupID, ExpressionSourceID, MAttributes,
                    DataCoverageDefinitionID, SchemaName)
                VALUES (?, ?, ?, NULL, 0, NULL, 1, 3, ?, 2, 3, ?, ?, 1, NULL, 0, 0.0, 0.0, -1, NULL, 0, 0, NULL, 0, NULL)
                """, [.int(partitionID), .int(tableID), .text(tableName), .int(partitionStorageID), .int(now), .int(refreshedNever)])
            try db.run("""
                INSERT INTO [Column] (ID, TableID, ExplicitName, InferredName, ExplicitDataType, InferredDataType, DataCategory, Description,
                    IsHidden, State, IsUnique, IsKey, IsNullable, Alignment, TableDetailPosition, IsDefaultLabel, IsDefaultImage, SummarizeBy,
                    ColumnStorageID, Type, SourceColumn, ColumnOriginID, Expression, FormatString, IsAvailableInMDX, SortByColumnID,
                    AttributeHierarchyID, ModifiedTime, StructureModifiedTime, RefreshedTime, SystemFlags, KeepUniqueRows, DisplayOrdinal,
                    ErrorMessage, SourceProviderType, DisplayFolder, EncodingHint, RelatedColumnDetailsID, AlternateOfID, LineageTag,
                    SourceLineageTag, ExpressionContext, StringIndexingBehavior, FullTextIndexingBehavior\(db.columnIndexColumns))
                VALUES (?, ?, 'INDEX', NULL, 6, 19, NULL, NULL, 0, 1, 0, 0, 1, 1, -1, 0, 0, 1, ?, 1, NULL, 0, NULL, NULL, 1, 0, 0, ?, ?, ?,
                        1, 0, 0, NULL, NULL, NULL, 0, 0, 0, NULL, NULL, 1, 1, 0\(db.columnIndexValues))
                """, [.int(columnID), .int(tableID), .int(columnStorageID), .int(now), .int(now), .int(refreshedNever)])
            try db.run("""
                INSERT INTO ColumnStorage (ID, ColumnID, Name, StoragePosition, DictionaryStorageID, Settings, ColumnFlags, Collation, OrderByColumn,
                    Locale, BinaryCharacters, Statistics_DistinctStates, Statistics_MinDataID, Statistics_MaxDataID,
                    Statistics_OriginalMinSegmentDataID, Statistics_RLESortOrder, Statistics_RowCount, Statistics_HasNulls, Statistics_RLERuns,
                    Statistics_OthersRLERuns, Statistics_Usage, Statistics_DBType, Statistics_XMType, Statistics_CompressionType,
                    Statistics_CompressionParam, Statistics_EncodingHint, IsDeltaPartitionColumn, DeltaColumnMappingPhysicalName,
                    DeltaColumnMappingId, FramedSourceColumn, DeltaColumnPrimitiveType, DeltaTableColumnStorageID, StringIndexStorageID,
                    ColumnIndexStorageID\(db.fullTextColumn))
                VALUES (?, ?, 'INDEX', 0, ?, 3, 0, NULL, NULL, 0, 0, 1, 2, 2, 2, -1, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, NULL, -1, NULL, 0, 0, 0, 0\(db.fullTextValue("NULL")))
                """, [.int(columnStorageID), .int(columnID), .int(dictionaryID)])
            try db.run("INSERT INTO DictionaryStorage (ID, ColumnStorageID, Type, DataType, DataVersion, BaseId, Magnitude, LastId, IsNullable, IsUnique, IsOperatingOn32, DictionaryFlags, StorageFileID, Size) VALUES (?, ?, 0, 19, 0, 0, 0.0, 0, 0, 0, 0, 0, 0, 0)",
                       [.int(dictionaryID), .int(columnStorageID)])
            try db.run("INSERT INTO ColumnPartitionStorage (ID, ColumnStorageID, PartitionStorageID, DataVersion, State, SegmentStorageID, StorageFileID) VALUES (?, ?, ?, 0, 3, ?, ?)",
                       [.int(columnPartitionID), .int(columnStorageID), .int(partitionStorageID), .int(segmentID), .int(idfFileID)])
            try db.run("INSERT INTO SegmentStorage (ID, ColumnPartitionStorageID, SegmentCount, StorageFileID) VALUES (?, ?, 1, ?)",
                       [.int(segmentID), .int(columnPartitionID), .int(metaFileID)])
            try db.run("INSERT INTO StorageFile (ID, OwnerID, OwnerType, StorageFolderID, FileName) VALUES (?, ?, 23, ?, ?)",
                       [.int(idfFileID), .int(columnPartitionID), .int(partitionFolderID), .text("\(fileBase).idf")])
            try db.run("INSERT INTO StorageFile (ID, OwnerID, OwnerType, StorageFolderID, FileName) VALUES (?, ?, 24, ?, ?)",
                       [.int(metaFileID), .int(segmentID), .int(partitionFolderID), .text("\(fileBase).idfmeta")])

            payloads += [ABFPayload(path: "\(partitionFolder)\\\(fileBase).idf", data: index.files.idf),
                         ABFPayload(path: "\(partitionFolder)\\\(fileBase).idfmeta", data: index.files.meta)]
        }

        // Bảng được chỉ mục tăng phiên bản lưu trữ (Desktop: Version 9 → 10), mô hình và bốn DBPROPERTIES đổi thời gian.
        for (table, _) in indexedTables {
            try db.run("UPDATE TableStorage SET Version = Version + 1 WHERE TableID = ?", [.int(Int64(table))])
        }
        try db.run("UPDATE Model SET ModifiedTime = ?", [.int(now)])
        try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(Int64(next - 1))])
        try bumpProperties(db, now)
        return payloads
    }

    /// Xoá quan hệ cùng bảng `R$` của nó (mọi dòng lưu trữ). Trả đường dẫn các tệp ABF cần xoá.
    private static func deleteRelationship(_ db: MetadataDatabase, name: String, now: Int64) throws -> [String] {
        let ids = try db.strings("SELECT ID FROM Relationship WHERE Name = ?", [.text(name)])
        guard ids.count == 1, let id = Int64(ids[0]) else { throw WriteError.invalid(lt("không có quan hệ \(name)", "there is no relationship \(name)")) }
        if db.tableExists("Variation"), (try db.int("SELECT COUNT(*) FROM Variation WHERE RelationshipID = ?", [.int(id)]) ?? 0) > 0 {
            throw WriteError.invalid(lt("quan hệ \(name) đang được một variation dùng; bỏ variation trước", "relationship \(name) is used by a variation; remove the variation first"))
        }
        var files: [String] = []
        for storage in try db.strings("SELECT ID FROM RelationshipStorage WHERE RelationshipID = ?", [.int(id)]) {
            guard let storageID = Int64(storage) else { continue }
            for index in try db.strings("SELECT SystemTableID FROM RelationshipIndexStorage WHERE RelationshipStorageID = ?", [.int(storageID)]) {
                if let tableID = Int64(index), tableID != 0 { files += try removeSystemTable(db, tableID: tableID) }
            }
            try db.run("DELETE FROM RelationshipIndexStorage WHERE RelationshipStorageID = ?", [.int(storageID)])
            try db.run("DELETE FROM RelationshipStorage WHERE ID = ?", [.int(storageID)])
        }
        for dependent in ["Annotation", "ExtendedProperty"] where db.tableExists(dependent) {
            try db.run("DELETE FROM [\(dependent)] WHERE ObjectID = ?", [.int(id)])
        }
        try db.run("DELETE FROM Relationship WHERE ID = ?", [.int(id)])
        try bumpProperties(db, now)
        return files
    }

    /// Thêm phân cấp người dùng như Desktop 2.159 ghi (T030; `vm-f11/f11-desktop.pbix`, Nhom6): dòng `Hierarchy`, các `Level`,
    /// `HierarchyStorage` (LevelDefinition, StructureType), chú thích (ObjectType 9), bảng hệ thống ẩn `U$…` với bốn cột và tệp của chúng.
    private static func addHierarchy(_ db: MetadataDatabase, _ new: NewHierarchy, nodes: HierarchyIndex.Nodes, now: Int64) throws -> [ABFPayload] {
        guard !new.levels.isEmpty, nodes.levelStarts.count == new.levels.count else { throw WriteError.invalid(lt("phân cấp \(new.name) không có cấp", "hierarchy \(new.name) has no levels")) }
        guard !new.name.trimmingCharacters(in: .whitespaces).isEmpty else { throw WriteError.invalid(lt("tên phân cấp trống", "the hierarchy name is empty")) }
        let tableID = Int64(try db.userTableID(named: new.table))
        guard (try db.int("SELECT COUNT(*) FROM Hierarchy WHERE TableID = ? AND Name = ? COLLATE NOCASE", [.int(tableID), .text(new.name)]) ?? 0) == 0 else {
            throw WriteError.invalid(lt("bảng \(new.table) đã có phân cấp \(new.name)", "table \(new.table) already has a hierarchy \(new.name)"))
        }
        let levelColumns = try new.levels.map { Int64(try columnID(db, table: new.table, name: $0.column)) }
        let storageNames = try levelColumns.map { id in
            guard let name = try db.strings("SELECT Name FROM ColumnStorage WHERE ColumnID = ?", [.int(id)]).first else {
                throw WriteError.invalid(lt("cột cấp \(id) của \(new.table) không có ColumnStorage", "level column \(id) of \(new.table) has no ColumnStorage"))
            }
            return name
        }
        guard let tableStorageName = try db.strings("SELECT Name FROM TableStorage WHERE TableID = ?", [.int(tableID)]).first else {
            throw WriteError.invalid(lt("bảng \(new.table) không có TableStorage", "table \(new.table) has no TableStorage"))
        }
        let stored = try db.storedMaxID(), actual = try db.actualMaxID()
        guard stored >= actual else { throw WriteError.verificationFailed(lt("DBPROPERTIES.MAXID là \(stored) nhưng ID lớn nhất là \(actual)", "DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)")) }

        var next = stored + 1
        func take() -> Int64 { defer { next += 1 }; return Int64(next) }
        let hierarchyID = take()
        let levelIDs = new.levels.map { _ in take() }
        let storageID = take()
        let annotationIDs = new.annotations.keys.sorted().map { ($0, take()) }
        let systemID = take(), tableStorageID = take(), tableFolderID = take(), partitionID = take(), partitionStorageID = take()
        let partitionFolderID = take(), segmentMapID = take()

        // [SUY ĐOÁN] tên lưu trữ của phân cấp đổi `-`, `_` thành dấu cách như tên bảng và cột.
        let storageName = new.name.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ") + " (\(hierarchyID))"
        let systemName = "U$\(tableStorageName)$\(storageName)"
        let tableFolder = "\(systemName)$(\(systemID)).tbl"
        let partitionFolder = "\(tableFolder)\\\(partitionID).prt"
        let refreshedNever: Int64 = 31_240_512_000_000_000

        try db.run("""
            INSERT INTO Hierarchy (ID, TableID, Name, Description, IsHidden, State, HierarchyStorageID, ModifiedTime, StructureModifiedTime,
                RefreshedTime, DisplayFolder, HideMembers, LineageTag, SourceLineageTag)
            VALUES (?, ?, ?, NULL, ?, 1, ?, ?, ?, ?, NULL, 0, ?, NULL)
            """, [.int(hierarchyID), .int(tableID), .text(new.name), .int(new.isHidden ? 1 : 0), .int(storageID), .int(now), .int(now), .int(now),
                  .text(UUID().uuidString.lowercased())])
        for (ordinal, (level, id)) in zip(new.levels, levelIDs).enumerated() {
            try db.run("""
                INSERT INTO Level (ID, HierarchyID, Ordinal, Name, Description, ColumnID, ModifiedTime, LineageTag, SourceLineageTag)
                VALUES (?, ?, ?, ?, NULL, ?, ?, ?, NULL)
                """, [.int(id), .int(hierarchyID), .int(Int64(ordinal)), .text(level.name), .int(levelColumns[ordinal]), .int(now),
                      .text(UUID().uuidString.lowercased())])
        }
        try db.run("""
            INSERT INTO HierarchyStorage (ID, HierarchyID, Name, LevelDefinition, MaterializationType, StructureType, SystemTableID)
            VALUES (?, ?, ?, ?, 0, ?, ?)
            """, [.int(storageID), .int(hierarchyID), .text(storageName),
                  .text(HierarchyIndex.levelDefinition(storageNames, starts: nodes.levelStarts)), .int(Int64(nodes.structureType)), .int(systemID)])
        for (name, id) in annotationIDs {
            try db.run("INSERT INTO Annotation (ID, ObjectID, ObjectType, Name, Value, ModifiedTime) VALUES (?, ?, 9, ?, ?, ?)",
                       [.int(id), .int(hierarchyID), .text(name), .text(new.annotations[name] ?? ""), .int(now)])
        }

        // Bảng hệ thống ẩn U$ (TableStorage Version 0, Settings 5; phân vùng một đoạn, SegmentMapStorage Type 3).
        try db.run("INSERT INTO StorageFolder (ID, OwnerID, OwnerType, Path) VALUES (?, ?, 18, ?)",
                   [.int(tableFolderID), .int(tableStorageID), .text(tableFolder)])
        try db.run("INSERT INTO TableStorage (ID, TableID, Name, Version, Settings, RIViolationCount, StorageFolderID) VALUES (?, ?, ?, 0, 5, 0, ?)",
                   [.int(tableStorageID), .int(systemID), .text(systemName), .int(tableFolderID)])
        try db.run("""
            INSERT INTO [Table] (ID, ModelID, Name, DataCategory, Description, IsHidden, TableStorageID, ModifiedTime,
                StructureModifiedTime, SystemFlags, ShowAsVariationsOnly, IsPrivate, DefaultDetailRowsDefinitionID,
                AlternateSourcePrecedence, RefreshPolicyID, CalculationGroupID, ExcludeFromModelRefresh, LineageTag,
                SourceLineageTag, SystemManaged, ExcludeFromAutomaticAggregations, DirectLakeIndexingBehavior)
            VALUES (?, 0, ?, NULL, NULL, 1, ?, ?, ?, 1, 0, 0, 0, 0, 0, 0, 0, NULL, NULL, 0, 0, 3)
            """, [.int(systemID), .text(systemName), .int(tableStorageID), .int(now), .int(now)])
        try db.run("INSERT INTO StorageFolder (ID, OwnerID, OwnerType, Path) VALUES (?, ?, 20, ?)",
                   [.int(partitionFolderID), .int(partitionStorageID), .text(partitionFolder)])
        try db.run("INSERT INTO PartitionStorage (ID, PartitionID, Name, StoragePosition, SegmentMapStorageID, DataObjectId, StorageFolderID, DeltaTableMetadataStorageID) VALUES (?, ?, ?, 0, ?, 0, ?, 0)",
                   [.int(partitionStorageID), .int(partitionID), .text(systemName), .int(segmentMapID), .int(partitionFolderID)])
        try db.run("INSERT INTO SegmentMapStorage (ID, PartitionStorageID, Type, RecordCount, SegmentCount, RecordsPerSegment) VALUES (?, ?, 3, ?, 1, ?)",
                   [.int(segmentMapID), .int(partitionStorageID), .int(Int64(nodes.count)), .int(Int64(nodes.count))])
        try db.run("""
            INSERT INTO Partition (ID, TableID, Name, Description, DataSourceID, QueryDefinition, State, Type, PartitionStorageID,
                Mode, DataView, ModifiedTime, RefreshedTime, SystemFlags, ErrorMessage, RetainDataTillForceCalculate, RangeStart,
                RangeEnd, RangeGranularity, RefreshBookmark, QueryGroupID, ExpressionSourceID, MAttributes,
                DataCoverageDefinitionID, SchemaName)
            VALUES (?, ?, ?, NULL, 0, NULL, 1, 3, ?, 2, 3, ?, ?, 1, NULL, 0, 0.0, 0.0, -1, NULL, 0, 0, NULL, 0, NULL)
            """, [.int(partitionID), .int(systemID), .text(systemName), .int(partitionStorageID), .int(now), .int(refreshedNever)])

        var payloads: [ABFPayload] = []
        for (position, file) in HierarchyIndex.encode(nodes).enumerated() {
            let columnID = take(), columnStorageID = take(), dictionaryID = take(), columnPartitionID = take(), segmentID = take()
            let idfFileID = take(), metaFileID = take()
            let settings = HierarchyIndex.columns[position].settings
            let fileBase = "0.\(systemName).\(file.column).0"
            try db.run("""
                INSERT INTO [Column] (ID, TableID, ExplicitName, InferredName, ExplicitDataType, InferredDataType, DataCategory, Description,
                    IsHidden, State, IsUnique, IsKey, IsNullable, Alignment, TableDetailPosition, IsDefaultLabel, IsDefaultImage, SummarizeBy,
                    ColumnStorageID, Type, SourceColumn, ColumnOriginID, Expression, FormatString, IsAvailableInMDX, SortByColumnID,
                    AttributeHierarchyID, ModifiedTime, StructureModifiedTime, RefreshedTime, SystemFlags, KeepUniqueRows, DisplayOrdinal,
                    ErrorMessage, SourceProviderType, DisplayFolder, EncodingHint, RelatedColumnDetailsID, AlternateOfID, LineageTag,
                    SourceLineageTag, ExpressionContext, StringIndexingBehavior, FullTextIndexingBehavior\(db.columnIndexColumns))
                VALUES (?, ?, ?, NULL, 6, 19, NULL, NULL, 0, 1, 0, 0, 1, 1, -1, 0, 0, 1, ?, 1, NULL, 0, NULL, NULL, 1, 0, 0, ?, ?, ?,
                        1, 0, 0, NULL, NULL, NULL, 0, 0, 0, NULL, NULL, 1, 1, 0\(db.columnIndexValues))
                """, [.int(columnID), .int(systemID), .text(file.column), .int(columnStorageID), .int(now), .int(now), .int(refreshedNever)])
            try db.run("""
                INSERT INTO ColumnStorage (ID, ColumnID, Name, StoragePosition, DictionaryStorageID, Settings, ColumnFlags, Collation, OrderByColumn,
                    Locale, BinaryCharacters, Statistics_DistinctStates, Statistics_MinDataID, Statistics_MaxDataID,
                    Statistics_OriginalMinSegmentDataID, Statistics_RLESortOrder, Statistics_RowCount, Statistics_HasNulls, Statistics_RLERuns,
                    Statistics_OthersRLERuns, Statistics_Usage, Statistics_DBType, Statistics_XMType, Statistics_CompressionType,
                    Statistics_CompressionParam, Statistics_EncodingHint, IsDeltaPartitionColumn, DeltaColumnMappingPhysicalName,
                    DeltaColumnMappingId, FramedSourceColumn, DeltaColumnPrimitiveType, DeltaTableColumnStorageID, StringIndexStorageID,
                    ColumnIndexStorageID\(db.fullTextColumn))
                VALUES (?, ?, ?, ?, ?, ?, 0, NULL, NULL, 0, 10240, 1, 2, 2, 2, -1, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, NULL, -1, NULL, 0, 0, 0, 0\(db.fullTextValue("0")))
                """, [.int(columnStorageID), .int(columnID), .text(file.column), .int(Int64(position)), .int(dictionaryID), .int(settings)])
            try db.run("INSERT INTO DictionaryStorage (ID, ColumnStorageID, Type, DataType, DataVersion, BaseId, Magnitude, LastId, IsNullable, IsUnique, IsOperatingOn32, DictionaryFlags, StorageFileID, Size) VALUES (?, ?, 0, 19, 0, 0, 0.0, 0, 0, 0, 0, 0, 0, 0)",
                       [.int(dictionaryID), .int(columnStorageID)])
            try db.run("INSERT INTO ColumnPartitionStorage (ID, ColumnStorageID, PartitionStorageID, DataVersion, State, SegmentStorageID, StorageFileID) VALUES (?, ?, ?, 0, 3, ?, ?)",
                       [.int(columnPartitionID), .int(columnStorageID), .int(partitionStorageID), .int(segmentID), .int(idfFileID)])
            try db.run("INSERT INTO SegmentStorage (ID, ColumnPartitionStorageID, SegmentCount, StorageFileID) VALUES (?, ?, 1, ?)",
                       [.int(segmentID), .int(columnPartitionID), .int(metaFileID)])
            try db.run("INSERT INTO StorageFile (ID, OwnerID, OwnerType, StorageFolderID, FileName) VALUES (?, ?, 23, ?, ?)",
                       [.int(idfFileID), .int(columnPartitionID), .int(partitionFolderID), .text("\(fileBase).idf")])
            try db.run("INSERT INTO StorageFile (ID, OwnerID, OwnerType, StorageFolderID, FileName) VALUES (?, ?, 24, ?, ?)",
                       [.int(metaFileID), .int(segmentID), .int(partitionFolderID), .text("\(fileBase).idfmeta")])
            payloads.append(ABFPayload(path: "\(partitionFolder)\\\(fileBase).idf", data: file.idf))
            payloads.append(ABFPayload(path: "\(partitionFolder)\\\(fileBase).idfmeta", data: file.meta))
        }

        try db.run("UPDATE [Table] SET ModifiedTime = ?, StructureModifiedTime = ? WHERE ID = ?", [.int(now), .int(now), .int(tableID)])
        try db.run("UPDATE Model SET ModifiedTime = ?", [.int(now)])
        try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(Int64(next - 1))])
        try bumpProperties(db, now)
        return payloads
    }

    /// Xoá phân cấp cùng các `Level`, `HierarchyStorage`, chú thích và bảng `U$`. Phân cấp còn được `Variation` dùng thì từ chối (bỏ variation trước).
    /// Trả đường dẫn ABF các tệp của `U$`.
    private static func dropHierarchy(_ db: MetadataDatabase, table: String, name: String, now: Int64) throws -> [String] {
        let tableID = Int64(try db.userTableID(named: table))
        let ids = try db.strings("SELECT ID FROM Hierarchy WHERE TableID = ? AND Name = ? COLLATE NOCASE", [.int(tableID), .text(name)])
        guard ids.count == 1, let id = Int64(ids[0]) else { throw WriteError.invalid(lt("bảng \(table) không có phân cấp \(name)", "table \(table) has no hierarchy \(name)")) }
        if db.tableExists("Variation"), (try db.int("SELECT COUNT(*) FROM Variation WHERE DefaultHierarchyID = ?", [.int(id)]) ?? 0) > 0 {
            throw WriteError.invalid(lt("phân cấp \(table)/\(name) đang được variation dùng, bỏ variation trước", "hierarchy \(table)/\(name) is used by a variation; remove the variation first"))
        }
        var files: [String] = []
        for storage in try db.strings("SELECT ID FROM HierarchyStorage WHERE HierarchyID = ?", [.int(id)]).compactMap(Int64.init) {
            if let system = try db.int("SELECT SystemTableID FROM HierarchyStorage WHERE ID = ?", [.int(storage)]), system != 0 {
                files += try removeSystemTable(db, tableID: system)
            }
            try db.run("DELETE FROM HierarchyStorage WHERE ID = ?", [.int(storage)])
        }
        let levelIDs = try db.strings("SELECT ID FROM Level WHERE HierarchyID = ?", [.int(id)]).compactMap(Int64.init)
        for object in [id] + levelIDs {
            for dependent in ["Annotation", "ExtendedProperty"] where db.tableExists(dependent) {
                try db.run("DELETE FROM [\(dependent)] WHERE ObjectID = ?", [.int(object)])
            }
        }
        try db.run("DELETE FROM Level WHERE HierarchyID = ?", [.int(id)])
        try db.run("DELETE FROM Hierarchy WHERE ID = ?", [.int(id)])
        try db.run("UPDATE [Table] SET ModifiedTime = ?, StructureModifiedTime = ? WHERE ID = ?", [.int(now), .int(now), .int(tableID)])
        try db.run("UPDATE Model SET ModifiedTime = ?", [.int(now)])
        try bumpProperties(db, now)
        return files
    }

    /// Xoá bảng hệ thống `R$` cùng mọi dòng lưu trữ; trả đường dẫn ABF các tệp dữ liệu của nó.
    private static func removeSystemTable(_ db: MetadataDatabase, tableID: Int64) throws -> [String] {
        var files: [String] = []
        let partitionIDs = try db.strings("SELECT ID FROM Partition WHERE TableID = ?", [.int(tableID)]).compactMap(Int64.init)
        let columnIDs = try db.strings("SELECT ID FROM [Column] WHERE TableID = ?", [.int(tableID)]).compactMap(Int64.init)
        for columnID in columnIDs {
            files += try removeColumnStorage(db, columnID: columnID)
            try db.run("DELETE FROM [Column] WHERE ID = ?", [.int(columnID)])
        }
        for partition in partitionIDs {
            for ps in try db.strings("SELECT ID FROM PartitionStorage WHERE PartitionID = ?", [.int(partition)]).compactMap(Int64.init) {
                try db.run("DELETE FROM SegmentMapStorage WHERE PartitionStorageID = ?", [.int(ps)])
                try db.run("DELETE FROM StorageFolder WHERE OwnerID = ? AND OwnerType = 20", [.int(ps)])
                try db.run("DELETE FROM PartitionStorage WHERE ID = ?", [.int(ps)])
            }
            try db.run("DELETE FROM Partition WHERE ID = ?", [.int(partition)])
        }
        for ts in try db.strings("SELECT TableStorageID FROM [Table] WHERE ID = ?", [.int(tableID)]).compactMap(Int64.init) {
            try db.run("DELETE FROM StorageFolder WHERE OwnerID = ? AND OwnerType = 18", [.int(ts)])
            try db.run("DELETE FROM TableStorage WHERE ID = ?", [.int(ts)])
        }
        try db.run("DELETE FROM [Table] WHERE ID = ?", [.int(tableID)])
        return files
    }

    /// Xoá dữ liệu lưu trữ của một cột (giữ dòng `Column`): phân cấp thuộc tính cùng bảng `H$` của nó, `ColumnStorage`, từ điển, phân đoạn
    /// và `StorageFile`. Trả đường dẫn ABF các tệp bị bỏ.
    private static func removeColumnStorage(_ db: MetadataDatabase, columnID: Int64) throws -> [String] {
        var files: [String] = []
        // Phân cấp thuộc tính của cột dữ liệu: bảng `H$` đi kèm (đệ quy), rồi dòng AttributeHierarchy(Storage).
        if db.tableExists("AttributeHierarchy"), db.tableExists("AttributeHierarchyStorage") {
            for ah in try db.strings("SELECT ID FROM AttributeHierarchy WHERE ColumnID = ?", [.int(columnID)]).compactMap(Int64.init) {
                for ahs in try db.strings("SELECT ID FROM AttributeHierarchyStorage WHERE AttributeHierarchyID = ?", [.int(ah)]).compactMap(Int64.init) {
                    if let system = try db.int("SELECT SystemTableID FROM AttributeHierarchyStorage WHERE ID = ?", [.int(ahs)]), system != 0 {
                        files += try removeSystemTable(db, tableID: system)
                    }
                    try db.run("DELETE FROM AttributeHierarchyStorage WHERE ID = ?", [.int(ahs)])
                }
                try db.run("DELETE FROM AttributeHierarchy WHERE ID = ?", [.int(ah)])
            }
        }
        for cs in try db.strings("SELECT ID FROM ColumnStorage WHERE ColumnID = ?", [.int(columnID)]).compactMap(Int64.init) {
            for cp in try db.strings("SELECT ID FROM ColumnPartitionStorage WHERE ColumnStorageID = ?", [.int(cs)]).compactMap(Int64.init) {
                for segment in try db.strings("SELECT ID FROM SegmentStorage WHERE ColumnPartitionStorageID = ?", [.int(cp)]).compactMap(Int64.init) {
                    files += try storageFilePaths(db, owner: segment, type: 24)
                    try db.run("DELETE FROM StorageFile WHERE OwnerID = ? AND OwnerType = 24", [.int(segment)])
                    try db.run("DELETE FROM SegmentStorage WHERE ID = ?", [.int(segment)])
                }
                files += try storageFilePaths(db, owner: cp, type: 23)
                try db.run("DELETE FROM StorageFile WHERE OwnerID = ? AND OwnerType = 23", [.int(cp)])
                try db.run("DELETE FROM ColumnPartitionStorage WHERE ID = ?", [.int(cp)])
            }
            for ds in try db.strings("SELECT ID FROM DictionaryStorage WHERE ColumnStorageID = ?", [.int(cs)]).compactMap(Int64.init) {
                files += try storageFilePaths(db, owner: ds, type: 22)
                try db.run("DELETE FROM StorageFile WHERE OwnerID = ? AND OwnerType = 22", [.int(ds)])
            }
            try db.run("DELETE FROM DictionaryStorage WHERE ColumnStorageID = ?", [.int(cs)])
            try db.run("DELETE FROM ColumnStorage WHERE ID = ?", [.int(cs)])
        }
        return files
    }

    /// Đường dẫn ABF (`thư mục\\tên`) của các `StorageFile` thuộc `owner` loại `type`.
    private static func storageFilePaths(_ db: MetadataDatabase, owner: Int64, type: Int64) throws -> [String] {
        try db.strings("""
            SELECT f.Path || '\\' || s.FileName FROM StorageFile s JOIN StorageFolder f ON f.ID = s.StorageFolderID
            WHERE s.OwnerID = ? AND s.OwnerType = ?
            """, [.int(owner), .int(type)])
    }

    private static func columnID(_ db: MetadataDatabase, table: String, name: String) throws -> Int {
        let ids = try db.strings("""
            SELECT c.ID FROM [Column] c JOIN [Table] t ON t.ID = c.TableID
            WHERE t.Name = ? COLLATE NOCASE AND t.SystemFlags IN (0, 2) AND COALESCE(c.ExplicitName, c.InferredName) = ?
            """, [.text(table), .text(name)])
        guard ids.count == 1, let id = Int(ids[0]) else { throw WriteError.invalid(lt("không có cột \(table)[\(name)]", "there is no column \(table)[\(name)]")) }
        return id
    }

    /// [SUY ĐOÁN] Desktop còn ghi `Annotation` (ví dụ `SummarizationSetBy`) khi đổi tổng hợp mặc định; chưa quan sát nên
    /// không ghi (VM-E4a).
    private static func updateColumn(_ db: MetadataDatabase, table: String, name: String, patch: ColumnPatch, now: Int64) throws {
        let id = try columnID(db, table: table, name: name)
        let tableID = try db.userTableID(named: table)
        var sets: [String] = []
        var values: [MetadataDatabase.Value] = []
        if let renamed = patch.name?.trimmingCharacters(in: .whitespacesAndNewlines), renamed != name {
            guard !renamed.isEmpty, !renamed.contains("\0") else { throw WriteError.invalid(lt("tên cột không hợp lệ", "invalid column name")) }
            let clash = try db.int("""
                SELECT COUNT(*) FROM [Column] WHERE TableID = ? AND COALESCE(ExplicitName, InferredName) = ? COLLATE NOCASE AND ID <> ?
                """, [.int(Int64(tableID)), .text(renamed), .int(Int64(id))]) ?? 0
            guard clash == 0, try !db.measureNameExists(renamed, tableID: tableID) else {
                throw WriteError.invalid(lt("bảng '\(table)' đã có mục tên '\(renamed)'", "table '\(table)' already has an item named '\(renamed)'"))
            }
            sets.append("ExplicitName = ?"); values.append(.text(renamed))
        }
        if let hidden = patch.isHidden { sets.append("IsHidden = ?"); values.append(.int(hidden ? 1 : 0)) }
        if let dataType = patch.dataType {
            sets.append("ExplicitDataType = ?"); values.append(.int(Int64(dataType.rawValue)))
        }
        if let isKey = patch.isKey {
            sets.append("IsKey = ?"); values.append(.int(isKey ? 1 : 0))
            sets.append("IsUnique = ?"); values.append(.int(isKey ? 1 : 0))
        }
        if let summarize = patch.summarizeBy {
            guard (1...8).contains(summarize) else { throw WriteError.invalid(lt("kiểu tổng hợp không hợp lệ", "invalid summarization type")) }
            sets.append("SummarizeBy = ?"); values.append(.int(Int64(summarize)))
        }
        for (column, value) in [("FormatString", assignment(patch.formatString)), ("DataCategory", assignment(patch.dataCategory)),
                                ("DisplayFolder", assignment(patch.displayFolder)), ("Description", assignment(patch.description))]
        where value.set {
            sets.append("\(column) = ?"); values.append(value.value)
        }
        switch patch.sortBy {
        case .none: break
        case .some(.clear): sets.append("SortByColumnID = 0")
        case .some(.set(let target)):
            let sortID = try columnID(db, table: table, name: target)
            guard sortID != id else { throw WriteError.invalid(lt("cột không thể sắp xếp theo chính nó", "a column can't be sorted by itself")) }
            sets.append("SortByColumnID = ?"); values.append(.int(Int64(sortID)))
        }
        try setAnnotations(db, objectID: Int64(id), objectType: 4, patch.annotations, now: now)
        guard !sets.isEmpty || !patch.annotations.isEmpty else { return }
        sets.append("ModifiedTime = ?"); values.append(.int(now))
        values.append(.int(Int64(id)))
        try db.run("UPDATE [Column] SET \(sets.joined(separator: ", ")) WHERE ID = ?", values)
        try bumpProperties(db, now)
    }

    /// Ghi hoặc cập nhật vai trò RLS (`[Role]` + `[TablePermission]`, khớp Desktop 2.159: `ModelPermission = 2`, `State = 1`, `MetadataPermission = 0`).
    private static func upsertRole(_ db: MetadataDatabase, previousName: String?, role: ModelMetadata.RoleDefinition, now: Int64) throws {
        let trimmed = role.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else { throw WriteError.invalid(lt("tên vai trò không hợp lệ", "invalid role name")) }
        let modelID = try db.int("SELECT ID FROM Model ORDER BY ID LIMIT 1") ?? 1
        let lookupName = previousName ?? trimmed
        let existingID = try db.int("SELECT ID FROM [Role] WHERE Name = ? COLLATE NOCASE LIMIT 1", [.text(lookupName)])
        let roleID: Int64
        if let existingID {
            let clash = try db.int("SELECT COUNT(*) FROM [Role] WHERE Name = ? COLLATE NOCASE AND ID <> ?",
                                   [.text(trimmed), .int(existingID)]) ?? 0
            guard clash == 0 else { throw WriteError.invalid(lt("mô hình đã có vai trò tên '\(trimmed)'", "the model already has a role named '\(trimmed)'")) }
            try db.run("UPDATE [Role] SET Name = ?, Description = ?, ModelPermission = ?, ModifiedTime = ? WHERE ID = ?",
                       [.text(trimmed), role.description.map(MetadataDatabase.Value.text) ?? .null,
                        .int(Int64(role.modelPermission)), .int(now), .int(existingID)])
            try db.run("DELETE FROM [TablePermission] WHERE RoleID = ?", [.int(existingID)])
            roleID = existingID
        } else {
            let clash = try db.int("SELECT COUNT(*) FROM [Role] WHERE Name = ? COLLATE NOCASE", [.text(trimmed)]) ?? 0
            guard clash == 0 else { throw WriteError.invalid(lt("mô hình đã có vai trò tên '\(trimmed)'", "the model already has a role named '\(trimmed)'")) }
            let stored = try db.storedMaxID(), actual = try db.actualMaxID()
            guard stored >= actual else { throw WriteError.verificationFailed(lt("DBPROPERTIES.MAXID là \(stored) nhưng ID lớn nhất là \(actual)", "DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)")) }
            roleID = Int64(stored + 1)
            try db.run("INSERT INTO [Role] (ID, ModelID, Name, Description, ModelPermission, ModifiedTime) VALUES (?, ?, ?, ?, ?, ?)",
                       [.int(roleID), .int(modelID), .text(trimmed),
                        role.description.map(MetadataDatabase.Value.text) ?? .null,
                        .int(Int64(role.modelPermission)), .int(now)])
            try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(roleID)])
        }

        for tp in role.tablePermissions {
            let expr = tp.filterExpression.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !expr.isEmpty else { continue }
            let tableID = try db.userTableID(named: tp.tableName)
            let stored = try db.storedMaxID(), actual = try db.actualMaxID()
            guard stored >= actual else { throw WriteError.verificationFailed(lt("DBPROPERTIES.MAXID là \(stored) nhưng ID lớn nhất là \(actual)", "DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)")) }
            let permID = Int64(stored + 1)
            try db.run("""
                INSERT INTO [TablePermission] (ID, RoleID, TableID, FilterExpression, ModifiedTime, State, ErrorMessage, MetadataPermission)
                VALUES (?, ?, ?, ?, ?, 1, NULL, 0)
                """, [.int(permID), .int(roleID), .int(Int64(tableID)), .text(expr), .int(now)])
            try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(permID)])
        }
        try bumpProperties(db, now)
    }

    /// Xoá vai trò RLS cùng mọi `[TablePermission]` của nó.
    private static func deleteRole(_ db: MetadataDatabase, name: String, now: Int64) throws {
        guard let roleID = try db.int("SELECT ID FROM [Role] WHERE Name = ? COLLATE NOCASE LIMIT 1", [.text(name)]) else {
            throw WriteError.invalid(lt("không có vai trò '\(name)'", "there is no role '\(name)'"))
        }
        try db.run("DELETE FROM [TablePermission] WHERE RoleID = ?", [.int(roleID)])
        try db.run("DELETE FROM [Role] WHERE ID = ?", [.int(roleID)])
        try bumpProperties(db, now)
    }

    /// Đặt hoặc xoá chú thích (`Annotation`) của một đối tượng: có rồi thì sửa giá trị, chưa có thì thêm dòng với ID `MAXID + 1`.
    /// Thứ tự thêm theo tên để kết quả ổn định.
    fileprivate static func setAnnotations(_ db: MetadataDatabase, objectID: Int64, objectType: Int64, _ changes: [String: Assignment<String>], now: Int64) throws {
        guard !changes.isEmpty else { return }
        for (name, change) in changes.sorted(by: { $0.key < $1.key }) {
            let existing = try db.int("SELECT ID FROM Annotation WHERE ObjectID = ? AND ObjectType = ? AND Name = ?",
                                      [.int(objectID), .int(objectType), .text(name)])
            switch change {
            case .clear:
                if let existing { try db.run("DELETE FROM Annotation WHERE ID = ?", [.int(existing)]) }
            case .set(let value):
                if let existing {
                    try db.run("UPDATE Annotation SET Value = ?, ModifiedTime = ? WHERE ID = ?", [.text(value), .int(now), .int(existing)])
                } else {
                    let stored = try db.storedMaxID(), actual = try db.actualMaxID()
                    guard stored >= actual else { throw WriteError.verificationFailed(lt("DBPROPERTIES.MAXID là \(stored) nhưng ID lớn nhất là \(actual)", "DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)")) }
                    let id = Int64(stored + 1)
                    try db.run("INSERT INTO Annotation (ID, ObjectID, ObjectType, Name, Value, ModifiedTime) VALUES (?, ?, ?, ?, ?, ?)",
                               [.int(id), .int(objectID), .int(objectType), .text(name), .text(value), .int(now)])
                    try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(id)])
                }
            }
        }
    }

    /// Cờ bảng của Auto date/time (`IsPrivate`, `ShowAsVariationsOnly`) và chú thích bảng. Bảng có một trong hai cờ thì phân vùng và mọi
    /// cột mang `SystemFlags = 2` như Desktop ghi cho `LocalDateTable_…`, `DateTableTemplate_…` (f11, w8.3).
    fileprivate static func setTableFlags(_ db: MetadataDatabase, tableID: Int64, isPrivate: Bool?, showAsVariationsOnly: Bool?,
                              annotations: [String: Assignment<String>], now: Int64) throws {
        var sets: [String] = [], values: [MetadataDatabase.Value] = []
        if let isPrivate { sets.append("IsPrivate = ?"); values.append(.int(isPrivate ? 1 : 0)) }
        if let showAsVariationsOnly { sets.append("ShowAsVariationsOnly = ?"); values.append(.int(showAsVariationsOnly ? 1 : 0)) }
        try setAnnotations(db, objectID: tableID, objectType: 3, annotations, now: now)
        guard !sets.isEmpty else { return }
        try db.run("UPDATE [Table] SET \(sets.joined(separator: ", ")), ModifiedTime = ? WHERE ID = ?", values + [.int(now), .int(tableID)])
        let flagged = (try db.int("SELECT COUNT(*) FROM [Table] WHERE ID = ? AND (IsPrivate = 1 OR ShowAsVariationsOnly = 1)", [.int(tableID)]) ?? 0) > 0
        guard flagged else { return }
        try db.run("UPDATE Partition SET SystemFlags = 2 WHERE TableID = ?", [.int(tableID)])
        try db.run("UPDATE [Column] SET SystemFlags = 2 WHERE TableID = ?", [.int(tableID)])
        // Cột kết quả của bảng ngày (`Date`) mang kiểu tường minh bằng kiểu suy ra (f11: 9, 9), khác bảng tính toán của người dùng (1).
        try db.run("UPDATE [Column] SET ExplicitDataType = InferredDataType WHERE TableID = ? AND Type = 4", [.int(tableID)])
    }

    // MARK: Variation (Auto date/time)

    /// Thêm dòng `Variation` "Variation" như Desktop (f11): cột ngày trỏ quan hệ tới bảng ngày cục bộ và phân cấp mặc định của bảng đó.
    fileprivate static func addVariation(_ db: MetadataDatabase, table: String, column: String, relationship: String, hierarchy: HierarchyRef, now: Int64) throws {
        guard db.tableExists("Variation") else { throw WriteError.invalid(lt("metadata.sqlitedb không có bảng Variation", "metadata.sqlitedb has no Variation table")) }
        let columnID = try columnID(db, table: table, name: column)
        guard (try db.int("SELECT COUNT(*) FROM Variation WHERE ColumnID = ?", [.int(Int64(columnID))]) ?? 0) == 0 else {
            throw WriteError.invalid(lt("cột \(table)[\(column)] đã có variation", "column \(table)[\(column)] already has a variation"))
        }
        guard let relID = try db.int("SELECT ID FROM Relationship WHERE Name = ?", [.text(relationship)]) else {
            throw WriteError.invalid(lt("không có quan hệ \(relationship)", "there is no relationship \(relationship)"))
        }
        guard try db.int("SELECT FromColumnID FROM Relationship WHERE ID = ?", [.int(relID)]) == Int64(columnID) else {
            throw WriteError.invalid(lt("quan hệ \(relationship) không đi từ cột \(table)[\(column)]", "relationship \(relationship) doesn't start at column \(table)[\(column)]"))
        }
        let hierarchyTable = try db.userTableID(named: hierarchy.table)
        guard let hierarchyID = try db.int("SELECT ID FROM Hierarchy WHERE TableID = ? AND Name = ? COLLATE NOCASE",
                                           [.int(Int64(hierarchyTable)), .text(hierarchy.name)]) else {
            throw WriteError.invalid(lt("bảng \(hierarchy.table) không có phân cấp \(hierarchy.name)", "table \(hierarchy.table) has no hierarchy \(hierarchy.name)"))
        }
        guard try db.int("SELECT ToTableID FROM Relationship WHERE ID = ?", [.int(relID)]) == Int64(hierarchyTable) else {
            throw WriteError.invalid(lt("quan hệ \(relationship) không tới bảng \(hierarchy.table)", "relationship \(relationship) doesn't lead to table \(hierarchy.table)"))
        }
        let stored = try db.storedMaxID(), actual = try db.actualMaxID()
        guard stored >= actual else { throw WriteError.verificationFailed(lt("DBPROPERTIES.MAXID là \(stored) nhưng ID lớn nhất là \(actual)", "DBPROPERTIES.MAXID is \(stored) but the largest ID is \(actual)")) }
        let id = Int64(stored + 1)
        try db.run("""
            INSERT INTO Variation (ID, ColumnID, Name, Description, RelationshipID, DefaultHierarchyID, DefaultColumnID, IsDefault)
            VALUES (?, ?, 'Variation', NULL, ?, ?, 0, 1)
            """, [.int(id), .int(Int64(columnID)), .int(relID), .int(hierarchyID)])
        try db.run("UPDATE DBPROPERTIES SET VALUE = ? WHERE NAME = 'MAXID'", [.int(id)])
        try db.run("UPDATE [Column] SET ModifiedTime = ? WHERE ID = ?", [.int(now), .int(Int64(columnID))])
        try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
        try bumpProperties(db, now)
    }

    fileprivate static func dropVariation(_ db: MetadataDatabase, table: String, column: String, now: Int64) throws {
        let columnID = try columnID(db, table: table, name: column)
        guard db.tableExists("Variation"),
              (try db.int("SELECT COUNT(*) FROM Variation WHERE ColumnID = ?", [.int(Int64(columnID))]) ?? 0) > 0 else {
            throw WriteError.invalid(lt("cột \(table)[\(column)] không có variation", "column \(table)[\(column)] has no variation"))
        }
        for id in try db.strings("SELECT ID FROM Variation WHERE ColumnID = ?", [.int(Int64(columnID))]).compactMap(Int64.init) {
            for dependent in ["Annotation", "ExtendedProperty"] where db.tableExists(dependent) {
                try db.run("DELETE FROM [\(dependent)] WHERE ObjectID = ?", [.int(id)])
            }
            try db.run("DELETE FROM Variation WHERE ID = ?", [.int(id)])
        }
        try db.run("UPDATE [Column] SET ModifiedTime = ? WHERE ID = ?", [.int(now), .int(Int64(columnID))])
        try db.run("UPDATE Model SET ModifiedTime = ?, StructureModifiedTime = ?", [.int(now), .int(now)])
        try bumpProperties(db, now)
    }
}

// MARK: - SQLite access

/// One in-memory SQLite connection holding a serialized `metadata.sqlitedb`.
private final class MetadataDatabase {
    enum Value {
        case int(Int64)
        case text(String)
        case null
    }

    private var handle: OpaquePointer?

    /// `sqlite3_deserialize` takes ownership of the buffer (FREEONCLOSE) and allows growth (RESIZEABLE),
    /// so the database can be written in memory.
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

    /// Runs a statement that returns no rows.
    func run(_ sql: String, _ values: [Value] = []) throws {
        try query(sql, values) { _ in }
    }

    func exec(_ sql: String) throws {
        try run(sql)
    }

    /// Returns the first column of every row, as text.
    func strings(_ sql: String, _ values: [Value] = []) throws -> [String] {
        var result: [String] = []
        try query(sql, values) { statement in
            if let text = sqlite3_column_text(statement, 0) { result.append(String(cString: text)) }
        }
        return result
    }

    /// Returns `(Int64, String)` pairs from the first two columns of each row.
    func idTextPairs(_ sql: String, _ values: [Value] = []) throws -> [(Int64, String)] {
        var result: [(Int64, String)] = []
        try query(sql, values) { statement in
            let id = sqlite3_column_int64(statement, 0)
            let text = sqlite3_column_text(statement, 1).map { String(cString: $0) } ?? ""
            result.append((id, text))
        }
        return result
    }

    /// Returns the first column of the first row as an integer, or nil when there is no row or the value is NULL.
    func int(_ sql: String, _ values: [Value] = []) throws -> Int64? {
        var result: Int64?
        try query(sql, values) { statement in
            if result == nil, sqlite3_column_type(statement, 0) != SQLITE_NULL {
                result = sqlite3_column_int64(statement, 0)
            }
        }
        return result
    }

    /// Prepares, binds and steps one statement, calling `row` for each result row.
    private func query(_ sql: String, _ values: [Value], _ row: (OpaquePointer?) -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
        defer { sqlite3_finalize(statement) }
        for (index, value) in values.enumerated() {
            let position = Int32(index + 1)
            let rc: Int32
            switch value {
            case .int(let number): rc = sqlite3_bind_int64(statement, position, number)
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

    func hasColumn(_ table: String, _ column: String) -> Bool {
        ((try? strings("SELECT name FROM pragma_table_info('\(table)')")) ?? []).contains(column)
    }

    /// `ColumnStorage.FullTextIndexStorageID` không có ở mọi lược đồ (file trống Desktop 2.159, VM-F5): chỉ ghi khi bảng có.
    var fullTextColumn: String { hasColumn("ColumnStorage", "FullTextIndexStorageID") ? ", FullTextIndexStorageID" : "" }
    func fullTextValue(_ value: String) -> String { fullTextColumn.isEmpty ? "" : ", \(value)" }
    /// `Column.StringIndexID`, `FullTextIndexID` (cùng lý do).
    var columnIndexColumns: String {
        ["StringIndexID", "FullTextIndexID"].filter { hasColumn("Column", $0) }.map { ", " + $0 }.joined()
    }
    var columnIndexValues: String { String(repeating: ", 0", count: columnIndexColumns.filter { $0 == "," }.count) }

    func tableExists(_ name: String) -> Bool {
        ((try? int("SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = ?", [.text(name)])) ?? 0) == 1
    }

    /// The user table (SystemFlags 0, or 2 for a calculated table) with this name. Table names are matched case-insensitively, as in DAX.
    func userTableID(named name: String) throws -> Int {
        let ids = try strings("SELECT ID FROM [Table] WHERE Name = ? COLLATE NOCASE AND SystemFlags IN (0, 2)", [.text(name)])
        guard ids.count == 1, let id = Int(ids[0]) else {
            throw WriteError.invalid("no user table named '\(name)' (found \(ids.count))")
        }
        return id
    }

    func measureNameExists(_ name: String, tableID: Int) throws -> Bool {
        try (int("SELECT COUNT(*) FROM Measure WHERE TableID = ? AND Name = ? COLLATE NOCASE",
                 [.int(Int64(tableID)), .text(name)]) ?? 0) > 0
    }

    func columnNameExists(_ name: String, tableID: Int) throws -> Bool {
        try (int("SELECT COUNT(*) FROM [Column] WHERE TableID = ? AND COALESCE(ExplicitName, InferredName) = ? COLLATE NOCASE",
                 [.int(Int64(tableID)), .text(name)]) ?? 0) > 0
    }

    func objectIDExists(_ id: Int, inTable table: String) throws -> Bool {
        try (int("SELECT COUNT(*) FROM [\(table)] WHERE ID = ?", [.int(Int64(id))]) ?? 0) > 0
    }

    func storedMaxID() throws -> Int {
        guard let value = try int("SELECT VALUE FROM DBPROPERTIES WHERE NAME = 'MAXID'") else {
            throw WriteError.verificationFailed("DBPROPERTIES has no MAXID")
        }
        return Int(value)
    }

    /// The largest ID in every table that has an `ID` column (the shared counter's ground truth).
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
