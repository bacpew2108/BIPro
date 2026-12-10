import Foundation
import SQLite3
import Testing
@testable import PBIXKit

/// Golden Desktop 2.160 của đợt 025 (`vm/calcgroup-steps/NN-…`, QUAN-SAT §7): dự án sau từng thao tác nhóm tính toán.
/// Bước ★ (`01-group-new`, `02-items`, `07-group2`) có thêm bản *Save as* `cvproj.pbix`.
enum CalcGroupSteps {
    static let root = PhaseP2Fixtures.evidence.appendingPathComponent("vm/calcgroup-steps", isDirectory: true)
    static let steps = ["01-group-new", "02-items", "03-item-reorder", "04-item-edit", "05-rename",
                        "06-precedence", "07-group2", "08-item-delete", "09-group-delete", "10-all-delete"]

    static func definition(_ step: String) -> URL {
        root.appendingPathComponent("\(step)/cvproj.SemanticModel/definition", isDirectory: true)
    }

    static func pbix(_ step: String) -> URL {
        root.appendingPathComponent("\(step)/cvproj.pbix")
    }

    /// `metadata.sqlitedb` trong bản `.pbix` Desktop lưu ở bước đó.
    static func sqlite(_ step: String) throws -> Data {
        let (abf, _) = try PBIXFile(data: try PhaseP2Fixtures.data(pbix(step))).loadDataModel()
        return try abf.contents(named: "metadata.sqlitedb")
    }

    static func metadata(_ step: String) throws -> ModelMetadata {
        try ModelMetadata(sqlite: try sqlite(step))
    }

    /// Chạy `sql` trên một bản chép của `sqlite` (tệp tạm), trả bản đã sửa.
    static func patched(_ sqlite: Data, _ sql: String) throws -> Data {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-025-\(UUID().uuidString).sqlitedb")
        defer { try? FileManager.default.removeItem(at: url) }
        try sqlite.write(to: url)
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
        var err: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(db, sql, nil, nil, &err)
        let message = err.map { String(cString: $0) } ?? ""
        sqlite3_free(err)
        sqlite3_close(db)
        try #require(rc == SQLITE_OK, "\(message)")
        return try Data(contentsOf: url)
    }
}

/// specs/025 T004: `ModelMetadata(sqlite:)` đọc nhóm tính toán Desktop ghi trong `.pbix` (hợp đồng T3, research R6, R8).
@Suite("025 — ModelMetadata đọc nhóm tính toán của Desktop")
struct CalculationGroupReadTests {
    typealias Group = ModelMetadata.CalculationGroupDefinition
    typealias Item = ModelMetadata.CalculationItemDefinition

    static let share = "DIVIDE(SELECTEDMEASURE(), CALCULATE(SELECTEDMEASURE(), ALL(Financials)))"

