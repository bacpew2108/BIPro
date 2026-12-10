import Foundation
import PBIXKit
import SQLite3
import Testing
@testable import BIPro

/// specs/025 T016 (SC-001): tạo, sửa, xoá nhóm tính toán bằng `DocumentState` rồi ⌘S vào dự án Desktop cho tệp dự án trùng tệp Desktop
/// ghi sau cùng thao tác (golden `vm/calcgroup-steps`, QUAN-SAT §7). `lineageTag` mới thay bằng `<new>` trước khi so (R10).
@Suite("025 — Lưu .pbip ghi nhóm tính toán như Desktop", .serialized)
@MainActor
struct PBIPCalcGroupTests {
    typealias Group = ModelMetadata.CalculationGroupDefinition
    typealias Item = ModelMetadata.CalculationItemDefinition

    static let stepsRoot = PhaseP2Fixtures.evidence.appendingPathComponent("vm/calcgroup-steps", isDirectory: true)
    static let model = PBIPQueryTMDLTests.model
    static let share = "DIVIDE(SELECTEDMEASURE(), CALCULATE(SELECTEDMEASURE(), ALL(Financials)))"

    static func pbip(_ step: String) -> URL {
        step == "00" ? PBIPQueryTMDLTests.pbip("03-query-add") : stepsRoot.appendingPathComponent("\(step)/cvproj.pbip")
    }

    static func items(_ list: [(String, String, String?)]) -> [Item] {
        list.enumerated().map { Item(name: $1.0, expression: $1.1, ordinal: $0, formatStringExpression: $1.2) }
    }
    static let current = ("Current", "SELECTEDMEASURE()", String?.none)
    static let shareItem = ("Share", share, Optional("\"0.00%\""))
    static func double(_ n: Int) -> (String, String, String?) { ("Double", "SELECTEDMEASURE() * \(n)", nil) }

    nonisolated static let steps = ["01-group-new", "02-items", "03-item-reorder", "04-item-edit", "05-rename",
                                    "06-precedence", "07-group2", "08-item-delete", "09-group-delete", "10-all-delete"]

    /// Bước golden: bước trước, thao tác BI Pro tương ứng thao tác Desktop (nil là thành công).
    static let operations: [(step: String, previous: String, run: (DocumentState) -> String?)] = [
        ("01-group-new", "00", { s in s.upsertCalculationGroup(previousName: nil, group: s.defaultCalculationGroup(), discouragingImplicitMeasures: true) }),
        ("02-items", "01-group-new", { s in
            s.upsertCalculationGroup(previousName: "Calculation group", group: Group(
                tableName: "Calculation group", columnName: "Calculation group column", precedence: 0, items: items([current, double(2), shareItem])))
        }),
        ("03-item-reorder", "02-items", { s in
            s.upsertCalculationGroup(previousName: "Calculation group", group: Group(
                tableName: "Calculation group", columnName: "Calculation group column", precedence: 0, items: items([current, shareItem, double(2)])))
        }),
        ("04-item-edit", "03-item-reorder", { s in
            s.upsertCalculationGroup(previousName: "Calculation group", group: Group(
                tableName: "Calculation group", columnName: "Calculation group column", precedence: 0, items: items([current, shareItem, double(3)])))
        }),
        ("05-rename", "04-item-edit", { s in
            s.upsertCalculationGroup(previousName: "Calculation group", group: Group(
                tableName: "Scenario", columnName: "Scenario", precedence: 0, items: items([current, shareItem, double(3)])))
        }),
        ("06-precedence", "05-rename", { s in
            s.upsertCalculationGroup(previousName: "Scenario", group: Group(
                tableName: "Scenario", columnName: "Scenario", precedence: 10, items: items([current, shareItem, double(3)])))
        }),
        ("07-group2", "06-precedence", { s in
            let d = s.defaultCalculationGroup()
            return s.upsertCalculationGroup(previousName: nil, group: Group(
                tableName: "Scale", columnName: "Scale", precedence: d.precedence, items: items([("Thousands", "SELECTEDMEASURE() / 1000", nil)])))
        }),
        ("08-item-delete", "07-group2", { s in
            s.upsertCalculationGroup(previousName: "Scenario", group: Group(
                tableName: "Scenario", columnName: "Scenario", precedence: 10, items: items([current, shareItem])))
        }),
        ("09-group-delete", "08-item-delete", { s in s.deleteCalculationGroup(tableName: "Scale") }),
        ("10-all-delete", "09-group-delete", { s in s.deleteCalculationGroup(tableName: "Scenario") }),
    ]

