// Phase F, T062: Close & Apply của Query Editor đưa truy vấn vào mô hình qua ModelEditor (một bước ⌘Z chung, FR-080), thay bảng đã nạp
// khi sửa truy vấn, tôn trọng "Enable load" và từ chối kèm nơi dùng khi mất cột còn được dùng (FR-054). Metadata Nhom6 chỉ đọc.
import ColumnStore
import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase F: Close & Apply", .enabled(if: EFixtures.metadata != nil)) @MainActor struct QueryApplyTests {
    typealias Env = FieldEditingTests.Env
    let metadata = EFixtures.metadata!

    private func table(rows: Int = 6) throws -> TableData {
        try TableData(columns: [
            TableColumn(name: "Key", data: ColumnBuilder.integers((1...rows).map { Int64($0) })),
            TableColumn(name: "Region", data: ColumnBuilder.strings((1...rows).map { "r\($0 % 3)" })),
            TableColumn(name: "Qty", data: ColumnBuilder.integers((1...rows).map { Int64($0 * 10) })),
        ])
    }

    private func modelEditor(_ env: Env) -> ModelEditor {
        let base = metadata
        return ModelEditor(layout: env.editor) { edits in _ = try base.applying(edits) }
    }

    private func stateWithQuery(named name: String = "Sales2026") throws -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(from: LoadedTable(name: name, data: try table(),
                                         origin: LoadedOrigin(kind: .csv, location: "/khong/co/\(name).csv", itemName: name, itemKind: .file)))
        return state
    }

    private func tableEdits(_ env: Env) -> [(kind: String, name: String, query: String?)] {
        env.editor.modelEdits.items.compactMap { edit in
            switch edit {
            case .addTable(let t): ("add", t.name, t.queryExpression)
            case .replaceTable(_, let t): ("replace", t.name, t.queryExpression)
            case .dropTable(let name): ("drop", name, nil)
            default: nil
            }
        }
    }

    @Test func truyVanMoiThanhBangVoiMDesktopMotBuocHoanTac() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let editor = modelEditor(env)
        let state = try stateWithQuery()
        state.perform(.keepTopRows(4))
        let before = env.editor.undoDepth
        #expect(await state.closeAndApply(to: editor, existingTableNames: Set(metadata.tables.map(\.name))) == nil)
        #expect(env.editor.undoDepth == before + 1)
        let edits = tableEdits(env)
        #expect(edits.count == 1 && edits[0].kind == "add" && edits[0].name == "Sales2026")
        #expect(edits[0].query == state.selectedQuery?.source)
        #expect(edits[0].query?.contains(#"Table.FirstN(#"Changed Type",4)"#) == true)
        let effective = try metadata.applying(env.editor.modelEdits)
        #expect(effective.columns.filter { $0.tableName == "Sales2026" && $0.kind == .data }.map(\.name) == ["Key", "Region", "Qty"])
        #expect(effective.partitionQueries["Sales2026"] == edits[0].query)
        // Bảng nhận đúng 4 dòng của kết quả truy vấn (không phải 6 dòng gốc).
        let data = env.editor.modelEdits.tableData(in: effective).values.first
        #expect(data?.rowCount == 4)
        #expect(state.selectedQuery?.loadedTableName == "Sales2026" && state.selectedQuery?.isModified == false)
        #expect(!state.hasPendingChanges)

        env.editor.undo()
        #expect(env.editor.modelEdits.isEmpty)
    }

    @Test func ApDungLanHaiKhongDoiGiVaSuaTruyVanThanhThayBang() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let editor = modelEditor(env)
        let state = try stateWithQuery()
        let existing = Set(metadata.tables.map(\.name))
        #expect(await state.closeAndApply(to: editor, existingTableNames: existing) == nil)
        let depth = env.editor.undoDepth
        #expect(!state.hasUnappliedQueries)
        #expect(await state.closeAndApply(to: editor, existingTableNames: existing.union(["Sales2026"])) == nil)
        #expect(env.editor.undoDepth == depth)   // không có gì để áp

        state.perform(.removeColumns(["Qty"]))
        #expect(state.hasUnappliedQueries)
        #expect(await state.closeAndApply(to: editor, existingTableNames: existing.union(["Sales2026"])) == nil)
        #expect(tableEdits(env).map(\.kind) == ["add", "replace"])
        let effective = try metadata.applying(env.editor.modelEdits)
        #expect(effective.columns.filter { $0.tableName == "Sales2026" && $0.kind == .data }.map(\.name) == ["Key", "Region"])
        #expect(effective.partitionQueries["Sales2026"]?.contains("Table.RemoveColumns") == true)
    }

    @Test func tatEnableLoadGoBangDaNap() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let editor = modelEditor(env)
        let state = try stateWithQuery()
        let existing = Set(metadata.tables.map(\.name))
        #expect(await state.closeAndApply(to: editor, existingTableNames: existing) == nil)
        state.setEnableLoad(try #require(state.selectedQueryID), false)
        #expect(state.hasUnappliedQueries)
        #expect(await state.closeAndApply(to: editor, existingTableNames: existing.union(["Sales2026"])) == nil)
        #expect(tableEdits(env).map(\.kind) == ["add", "drop"])
        #expect(try !metadata.applying(env.editor.modelEdits).tables.contains { $0.name == "Sales2026" })
        #expect(state.selectedQuery?.loadedTableName == nil)
    }

    @Test func applyReevaluatesLoadedQueriesThatDependOnAnEditedQuery() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let editor = modelEditor(env)
        let state = try stateWithQuery()
        let dependentSource = "let Source = Sales2026, Filtered = Table.LastN(Source, 4) in Filtered"
        state.addQuery(QueryEditorState.model(name: "Dependent", source: dependentSource, tableName: nil, locked: false), base: nil)
        let existing = Set(metadata.tables.map(\.name))
        #expect(await state.closeAndApply(to: editor, existingTableNames: existing) == nil)

        let reopened = QueryEditorState()
        let source = try #require(state.queries.first)
        reopened.addQuery(QueryEditorState.model(name: source.name, source: source.source, tableName: source.loadedTableName, locked: true),
                          base: try table())
        let dependent = QueryEditorState.model(name: "Dependent", source: dependentSource, tableName: "Dependent", locked: true)
        reopened.addQuery(dependent, base: try table(rows: 4))
        reopened.perform(.keepTopRows(2))
        reopened.selectQuery(dependent.id)
        await reopened.refresh()
        #expect(reopened.preview?.rowCount == 2)
        #expect(await reopened.closeAndApply(to: editor, existingTableNames: existing.union(["Sales2026", "Dependent"])) == nil)

        let effective = try metadata.applying(env.editor.modelEdits)
        #expect(env.editor.modelEdits.tableData(in: effective).values.map(\.rowCount).sorted() == [2, 2])
        #expect(effective.partitionQueries["Dependent"] == dependent.source)
        #expect(!reopened.hasPendingChanges && !reopened.canUndo)
        await reopened.refresh()
        #expect(reopened.preview?.rowCount == 2)
    }

    @Test func previewIsLimitedAndApplyUsesAllRows() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let state = QueryEditorState()
        state.addQuery(from: LoadedTable(name: "Sales2026", data: try table(rows: 1_005)))
        state.perform(.reverseRows)
        await state.refresh()
        #expect(state.preview?.rowCount == 1_000)
        #expect(state.preview?.value(row: 0, column: 0) == .integer(1_005))
        #expect(await state.closeAndApply(to: modelEditor(env), existingTableNames: Set(metadata.tables.map(\.name))) == nil)
        let effective = try metadata.applying(env.editor.modelEdits)
        let loaded = try #require(env.editor.modelEdits.tableData(in: effective).values.first)
        #expect(loaded.rowCount == 1_005)
    }

    /// Truy vấn chưa từng nạp mà tắt Enable load không tạo bảng; nó được lưu thành truy vấn không nạp (dòng `Expression`, VM-F8), một lần duy nhất.
    @Test func truyVanTatEnableLoadChuaNapKhongTaoBang() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let state = try stateWithQuery()
        let query = try #require(state.selectedQuery)
        state.setEnableLoad(query.id, false)
        #expect(state.hasUnappliedQueries)
        #expect(await state.closeAndApply(to: modelEditor(env), existingTableNames: []) == nil)
        #expect(tableEdits(env).isEmpty)
        let saved = env.editor.modelEdits.items.compactMap { edit -> String? in if case .setQuery(let name, _, _, _) = edit { name } else { nil } }
        #expect(saved == [query.name])
        #expect(!state.hasUnappliedQueries)
        #expect(state.selectedQuery?.savedQueryName == query.name)
    }

    @Test func buocLoiTraLyDoVaKhongDoiGi() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let state = try stateWithQuery()
        state.perform(.keepTopRows(2))
        #expect(state.setExpression(at: 3, #"Table.SelectRows(#"Changed Type", each [KhongCo] > 1)"#) == nil)
        let before = env.editor.undoDepth
        let reason = await state.closeAndApply(to: modelEditor(env), existingTableNames: [])
        #expect(reason?.contains("Sales2026") == true)
        #expect(env.editor.undoDepth == before && tableEdits(env).isEmpty)
        #expect(state.hasPendingChanges)
    }

    @Test func mauThuanTenBangBiTuChoiTatCaHoacKhong() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let existing = metadata.userTables[0].name
        let state = try stateWithQuery(named: existing)
        // Tên truy vấn trùng bảng đã có: bảng nạp được đặt tên khử trùng, không đè bảng của mô hình.
        #expect(await state.closeAndApply(to: modelEditor(env), existingTableNames: Set(metadata.tables.map(\.name))) == nil)
        let added = try #require(tableEdits(env).first)
        #expect(added.name != existing && added.name.hasPrefix(existing))
    }

    @Test func matCotDangDuocDungBiTuChoiKemNoiDung() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let editor = modelEditor(env)
        let state = try stateWithQuery()
        let existing = Set(metadata.tables.map(\.name))
        #expect(await state.closeAndApply(to: editor, existingTableNames: existing) == nil)
        #expect(editor.apply(.addMeasure(NewMeasure(table: "Sales2026", name: "Tong Qty", expression: "SUM(Sales2026[Qty])"))) == nil)

        state.perform(.removeColumns(["Qty"]))
        let depth = env.editor.undoDepth
        let reason = await state.closeAndApply(to: editor, existingTableNames: existing.union(["Sales2026"]))
        #expect(reason?.contains("Qty") == true && reason?.contains("Tong Qty") == true)
        #expect(env.editor.undoDepth == depth)
        #expect(state.hasPendingChanges && state.selectedQuery?.isModified == true)
    }

    // MARK: specs/024 T014 — đổi tên dùng setQuery(previousName:) để giữ lineageTag (research R4)

    static func paramsMetadata() throws -> ModelMetadata {
        let url = PhaseP2Fixtures.evidence.appendingPathComponent("vm/pbip-params-steps/08-query-reorder/cvproj.SemanticModel/.pbi/cache.abf")
        let (abf, _) = try DataModelStream.decompress(try PhaseP2Fixtures.data(url))
        return try ModelMetadata(sqlite: try ABFBackup(data: abf).contents(named: "metadata.sqlitedb"))
    }

    @Test("Đổi tên tham số và truy vấn tắt nạp: mỗi cái đúng một setQuery(previousName:), không dropQuery; lineageTag giữ")
    func renameUsesPreviousName() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let meta = try Self.paramsMetadata()
        let editor = ModelEditor(layout: env.editor) { edits in _ = try meta.applying(edits) }
        let state = QueryEditorState()
        state.addQueries(from: meta, tableData: { _ in nil })
        var threshold = try #require(state.parameters.first { $0.name == "Threshold" })
        threshold.name = "Ngưỡng"
        if case .failure(let error) = state.updateParameter(threshold) { Issue.record("\(error)") }
        let countries = try #require(state.queries.first { $0.name == "Countries" })
        #expect(state.renameQuery(countries.id, to: "CountryList") == nil)

        #expect(await state.closeAndApply(to: editor, existingTableNames: Set(meta.tables.map(\.name))) == nil)
        let items = env.editor.modelEdits.items
        #expect(!items.contains { if case .dropQuery = $0 { true } else { false } })
        let renames = items.compactMap { edit -> String? in
            guard case .setQuery(let name, _, _, let previous?) = edit else { return nil }
            return "\(previous)→\(name)"
        }
        #expect(renames.sorted() == ["Countries→CountryList", "Threshold→Ngưỡng"])
        let effective = try meta.applying(env.editor.modelEdits)
        #expect(effective.expressionLineageTags["Ngưỡng"] == meta.expressionLineageTags["Threshold"])
        #expect(effective.expressionLineageTags["CountryList"] == meta.expressionLineageTags["Countries"])
        #expect(effective.expressions.count == 3)
    }

    /// Review 024: đổi chéo tên hai tham số trong một lần Apply. Sửa tại chỗ sẽ va tên đang còn; phải ra đúng như trước (Desktop đổi tên
    /// qua tên tạm cũng ra cùng kết quả).
    @Test("Đổi chéo tên hai tham số trong một lần Apply không bị từ chối")
    func swapParameterNames() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let meta = try Self.paramsMetadata()
        let editor = ModelEditor(layout: env.editor) { edits in _ = try meta.applying(edits) }
        let state = QueryEditorState()
        state.addQueries(from: meta, tableData: { _ in nil })
        var threshold = try #require(state.parameters.first { $0.name == "Threshold" })
        var region = try #require(state.parameters.first { $0.name == "Region" })
        threshold.name = "Tmp"
        if case .failure(let error) = state.updateParameter(threshold) { Issue.record("\(error)") }
        region.name = "Threshold"
        if case .failure(let error) = state.updateParameter(region) { Issue.record("\(error)") }
        threshold.name = "Region"
        if case .failure(let error) = state.updateParameter(threshold) { Issue.record("\(error)") }

        #expect(await state.closeAndApply(to: editor, existingTableNames: Set(meta.tables.map(\.name))) == nil)
        let effective = try meta.applying(env.editor.modelEdits)
        #expect(effective.expressionBodies["Threshold"] == meta.expressionBodies["Region"])
        #expect(effective.expressionBodies["Region"] == meta.expressionBodies["Threshold"])
        #expect(effective.expressions.count == meta.expressions.count)
    }

    /// Review 024: đổi tên truy vấn `Countries` rồi tạo tham số mới tên `Countries` trong cùng lần Apply: không được mất tham số mới.
    @Test("Tạo tham số lấy lại tên vừa đổi đi trong cùng lần Apply giữ cả hai")
    func newParameterReusesRenamedName() async throws {
        let env = try Env(); defer { env.cleanUp() }
        let meta = try Self.paramsMetadata()
        let editor = ModelEditor(layout: env.editor) { edits in _ = try meta.applying(edits) }
        let state = QueryEditorState()
        state.addQueries(from: meta, tableData: { _ in nil })
        let countries = try #require(state.queries.first { $0.name == "Countries" })
        #expect(state.renameQuery(countries.id, to: "CountryList") == nil)
        if case .failure(let error) = state.addParameter(QueryParameter(name: "Countries", type: .column(.decimal), currentValue: "5")) {
            Issue.record("\(error)")
        }

        #expect(await state.closeAndApply(to: editor, existingTableNames: Set(meta.tables.map(\.name))) == nil)
        let effective = try meta.applying(env.editor.modelEdits)
        #expect(effective.expressionBodies["CountryList"] == meta.expressionBodies["Countries"])
        #expect(effective.expressionBodies["Countries"]?.hasPrefix("5 meta") == true)
    }
}