    @Test("02-items: một nhóm, ba mục theo thứ tự hiển thị, chuỗi định dạng động của Share")
    func itemsStep() throws {
        let m = try CalcGroupSteps.metadata("02-items")
        #expect(m.calculationGroupDefinitions == [
            Group(tableName: "Calculation group", columnName: "Calculation group column", precedence: 0, items: [
                Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
                Item(name: "Double", expression: "SELECTEDMEASURE() * 2", ordinal: 1),
                Item(name: "Share", expression: Self.share, ordinal: 2, formatStringExpression: "\"0.00%\""),
            ]),
        ])
        #expect(m.discourageImplicitMeasures)
        #expect(m.legacyCalculationGroupTables.isEmpty)
    }

    @Test("07-group2: hai nhóm, precedence 10 và 11, thứ tự sau khi sắp lại, cột đã đổi tên")
    func twoGroupsStep() throws {
        let m = try CalcGroupSteps.metadata("07-group2")
        #expect(m.calculationGroupDefinitions == [
            Group(tableName: "Scenario", columnName: "Scenario", precedence: 10, items: [
                Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
                Item(name: "Share", expression: Self.share, ordinal: 1, formatStringExpression: "\"0.00%\""),
                Item(name: "Double", expression: "SELECTEDMEASURE() * 3", ordinal: 2),
            ]),
            Group(tableName: "Scale", columnName: "Scale", precedence: 11, items: [
                Item(name: "Thousands", expression: "SELECTEDMEASURE() / 1000", ordinal: 0),
            ]),
        ])
        #expect(m.calculationGroups == ["Scenario", "Scale"])
        #expect(m.legacyCalculationGroupTables.isEmpty)
    }

    @Test("Cột nhóm là cột có SourceColumn = 'Name', kể cả khi Ordinal đứng trước (R6)")
    func columnBySourceColumn() throws {
        // Đưa cột tên của Scenario (ID 1140) ra sau Ordinal (ID 1141).
        let sqlite = try CalcGroupSteps.patched(try CalcGroupSteps.sqlite("07-group2"), """
            UPDATE [Column] SET ID = 99140 WHERE ID = 1140;
            UPDATE Annotation SET ObjectID = 99140 WHERE ObjectID = 1140 AND ObjectType = 4;
            """)
        let m = try ModelMetadata(sqlite: sqlite)
        #expect(m.calculationGroupDefinitions.first(where: { $0.tableName == "Scenario" })?.columnName == "Scenario")
    }

    @Test("Nhóm chỉ có trong chú thích BIPro_CalculationGroups (dạng cũ) được liệt kê để chuyển (R8)")
    func legacyGroups() throws {
        let legacy = #"[{"tableName":"Scenario","columnName":"Scenario","precedence":10,"items":[{"name":"Current","expression":"SELECTEDMEASURE()","ordinal":0}]}]"#
        // Bỏ dòng TOM của Scenario, chỉ để lại chú thích dạng cũ; Scale vẫn là nhóm thật.
        let sqlite = try CalcGroupSteps.patched(try CalcGroupSteps.sqlite("07-group2"), """
            DELETE FROM CalculationItem WHERE CalculationGroupID = 1143;
            DELETE FROM CalculationGroup WHERE ID = 1143;
            UPDATE [Table] SET CalculationGroupID = 0 WHERE ID = 1137;
            INSERT INTO Annotation (ID, ObjectID, ObjectType, Name, Value, ModifiedTime)
                VALUES (99001, 1, 1, 'BIPro_CalculationGroups', '\(legacy)', 0);
            """)
        let m = try ModelMetadata(sqlite: sqlite)
        #expect(m.legacyCalculationGroupTables == ["Scenario"])
        #expect(Set(m.calculationGroups) == ["Scenario", "Scale"])
    }
}

extension CalcGroupSteps {
    /// `metadata.sqlitedb` của dự án trước bước 01 (`pbip-params-steps/03-query-add`, chưa có nhóm tính toán).
    static func baseSqlite() throws -> Data {
        let cache = try PhaseP2Fixtures.data(ParamsSteps.root.appendingPathComponent("03-query-add/cvproj.SemanticModel/.pbi/cache.abf"))
        let (abf, _) = try DataModelStream.decompress(cache)
        return try ABFBackup(data: abf).contents(named: "metadata.sqlitedb")
    }