    @Test("SC-001: mỗi thao tác cho tệp dự án trùng Desktop (lineageTag mới che); cache đọc lại đúng nhóm",
          arguments: steps)
    func stepMatchesDesktop(_ step: String) async throws {
        let op = try #require(Self.operations.first { $0.step == step })
        let pbip = try PhaseP2Fixtures.copyProject(Self.pbip(op.previous))
        let root = pbip.deletingLastPathComponent()
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        defer { PBIPOpener.discard(opened.workingURL) }
        let before = PBIPQueryTMDLTests.snapshot(root)
        #expect(op.run(state) == nil)
        try state.saveToPBIPProject()
        #expect(state.pbip.lastRewritten.isEmpty, "\(state.pbip.lastRewritten)")

        let after = PBIPQueryTMDLTests.snapshot(root).filter { $0.key != "cvproj.pbix" }
        // Bước ★ có thêm bản Save as `cvproj.pbix` của Desktop, không thuộc dự án.
        let desktop = PBIPQueryTMDLTests.snapshot(Self.pbip(step).deletingLastPathComponent()).filter { $0.key != "cvproj.pbix" }
        let known = PBIPQueryTMDLTests.guids(before)
        #expect(Set(after.keys) == Set(desktop.keys), "\(Set(after.keys).symmetricDifference(desktop.keys).sorted())")
        // `diagramLayout.json`: Desktop thêm nút ở vị trí tự xếp, đổi `nodeIndex` khi đổi tên, bỏ nút khi xoá bảng. BI Pro chưa làm cho
        // bảng mới nào (không riêng nhóm tính toán); giới hạn đã biết, ghi ở docs/STATE.md.
        for path in Set(after.keys).union(desktop.keys).sorted() where path != Self.model + "diagramLayout.json" {
            let ours = PBIPQueryTMDLTests.masked(String(decoding: after[path] ?? Data(), as: UTF8.self), known: known)
            let theirs = PBIPQueryTMDLTests.masked(String(decoding: desktop[path] ?? Data(), as: UTF8.self), known: known)
            #expect(ours == theirs, "\(step): \(path)\n--- ours\n\(ours)\n--- Desktop\n\(theirs)")
        }

        // Cache vừa lưu đọc lại đúng nhóm như Desktop ghi ở bước đó.
        let saved = try PBIPQueryTMDLTests().savedMetadata(root)
        let golden = try PBIPQueryTMDLTests().savedMetadata(Self.pbip(step).deletingLastPathComponent())
        #expect(saved.calculationGroupDefinitions == golden.calculationGroupDefinitions)
        #expect(saved.discourageImplicitMeasures == golden.discourageImplicitMeasures)

        // Bước ★: dòng TOM của nhóm trong cache vừa lưu như bản Save as `.pbix` của Desktop (bỏ ID, thời gian).
        let desktopPBIX = Self.stepsRoot.appendingPathComponent("\(step)/cvproj.pbix")
        if FileManager.default.fileExists(atPath: desktopPBIX.path) {
            let (abf, _) = try DataModelStream.decompress(try Data(contentsOf: root.appendingPathComponent(Self.model + ".pbi/cache.abf")))
            let ours = try ABFBackup(data: abf).contents(named: "metadata.sqlitedb")
            let theirs = try PBIXFile(data: try Data(contentsOf: desktopPBIX)).loadDataModel().0.contents(named: "metadata.sqlitedb")
            for table in saved.calculationGroupDefinitions.map(\.tableName) {
                #expect(try Self.tom(ours, table) == Self.tom(theirs, table), "\(step): \(table)")
            }
        }
        // Golden `pbip-calcgroup` (2026-12-09): tạo nhóm mặc định trên `03-query-add` cho đúng các tệp TMDL Desktop ghi.
        if step == "01-group-new" {
            let golden = Self.stepsRoot.deletingLastPathComponent().appendingPathComponent("pbip-calcgroup/definition")
            for name in ["model.tmdl", "tables/Calculation group.tmdl"] {
                let ours = PBIPQueryTMDLTests.masked(String(decoding: after[Self.model + "definition/" + name] ?? Data(), as: UTF8.self), known: known)
                let theirs = PBIPQueryTMDLTests.masked(try String(contentsOf: golden.appendingPathComponent(name), encoding: .utf8), known: known)
                #expect(ours == theirs, "pbip-calcgroup: \(name)")
            }
        }
    }

