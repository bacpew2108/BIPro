import Foundation
import PBIXKit
import Testing
import DAXEngine
@testable import BIPro

/// specs/025 T025 (US3, FR-009, SC-005): nhóm tính toán dạng cũ của BI Pro 0.5.3 (bảng nạp hai cột + chú thích
/// `BIPro_CalculationGroups`) mở được, tính như cũ, và lần lưu kế tiếp tự chuyển sang nhóm thật (R8).
@MainActor
@Suite("025 — chuyển nhóm tính toán dạng cũ", .serialized)
struct CalculationGroupLegacyTests {
    static let group = ModelMetadata.CalculationGroupDefinition(tableName: "Time Calc", columnName: "Calculation", precedence: 5, items: [
        .init(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
        .init(name: "Double", expression: "SELECTEDMEASURE() * 2", ordinal: 1, formatStringExpression: "\"#,##0\""),
    ])

    /// Thao tác bản 0.5.3 phát khi tạo nhóm: bảng nạp thường rồi chú thích JSON.
    static var legacyEdits: [ModelEdit] {
        let json = String(decoding: try! JSONEncoder().encode([group]), as: UTF8.self)
        return [
            .addTable(NewTable(name: group.tableName, columns: [
                NewTableColumn(name: group.columnName, values: .string(group.items.map(\.name))),
                NewTableColumn(name: "Ordinal", values: .int64(group.items.map { Int64($0.ordinal) })),
            ])),
            .setModelAnnotation(name: ModelMetadata.CalculationGroupDefinition.annotationKey, value: json),
        ]
    }

    static func temp() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-legacy-cg-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func metadata(_ url: URL) throws -> ModelMetadata {
        let (abf, _) = try PBIXFile(url: url).loadDataModel()
        return try ModelMetadata(sqlite: try abf.contents(named: "metadata.sqlitedb"))
    }

    /// `.pbix` dạng cũ: bảng Sales (Enter data) + measure, lưu; rồi thêm nhóm như 0.5.3.
    static func legacyPBIX(in dir: URL) async throws -> URL {
        let blank = try NewDocument.blank()
        let source = dir.appendingPathComponent("blank.pbix")
        try blank.write(to: source)
        let state = DocumentState(workspace: try Workspace(data: blank), fileName: "blank.pbix", fileURL: source)
        var enter = EnterDataTable(name: "Sales")
        _ = try enter.paste("Region\tAmount\nNorth\t100\nSouth\t250\nEast\t300")
        #expect(await state.loadEnterData(enter) == nil)
        #expect(state.modelEditor.apply(.addMeasure(NewMeasure(table: "Sales", name: "Total Amount", expression: "SUM(Sales[Amount])"))) == nil)
        let sales = dir.appendingPathComponent("sales.pbix")
        var changes = try state.layout.makeChanges(archive: state.workspace.pbix.archive)
        changes.modelEdits = try TableLoader.writable(changes.modelEdits)
        _ = try PBIXWriter.save(source: source, to: sales, changes: changes)
        let legacy = dir.appendingPathComponent("legacy.pbix")
        var add = PBIXChanges()
        for edit in legacyEdits { add.modelEdits.append(edit) }
        _ = try PBIXWriter.save(source: sales, to: legacy, changes: add)
        return legacy
    }

    static func doubled(_ state: DocumentState) async throws -> Value? {
        let engine = try state.workspace.daxEngine()
        let result = try await engine.execute("EVALUATE ROW(\"V\", CALCULATE([Total Amount], 'Time Calc'[Calculation] = \"Double\"))")
        return result.tables.first?.rows.first?.first
    }

    @Test("Mở .pbix dạng cũ: không đánh dấu đã sửa, nhóm hiện, tính như cũ; lưu thành nhóm thật giữ ID, LineageTag; lưu lần hai không đổi")
    func pbixConvertsOnNextSave() async throws {
        let dir = try Self.temp()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try await Self.legacyPBIX(in: dir)
        let before = try Self.metadata(url)
        #expect(before.legacyCalculationGroupTables == ["Time Calc"])
        let table = try #require(before.tables.first { $0.name == "Time Calc" })

        let state = DocumentState(workspace: try Workspace(data: try Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        #expect(!state.layout.isDirty)
        #expect(state.workspace.metadata?.calculationGroupDefinitions == [Self.group])
        let value = try await Self.doubled(state)
        #expect(value == .double(1300) || value == .integer(1300))

        #expect(state.save())
        let after = try Self.metadata(url)
        #expect(after.legacyCalculationGroupTables.isEmpty)
        #expect(after.calculationGroupDefinitions == [Self.group])
        #expect(after.modelAnnotations[ModelMetadata.CalculationGroupDefinition.annotationKey] == nil)
        #expect(after.discourageImplicitMeasures)
        #expect(after.modelAnnotations["PBI_QueryOrder"].map { !$0.contains("Time Calc") } ?? true)
        let converted = try #require(after.tables.first { $0.name == "Time Calc" })
        #expect(converted.id == table.id && converted.lineageTag == table.lineageTag)
        #expect(after.partitionQueries["Time Calc"] == nil)
        #expect(!state.layout.isDirty)

        // Lưu lần hai (không sửa gì): tệp không đổi.
        let bytes = try Data(contentsOf: url)
        #expect(state.save())
        #expect(try Data(contentsOf: url) == bytes)

        // Mở lại: không còn dạng cũ, tính như cũ.
        let reopened = DocumentState(workspace: try Workspace(data: try Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        let again = try await Self.doubled(reopened)
        #expect(again == .double(1300) || again == .integer(1300))
    }

    @Test("Sửa thêm sau khi lưu chuyển dạng: lưu kế tiếp không chuyển lại, kiểm sau ghi đi qua")
    func editAfterConversion() async throws {
        let dir = try Self.temp()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try await Self.legacyPBIX(in: dir)
        let state = DocumentState(workspace: try Workspace(data: try Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        #expect(state.save())
        #expect(state.modelEditor.apply(.addMeasure(NewMeasure(table: "Sales", name: "Rows", expression: "COUNTROWS(Sales)"))) == nil)
        #expect(state.save())
        let after = try Self.metadata(url)
        #expect(after.measures.contains { $0.name == "Rows" })
        #expect(after.calculationGroupDefinitions == [Self.group])
    }

    @Test("Review: mở tệp dạng cũ, TMDL hiện đã bật discourageImplicitMeasures; tạo nhóm mới không hỏi lại, cả trước và sau khi lưu")
    func legacyActsConverted() async throws {
        let dir = try Self.temp()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try await Self.legacyPBIX(in: dir)
        let state = DocumentState(workspace: try Workspace(data: try Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        #expect(!state.layout.isDirty)
        #expect(state.layout.hasLegacyCalculationGroups)
        let model = try #require(state.workspace.tmdlDocuments.first { $0.path == "model.tmdl" })
        #expect(model.text.contains("\tdiscourageImplicitMeasures\n"))
        #expect(!state.calculationGroupNeedsImplicitMeasuresConsent)
        #expect(state.save())
        #expect(!state.calculationGroupNeedsImplicitMeasuresConsent)
        #expect(state.upsertCalculationGroup(previousName: nil, group: state.defaultCalculationGroup()) == nil)
        #expect(state.save())
        let after = try Self.metadata(url)
        #expect(after.calculationGroupDefinitions.map(\.tableName) == ["Time Calc", "Calculation group"])
        #expect(after.legacyCalculationGroupTables.isEmpty)
    }

    @Test("Lưu thành tệp khác khi chưa sửa gì: bản mới đã chuyển dạng")
    func saveAsConverts() async throws {
        let dir = try Self.temp()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try await Self.legacyPBIX(in: dir)
        let state = DocumentState(workspace: try Workspace(data: try Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        let copy = dir.appendingPathComponent("copy.pbix")
        try DocumentSaver.save(editor: state.layout, source: url, to: copy, expectedStamp: nil, readOnlyRoots: [], backupDirectory: dir)
        #expect(try Self.metadata(copy).legacyCalculationGroupTables.isEmpty)
        #expect(try Self.metadata(copy).calculationGroupDefinitions == [Self.group])
    }

    @Test("Dự án .pbip có nhóm dạng cũ: lưu thành khối calculationGroup, bỏ khỏi PBI_QueryOrder; tệp không liên quan trùng byte")
    func pbipConvertsOnNextSave() async throws {
        // Dự án Desktop (tham số, truy vấn) mà cache và TMDL có thêm nhóm dạng cũ, như sau khi 0.5.3 lưu.
        let pbip = try PhaseP2Fixtures.copyProject(PBIPQueryTMDLTests.pbip("03-query-add"))
        let root = pbip.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try await PBIPOpener.open(pbipURL: pbip)
        var add = PBIXChanges()
        for edit in Self.legacyEdits { add.modelEdits.append(edit) }
        let legacy = try PBIXWriter.build(source: first.workingURL, changes: add).data
        PBIPOpener.discard(first.workingURL)
        let model = root.appendingPathComponent(PBIPQueryTMDLTests.model)
        let archive = try ZipArchive(data: legacy)
        try archive.read(try #require(archive.entry("DataModel"))).write(to: model.appendingPathComponent(".pbi/cache.abf"))
        let legacyMeta = try ModelMetadata(sqlite: try PBIXFile(data: legacy).loadDataModel().0.contents(named: "metadata.sqlitedb"))
        #expect(legacyMeta.legacyCalculationGroupTables == ["Time Calc"])
        for doc in TMDLWriter.documents(for: legacyMeta) where doc.path == "model.tmdl" || doc.path == "tables/Time Calc.tmdl" {
            try doc.text.write(to: model.appendingPathComponent("definition/" + doc.path), atomically: true, encoding: .utf8)
        }

        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        defer { PBIPOpener.discard(state.fileURL!) }
        #expect(opened.warnings.isEmpty, "\(opened.warnings)")
        #expect(!state.layout.isDirty)
        #expect(state.layout.hasLegacyCalculationGroups)

        let snapshot = PBIPQueryTMDLTests.snapshot(root)
        try state.saveToPBIPProject()
        let saved = PBIPQueryTMDLTests.snapshot(root)
        let changed = Set(snapshot.keys).union(saved.keys).filter { $0.hasSuffix(".tmdl") && snapshot[$0] != saved[$0] }
        #expect(changed == [PBIPQueryTMDLTests.model + "definition/model.tmdl", PBIPQueryTMDLTests.model + "definition/tables/Time Calc.tmdl"],
                "\(changed.sorted())")
        let modelText = String(decoding: try #require(saved[PBIPQueryTMDLTests.model + "definition/model.tmdl"]), as: UTF8.self)
        #expect(modelText.contains("\tdiscourageImplicitMeasures\n") || modelText.contains("\tdiscourageImplicitMeasures\r\n"))
        #expect(!modelText.contains("BIPro_CalculationGroups"))
        let queryOrder = try #require(modelText.components(separatedBy: "\n").first { $0.contains("annotation PBI_QueryOrder") })
        #expect(!queryOrder.contains("Time Calc"))
        let tableText = String(decoding: try #require(saved[PBIPQueryTMDLTests.model + "definition/tables/Time Calc.tmdl"]), as: UTF8.self)
        #expect(tableText.contains("\tcalculationGroup") && tableText.contains("= calculationGroup"))
        let (abf, _) = try DataModelStream.decompress(try Data(contentsOf: model.appendingPathComponent(".pbi/cache.abf")))
        let cache = try ModelMetadata(sqlite: try ABFBackup(data: abf).contents(named: "metadata.sqlitedb"))
        #expect(cache.legacyCalculationGroupTables.isEmpty && cache.calculationGroupDefinitions == [Self.group])

        // Lưu lần hai: không tệp nào đổi.
        try state.saveToPBIPProject()
        let second = PBIPQueryTMDLTests.snapshot(root)
        #expect(Set(saved.keys).union(second.keys).filter { $0.hasSuffix(".tmdl") && saved[$0] != second[$0] }.isEmpty)
    }
}