    /// Kết quả `sql` (mỗi ô thành chữ, NULL thành `∅`) trên bản chép `sqlite`.
    static func rows(_ sqlite: Data, _ sql: String, _ bind: [String] = []) throws -> [[String]] {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-025-\(UUID().uuidString).sqlitedb")
        defer { try? FileManager.default.removeItem(at: url) }
        try sqlite.write(to: url)
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, "\(String(cString: sqlite3_errmsg(db)))")
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, value) in bind.enumerated() { sqlite3_bind_text(stmt, Int32(i + 1), value, -1, transient) }
        var out: [[String]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append((0..<sqlite3_column_count(stmt)).map { c in
                sqlite3_column_type(stmt, c) == SQLITE_NULL ? "∅" : String(cString: sqlite3_column_text(stmt, c))
            })
        }
        return out
    }

    /// Các dòng TOM của nhóm tính toán `table`, không có ID và thời gian (hợp đồng T3), để so với golden Desktop.
    static func tom(_ sqlite: Data, table: String) throws -> [String] {
        let queries: [(String, String)] = [
            ("table", """
                SELECT t.IsHidden, t.SystemFlags, t.IsPrivate, t.DataCategory, t.Description, cg.Precedence, cg.Description
                FROM [Table] t JOIN CalculationGroup cg ON cg.ID = t.CalculationGroupID AND cg.TableID = t.ID WHERE t.Name = ?1
                """),
            ("partition", """
                SELECT p.Name, p.Type, p.Mode, p.DataView, p.QueryDefinition, p.DataSourceID, p.State, p.Description
                FROM Partition p JOIN [Table] t ON t.ID = p.TableID WHERE t.Name = ?1
                """),
            ("column", """
                SELECT c.Type, COALESCE(c.ExplicitName, c.InferredName), c.ExplicitDataType, c.IsHidden, c.SummarizeBy, c.SourceColumn,
                       c.FormatString, (SELECT COALESCE(s.ExplicitName, s.InferredName) FROM [Column] s WHERE s.ID = c.SortByColumnID),
                       c.IsNullable, c.IsUnique, c.IsKey, c.IsAvailableInMDX, c.Expression
                FROM [Column] c JOIN [Table] t ON t.ID = c.TableID WHERE t.Name = ?1 ORDER BY c.ID
                """),
            ("annotation", """
                SELECT COALESCE(c.ExplicitName, c.InferredName), a.Name, a.Value
                FROM Annotation a JOIN [Column] c ON c.ID = a.ObjectID AND a.ObjectType = 4 JOIN [Table] t ON t.ID = c.TableID
                WHERE t.Name = ?1 ORDER BY c.ID, a.Name
                """),
            ("item", """
                SELECT ci.Ordinal, ci.Name, ci.Expression, ci.State, ci.Description, f.Expression, f.ObjectType, f.State
                FROM CalculationItem ci JOIN [Table] t ON t.CalculationGroupID = ci.CalculationGroupID
                LEFT JOIN FormatStringDefinition f ON f.ID = ci.FormatStringDefinitionID AND f.ObjectID = ci.ID
                WHERE t.Name = ?1 ORDER BY ci.Ordinal
                """),
        ]
        return try queries.flatMap { label, sql in try rows(sqlite, sql, [table]).map { "\(label): " + $0.joined(separator: " | ") } }
    }

    /// Chú thích mô hình (ObjectType 1) theo tên.
    static func modelAnnotations(_ sqlite: Data) throws -> [String: String] {
        Dictionary(try rows(sqlite, "SELECT Name, Value FROM Annotation WHERE ObjectType = 1").map { ($0[0], $0[1]) }, uniquingKeysWith: { a, _ in a })
    }
}

/// specs/025 T008: `MetadataWriter` ghi nhóm tính toán thật như Desktop (hợp đồng T3, T4).
@Suite("025 — MetadataWriter ghi nhóm tính toán như Desktop")
struct CalculationGroupWriterTests {
    typealias Group = ModelMetadata.CalculationGroupDefinition
    typealias Item = ModelMetadata.CalculationItemDefinition

    static let share = CalculationGroupReadTests.share
    static let defaultGroup = Group(tableName: "Calculation group", columnName: "Calculation group column", precedence: 0,
                                    items: [Item(name: "Calculation item", expression: "SELECTEDMEASURE()", ordinal: 0)])
    static let itemsGroup = Group(tableName: "Calculation group", columnName: "Calculation group column", precedence: 0, items: [
        Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
        Item(name: "Double", expression: "SELECTEDMEASURE() * 2", ordinal: 1),
        Item(name: "Share", expression: share, ordinal: 2, formatStringExpression: "\"0.00%\""),
    ])
    static let scenario = Group(tableName: "Scenario", columnName: "Scenario", precedence: 10, items: [
        Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
        Item(name: "Share", expression: share, ordinal: 1, formatStringExpression: "\"0.00%\""),
        Item(name: "Double", expression: "SELECTEDMEASURE() * 3", ordinal: 2),
    ])
    static let scale = Group(tableName: "Scale", columnName: "Scale", precedence: 11,
                             items: [Item(name: "Thousands", expression: "SELECTEDMEASURE() / 1000", ordinal: 0)])

    /// `sqlite` mặc định: dự án trước bước 01 đã bật `discourageImplicitMeasures` (người dùng bấm Yes ở hộp hỏi).
    static func write(_ edits: [ModelEdit], on sqlite: Data? = nil) throws -> Data {
        var writer = try MetadataWriter(sqlite: try sqlite ?? discouraged())
        for edit in edits { try writer.apply(edit) }
        return try writer.serialize()
    }