    /// Dòng TOM của nhóm `table` (hợp đồng T3), không ID và thời gian.
    static func tom(_ sqlite: Data, _ table: String) throws -> [String] {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-025-\(UUID().uuidString).sqlitedb")
        defer { try? FileManager.default.removeItem(at: url) }
        try sqlite.write(to: url)
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let queries = [
            "SELECT t.IsHidden, t.SystemFlags, cg.Precedence FROM [Table] t JOIN CalculationGroup cg ON cg.ID = t.CalculationGroupID WHERE t.Name = ?1",
            "SELECT p.Type, p.Mode, p.DataView, p.QueryDefinition, p.DataSourceID FROM Partition p JOIN [Table] t ON t.ID = p.TableID WHERE t.Name = ?1",
            """
            SELECT c.Type, COALESCE(c.ExplicitName, c.InferredName), c.ExplicitDataType, c.IsHidden, c.SummarizeBy, c.SourceColumn, c.FormatString,
                   (SELECT COALESCE(s.ExplicitName, s.InferredName) FROM [Column] s WHERE s.ID = c.SortByColumnID)
            FROM [Column] c JOIN [Table] t ON t.ID = c.TableID WHERE t.Name = ?1 AND c.Type <> 3 ORDER BY c.ID
            """,
            """
            SELECT ci.Ordinal, ci.Name, ci.Expression, ci.State, f.Expression, f.ObjectType FROM CalculationItem ci
            JOIN [Table] t ON t.CalculationGroupID = ci.CalculationGroupID
            LEFT JOIN FormatStringDefinition f ON f.ID = ci.FormatStringDefinitionID WHERE t.Name = ?1 ORDER BY ci.Ordinal
            """,
        ]
        var out: [String] = []
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for sql in queries {
            var stmt: OpaquePointer?
            try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK)
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, table, -1, transient)
            while sqlite3_step(stmt) == SQLITE_ROW {
                out.append((0..<sqlite3_column_count(stmt)).map { c in
                    sqlite3_column_type(stmt, c) == SQLITE_NULL ? "∅" : String(cString: sqlite3_column_text(stmt, c))
                }.joined(separator: " | "))
            }
        }
        return out
    }

    // MARK: T021 — US2: mở nhóm do Desktop tạo (FR-005 đến FR-007)

    /// Bản chép bước `step`, `prepare` sửa thư mục trước khi mở. Trả (trạng thái, thư mục, cảnh báo lúc mở).
    func open(_ step: String, prepare: ((URL) throws -> Void)? = nil) async throws -> (DocumentState, URL, [String]) {
        let pbip = try PhaseP2Fixtures.copyProject(Self.pbip(step))
        let root = pbip.deletingLastPathComponent()
        try? FileManager.default.removeItem(at: root.appendingPathComponent("cvproj.pbix"))
        try prepare?(root)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        return (state, root, opened.warnings)
    }

    static func removeCache(_ root: URL) throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent(model + ".pbi/cache.abf"))
    }

    @Test("Mở không có cache: nhóm đủ mục, precedence, chuỗi định dạng; là nhóm tính toán, không thành bảng nạp; DAX tính được",
          arguments: ["01-group-new", "07-group2"])
    func openWithoutCache(_ step: String) async throws {
        let (state, _, warnings) = try await open(step, prepare: Self.removeCache)
        defer { PBIPOpener.discard(state.fileURL!) }
        let meta = try #require(state.workspace.metadata)
        let desktop = try PBIPQueryTMDLTests().savedMetadata(Self.pbip(step).deletingLastPathComponent())
        #expect(meta.calculationGroupDefinitions == desktop.calculationGroupDefinitions, "\(warnings)")
        #expect(meta.discourageImplicitMeasures)
        #expect(meta.legacyCalculationGroupTables.isEmpty)
        for group in meta.calculationGroupDefinitions {
            #expect(meta.partitionQueries[group.tableName] == nil, "\(group.tableName) thành bảng nạp")
        }
        if step == "07-group2" {
            let engine = try state.workspace.daxEngine()
            // Nguồn Excel của Financials chỉ có trên VM: dùng measure hằng để kiểm mục tính được.
            let result = try await engine.execute("DEFINE MEASURE Financials[K] = 5000 EVALUATE ROW(\"V\", CALCULATE([K], 'Scale'[Scale] = \"Thousands\"))")
            let value = result.tables.first?.rows.first?.first
            #expect(value == .double(5) || value == .integer(5), "\(String(describing: result.tables.first?.rows))")
        }
    }

    @Test("Thay đổi ngoài: sửa biểu thức một mục trong tệp bảng nhóm rồi mở: biểu thức mới, không cảnh báo, lưu không đổi tệp")
    func externalItemEditApplies() async throws {
        let (state, root, warnings) = try await open("08-item-delete") { root in
            let url = root.appendingPathComponent(Self.model + "definition/tables/Scenario.tmdl")
            let text = try String(contentsOf: url, encoding: .utf8)
            try text.replacingOccurrences(of: "calculationItem Current = SELECTEDMEASURE()", with: "calculationItem Current = SELECTEDMEASURE() + 0")
                .write(to: url, atomically: true, encoding: .utf8)
        }
        defer { PBIPOpener.discard(state.fileURL!) }
        #expect(warnings.isEmpty, "\(warnings)")
        let group = try #require(state.workspace.metadata?.calculationGroupDefinitions.first { $0.tableName == "Scenario" })
        #expect(group.items.map(\.expression).first == "SELECTEDMEASURE() + 0")
        let before = PBIPQueryTMDLTests.snapshot(root)
        try state.saveToPBIPProject()
        let after = PBIPQueryTMDLTests.snapshot(root)
        #expect(Set(before.keys).union(after.keys).filter { $0.hasSuffix(".tmdl") && before[$0] != after[$0] }.isEmpty)
    }

    nonisolated static let roundTripSteps = steps

    @Test("Mở rồi lưu không sửa: 0 tệp TMDL đổi, có và không có cache", arguments: roundTripSteps, [true, false])
    func openSaveRoundTrip(_ step: String, withCache: Bool) async throws {
        let (state, root, _) = try await open(step, prepare: withCache ? nil : { try Self.removeCache($0) })
        defer { PBIPOpener.discard(state.fileURL!) }
        let before = PBIPQueryTMDLTests.snapshot(root)
        try state.saveToPBIPProject()
        let after = PBIPQueryTMDLTests.snapshot(root)
        let changed = Set(before.keys).union(after.keys).filter { $0.hasSuffix(".tmdl") && before[$0] != after[$0] }
        #expect(changed.isEmpty, "\(step) cache=\(withCache): \(changed.sorted())")
    }

    @Test("Đổi tên nhóm rồi lưu: DAX của tài liệu đang mở vẫn đọc được cột nhóm (trước và sau khi lưu)")
    func renameKeepsEngineData() async throws {
        let (state, _, _) = try await open("02-items")
        defer { PBIPOpener.discard(state.fileURL!) }
        #expect(state.upsertCalculationGroup(previousName: "Calculation group", group: ModelMetadata.CalculationGroupDefinition(
            tableName: "Scenario", columnName: "Scenario", precedence: 0, items: [
                .init(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
            ])) == nil)
        let query = "EVALUATE VALUES('Scenario'[Scenario])"
        let before = try await state.workspace.daxEngine().execute(query)
        #expect(before.tables.first?.rows.count == 1)
        try state.saveToPBIPProject()
        let after = try await state.workspace.daxEngine().execute(query)
        #expect(after.tables.first?.rows.count == 1)
    }

    @Test("T032: golden pbip-calcgroup (TMDL Desktop trên dự án 03-query-add, cache chưa có nhóm hoặc không cache): mở rồi lưu 0 tệp TMDL đổi",
          arguments: [true, false])
    func pbipCalcgroupGoldenRoundTrip(withCache: Bool) async throws {
        let golden = Self.stepsRoot.deletingLastPathComponent().appendingPathComponent("pbip-calcgroup/definition")
        let (state, root, warnings) = try await open("00") { root in
            let definition = root.appendingPathComponent(Self.model + "definition")
            try FileManager.default.removeItem(at: definition)
            try FileManager.default.copyItem(at: golden, to: definition)
            if !withCache { try Self.removeCache(root) }
        }
        defer { PBIPOpener.discard(state.fileURL!) }
        #expect(warnings.isEmpty, "\(warnings)")
        #expect(state.workspace.metadata?.calculationGroupDefinitions.map(\.tableName) == ["Calculation group"])
        let before = PBIPQueryTMDLTests.snapshot(root)
        try state.saveToPBIPProject()
        let after = PBIPQueryTMDLTests.snapshot(root)
        let changed = Set(before.keys).union(after.keys).filter { $0.hasSuffix(".tmdl") && before[$0] != after[$0] }
        #expect(changed.isEmpty, "cache=\(withCache): \(changed.sorted())")
    }

    @Test("T032: .pbix Desktop 07-group2 mở, thêm một measure, lưu: định nghĩa nhóm và dòng TOM nhóm giữ nguyên")
    func pbixKeepsGroupsOnUnrelatedEdit() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-025-pbix-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("cvproj.pbix")
        try FileManager.default.copyItem(at: Self.stepsRoot.appendingPathComponent("07-group2/cvproj.pbix"), to: source)
        let state = DocumentState(workspace: try Workspace(data: try Data(contentsOf: source)), fileName: "cvproj.pbix", fileURL: source)
        #expect(state.modelEditor.apply(.addMeasure(NewMeasure(table: "Financials", name: "Rows", expression: "COUNTROWS(Financials)"))) == nil)
        let out = dir.appendingPathComponent("out.pbix")
        try DocumentSaver.save(editor: state.layout, source: source, to: out, expectedStamp: nil, readOnlyRoots: [], backupDirectory: dir)
        let ours = try PBIXFile(data: try Data(contentsOf: out)).loadDataModel().0.contents(named: "metadata.sqlitedb")
        let theirs = try PBIXFile(data: try Data(contentsOf: source)).loadDataModel().0.contents(named: "metadata.sqlitedb")
        #expect(try ModelMetadata(sqlite: ours).calculationGroupDefinitions == ModelMetadata(sqlite: theirs).calculationGroupDefinitions)
        #expect(try ModelMetadata(sqlite: ours).measures.contains { $0.name == "Rows" })
        for table in ["Scenario", "Scale"] {
            #expect(try Self.tom(ours, table) == Self.tom(theirs, table), "\(table)")
        }
    }
}