    @Test("Tạo nhóm mặc định: dòng TOM trùng .pbix Desktop 01-group-new; không vào PBI_QueryOrder; PBI_ProTooling thêm CalcGroup")
    func createDefault() throws {
        let base = try Self.discouraged()
        let out = try Self.write([.upsertCalculationGroup(previousName: nil, group: Self.defaultGroup)], on: base)
        let golden = try CalcGroupSteps.sqlite("01-group-new")
        #expect(try CalcGroupSteps.tom(out, table: "Calculation group") == CalcGroupSteps.tom(golden, table: "Calculation group"))
        let annotations = try CalcGroupSteps.modelAnnotations(out)
        #expect(annotations["PBI_QueryOrder"] == (try CalcGroupSteps.modelAnnotations(base))["PBI_QueryOrder"])
        #expect(annotations["PBI_ProTooling"] == #"["DevMode","CalcGroup"]"#)
        #expect(annotations[Group.annotationKey] == nil)
        #expect(try ModelMetadata(sqlite: out).calculationGroupDefinitions == [Self.defaultGroup])
    }

    @Test("Tạo nhóm nhiều mục có chuỗi định dạng động: trùng .pbix Desktop 02-items")
    func createItems() throws {
        let out = try Self.write([.upsertCalculationGroup(previousName: nil, group: Self.itemsGroup)])
        #expect(try CalcGroupSteps.tom(out, table: "Calculation group") == CalcGroupSteps.tom(try CalcGroupSteps.sqlite("02-items"), table: "Calculation group"))
    }

    @Test("Sửa: đổi tên nhóm và cột, sắp lại, sửa mục, precedence; giữ ID bảng và LineageTag; hai nhóm trùng .pbix Desktop 07-group2")
    func editThenSecondGroup() throws {
        let created = try Self.write([.upsertCalculationGroup(previousName: nil, group: Self.itemsGroup)])
        let before = try CalcGroupSteps.rows(created, "SELECT ID, LineageTag FROM [Table] WHERE Name = 'Calculation group'")
        let out = try Self.write([
            .upsertCalculationGroup(previousName: "Calculation group", group: Self.scenario),
            .upsertCalculationGroup(previousName: nil, group: Self.scale),
        ], on: created)
        #expect(try CalcGroupSteps.rows(out, "SELECT ID, LineageTag FROM [Table] WHERE Name = 'Scenario'") == before)
        // Desktop giữ ID nhóm và ID mục cùng tên khi sửa (golden 02 → 07: 1143, 1144).
        let ids = "SELECT cg.ID, ci.Name, ci.ID FROM CalculationGroup cg JOIN [Table] t ON t.ID = cg.TableID JOIN CalculationItem ci ON ci.CalculationGroupID = cg.ID WHERE t.Name = ?1 AND ci.Name IN ('Current', 'Share') ORDER BY ci.Name"
        #expect(try CalcGroupSteps.rows(out, ids, ["Scenario"]) == CalcGroupSteps.rows(created, ids, ["Calculation group"]))
        let golden = try CalcGroupSteps.sqlite("07-group2")
        let (mine, theirs) = (try CalcGroupSteps.tom(out, table: "Scenario"), try CalcGroupSteps.tom(golden, table: "Scenario"))
        #expect(mine == theirs, "\(mine.filter { !theirs.contains($0) }) ≠ \(theirs.filter { !mine.contains($0) })")
        #expect(try CalcGroupSteps.tom(out, table: "Scale") == CalcGroupSteps.tom(golden, table: "Scale"))
        #expect(try ModelMetadata(sqlite: out).calculationGroupDefinitions == [Self.scenario, Self.scale])
    }

    @Test("Xoá mục rồi xoá nhóm: bỏ hết dòng của nhóm; xoá nhóm cuối vẫn giữ PBI_ProTooling (10-all-delete)")
    func deleteGroups() throws {
        let two = try Self.write([.upsertCalculationGroup(previousName: nil, group: Self.scenario),
                                  .upsertCalculationGroup(previousName: nil, group: Self.scale)])
        let fewer = Group(tableName: "Scenario", columnName: "Scenario", precedence: 10, items: Array(Self.scenario.items.prefix(2)))
        let out = try Self.write([.upsertCalculationGroup(previousName: "Scenario", group: fewer),
                                  .deleteCalculationGroup(tableName: "Scale")], on: two)
        #expect(try ModelMetadata(sqlite: out).calculationGroupDefinitions == [fewer])
        #expect(try CalcGroupSteps.rows(out, "SELECT COUNT(*) FROM [Table] WHERE Name = 'Scale'") == [["0"]])
        let empty = try Self.write([.deleteCalculationGroup(tableName: "Scenario")], on: out)
        for table in ["CalculationGroup", "CalculationItem", "FormatStringDefinition"] {
            #expect(try CalcGroupSteps.rows(empty, "SELECT COUNT(*) FROM \(table)") == [["0"]], "\(table)")
        }
        #expect(try CalcGroupSteps.rows(empty, "SELECT COUNT(*) FROM [Table] WHERE CalculationGroupID <> 0") == [["0"]])
        #expect((try CalcGroupSteps.modelAnnotations(empty))["PBI_ProTooling"] == #"["DevMode","CalcGroup"]"#)
        #expect(try ModelMetadata(sqlite: empty).calculationGroupDefinitions.isEmpty)
    }

    @Test("Lỗi: mục trùng tên, trùng tên bảng, không có mục, trùng precedence; cơ sở dữ liệu không đổi",
          arguments: ["duplicate-item", "table-name", "no-items", "precedence"])
    func rejects(kind: String) throws {
        let created = try Self.write([.upsertCalculationGroup(previousName: nil, group: Self.scenario)])
        let bad: Group
        switch kind {
        case "duplicate-item":
            bad = Group(tableName: "Scale", columnName: "Scale", precedence: 11, items: [
                Item(name: "X", expression: "SELECTEDMEASURE()", ordinal: 0), Item(name: "x", expression: "1", ordinal: 1)])
        case "table-name":
            bad = Group(tableName: "Financials", columnName: "Scale", precedence: 11, items: Self.scale.items)
        case "no-items":
            bad = Group(tableName: "Scale", columnName: "Scale", precedence: 11, items: [])
        default:
            bad = Group(tableName: "Scale", columnName: "Scale", precedence: 10, items: Self.scale.items)
        }
        var writer = try MetadataWriter(sqlite: created)
        #expect(throws: (any Error).self) { try writer.apply(.upsertCalculationGroup(previousName: nil, group: bad)) }
        #expect(try ModelMetadata(sqlite: try writer.serialize()).calculationGroupDefinitions == [Self.scenario])
    }

    static func discouraged() throws -> Data {
        var writer = try MetadataWriter(sqlite: try CalcGroupSteps.baseSqlite())
        try writer.apply(.setDiscourageImplicitMeasures(true))
        return try writer.serialize()
    }

    // MARK: T010 — mô hình trong bộ nhớ khớp mô hình đọc lại

    /// Phần mô hình hiệu lực bị nhóm tính toán chạm tới, để so đường áp trong bộ nhớ với đường ghi rồi đọc lại.
    static func footprint(_ m: ModelMetadata) -> [String] {
        let user = m.tables.filter(\.isUserTable)
        let names = Dictionary(m.columns.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        // `lineageTag` của bảng mới do mỗi đường tự sinh; giữ khi sửa đã có test `editThenSecondGroup`.
        return user.map { "table \($0.name) hidden=\($0.isHidden)" }
            + m.columns.filter { c in user.contains { $0.name == c.tableName } && c.kind != .rowNumber }.map {
                "column \($0.tableName)[\($0.name)] \($0.dataType.rawValue) hidden=\($0.isHidden) sum=\($0.summarizeBy) "
                    + "src=\($0.sourceColumn ?? "∅") fmt=\($0.formatString ?? "∅") sort=\($0.sortByColumnID.flatMap { names[$0] } ?? "∅")"
            }.sorted()
            + m.calculationGroupDefinitions.map { "group \($0)" }
            + ["discourage=\(m.discourageImplicitMeasures)", "legacy=\(m.legacyCalculationGroupTables)"]
            + m.modelAnnotations.filter { ["PBI_QueryOrder", "PBI_ProTooling", Group.annotationKey].contains($0.key) }.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
    }

    static let editSequences: [[ModelEdit]] = [
        [.setDiscourageImplicitMeasures(true), .upsertCalculationGroup(previousName: nil, group: itemsGroup)],
        [.setDiscourageImplicitMeasures(true), .upsertCalculationGroup(previousName: nil, group: itemsGroup),
         .upsertCalculationGroup(previousName: "Calculation group", group: scenario), .upsertCalculationGroup(previousName: nil, group: scale)],
        [.setDiscourageImplicitMeasures(true), .upsertCalculationGroup(previousName: nil, group: scenario),
         .upsertCalculationGroup(previousName: nil, group: scale), .deleteCalculationGroup(tableName: "Scale"), .deleteCalculationGroup(tableName: "Scenario")],
        [.setDiscourageImplicitMeasures(true)],
        [.setDiscourageImplicitMeasures(true), .setDiscourageImplicitMeasures(false)],
    ]

    @Test("T010: áp trong bộ nhớ khớp đọc lại từ metadata.sqlitedb đã ghi", arguments: editSequences.indices)
    func inMemoryMatchesWritten(index: Int) throws {
        let base = try CalcGroupSteps.baseSqlite()
        var writer = try MetadataWriter(sqlite: base)
        for edit in Self.editSequences[index] { try writer.apply(edit) }
        let written = try ModelMetadata(sqlite: try writer.serialize())
        let applied = try ModelMetadata(sqlite: base).applying(ModelEdits(Self.editSequences[index]))
        let (a, b) = (Self.footprint(applied), Self.footprint(written))
        #expect(a == b, "chỉ trong bộ nhớ: \(a.filter { !b.contains($0) }) — chỉ khi đọc lại: \(b.filter { !a.contains($0) })")
    }

    @Test("T010: setDiscourageImplicitMeasures ghi Model.DiscourageImplicitMeasures; tắt khi còn nhóm bị từ chối ở cả hai đường")
    func discourageFlag() throws {
        let on = try Self.discouraged()
        #expect(try CalcGroupSteps.rows(on, "SELECT DiscourageImplicitMeasures FROM Model") == [["1"]])
        #expect(try ModelMetadata(sqlite: on).discourageImplicitMeasures)
        let grouped = try Self.write([.upsertCalculationGroup(previousName: nil, group: Self.scale)], on: on)
        var writer = try MetadataWriter(sqlite: grouped)
        #expect(throws: (any Error).self) { try writer.apply(.setDiscourageImplicitMeasures(false)) }
        #expect(throws: (any Error).self) { try ModelMetadata(sqlite: grouped).applying(ModelEdits([.setDiscourageImplicitMeasures(false)])) }
        // Nhóm khi mô hình chưa bật: Desktop không mở mô hình như vậy, nên cả hai đường từ chối.
        var plain = try MetadataWriter(sqlite: try CalcGroupSteps.baseSqlite())
        #expect(throws: (any Error).self) { try plain.apply(.upsertCalculationGroup(previousName: nil, group: Self.scale)) }
        #expect(throws: (any Error).self) { try ModelMetadata(sqlite: try CalcGroupSteps.baseSqlite()).applying(ModelEdits([.upsertCalculationGroup(previousName: nil, group: Self.scale)])) }
    }

    @Test("T010: PBIXWriter ghi .pbix Desktop 02-items qua kiểm sau ghi: thêm, sửa, xoá nhóm")
    func pbixRoundTrip() throws {
        var changes = PBIXChanges()
        changes.modelEdits.append(.upsertCalculationGroup(previousName: nil, group: Self.scale))
        changes.modelEdits.append(.upsertCalculationGroup(previousName: "Calculation group", group: Self.scenario))
        let data = try PBIXWriter.build(source: CalcGroupSteps.pbix("02-items"), changes: changes).data
        let (abf, _) = try PBIXFile(data: data).loadDataModel()
        let model = try ModelMetadata(sqlite: try abf.contents(named: "metadata.sqlitedb"))
        #expect(model.calculationGroupDefinitions == [Self.scenario, Self.scale])
    }

    /// Dòng đã lưu của bảng nhóm (cột tên mục, `Ordinal`) theo thứ tự lưu trữ.
    static func storedRows(_ data: Data, table: String) throws -> [String] {
        let (abf, _) = try PBIXFile(data: data).loadDataModel()
        let model = try ModelMetadata(sqlite: try abf.contents(named: "metadata.sqlitedb"))
        let columns = try VertiPaq.decodeTable(table, metadata: model, abf: abf)
        return (0..<(columns.first?.count ?? 0)).map { row in columns.map { $0[row].description }.joined(separator: "|") }
    }

    @Test("Cổng SC-002: dòng bảng nhóm lưu theo thứ tự ID mục như Desktop (Ordinal mang thứ tự hiển thị), không theo thứ tự hiển thị")
    func storedRowsFollowItemIDs() throws {
        var changes = PBIXChanges()
        changes.modelEdits.append(.upsertCalculationGroup(previousName: "Calculation group", group: Self.scenario))
        changes.modelEdits.append(.upsertCalculationGroup(previousName: nil, group: Self.scale))
        let data = try PBIXWriter.build(source: CalcGroupSteps.pbix("02-items"), changes: changes).data
        let desktop = try Data(contentsOf: CalcGroupSteps.pbix("07-group2"))
        #expect(try Self.storedRows(data, table: "Scenario") == (try Self.storedRows(desktop, table: "Scenario")))
        #expect(try Self.storedRows(data, table: "Scale") == ["Thousands|0"])
    }
}


/// Lỗi review đợt 025: cả đường ghi lẫn đường bộ nhớ.
@Suite("025 — review: chặn ghi nhóm sai")
struct CalculationGroupReviewFixTests {
    typealias Group = ModelMetadata.CalculationGroupDefinition
    typealias Item = ModelMetadata.CalculationItemDefinition

    /// Mỗi thao tác phải bị từ chối ở cả `MetadataWriter` lẫn `ModelMetadata.applying`.
    static func expectRefused(_ edit: ModelEdit, on sqlite: Data, _ comment: Comment) throws {
        var writer = try MetadataWriter(sqlite: sqlite)
        #expect(throws: (any Error).self, comment) { try writer.apply(edit) }
        #expect(throws: (any Error).self, comment) { try ModelMetadata(sqlite: sqlite).applying(ModelEdits([edit])) }
    }

    @Test("Nhóm mới hay đổi tên trùng tên bảng thường bị từ chối, không biến bảng Financials thành nhóm")
    func sameNameAsTableRefused() throws {
        let base = try CalculationGroupWriterTests.discouraged()
        let onFinancials = Group(tableName: "Financials", columnName: "Pick", precedence: 0,
                                 items: [Item(name: "A", expression: "SELECTEDMEASURE()", ordinal: 0)])
        try Self.expectRefused(.upsertCalculationGroup(previousName: nil, group: onFinancials), on: base, "nhóm mới tên Financials")
        try Self.expectRefused(.upsertCalculationGroup(previousName: "Financials", group: onFinancials), on: base, "sửa bảng thường như nhóm")
        let grouped = try CalculationGroupWriterTests.write([.upsertCalculationGroup(previousName: nil, group: CalculationGroupWriterTests.scale)], on: base)
        let again = Group(tableName: "Scale", columnName: "Scale", precedence: 12, items: [Item(name: "X", expression: "SELECTEDMEASURE()", ordinal: 0)])
        try Self.expectRefused(.upsertCalculationGroup(previousName: nil, group: again), on: grouped, "nhóm mới trùng tên nhóm có sẵn")
    }

    @Test("Mục có biểu thức trống bị từ chối")
    func emptyExpressionRefused() throws {
        let group = Group(tableName: "G", columnName: "G", precedence: 0, items: [Item(name: "Broken", expression: "  \n", ordinal: 0)])
        try Self.expectRefused(.upsertCalculationGroup(previousName: nil, group: group), on: try CalculationGroupWriterTests.discouraged(), "biểu thức trống")
    }

    @Test("Chuyển dạng cũ khi tên trong chú thích chỉ khác hoa thường: bộ nhớ khớp đọc lại, giữ tên bảng thật")
    func legacyCaseInsensitive() throws {
        var setup = try MetadataWriter(sqlite: try CalcGroupSteps.baseSqlite())
        try setup.apply(.addTable(NewTable(name: "Time Calc", columns: [
            NewTableColumn(name: "Calculation", values: .string(["Current", "Double"])),
            NewTableColumn(name: "Ordinal", values: .int64([0, 1])),
        ])))
        let legacy = [Group(tableName: "time calc", columnName: "Calculation", precedence: 5, items: [
            Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0), Item(name: "Double", expression: "SELECTEDMEASURE() * 2", ordinal: 1)])]
        try setup.apply(.setModelAnnotation(name: Group.annotationKey, value: String(decoding: try JSONEncoder().encode(legacy), as: UTF8.self)))
        let base = try setup.serialize()
        var writer = try MetadataWriter(sqlite: base)
        try writer.apply(.convertLegacyCalculationGroups)
        let written = try ModelMetadata(sqlite: try writer.serialize())
        let applied = try ModelMetadata(sqlite: base).applying(ModelEdits([.convertLegacyCalculationGroups]))
        #expect(written.calculationGroupDefinitions.map(\.tableName) == ["Time Calc"])
        #expect(CalculationGroupWriterTests.footprint(applied) == CalculationGroupWriterTests.footprint(written))
    }
}
