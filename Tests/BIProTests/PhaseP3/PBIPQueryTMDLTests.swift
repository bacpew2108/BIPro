import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// specs/024 US1 (SC-001, SC-002, hợp đồng M2–M4): sửa truy vấn dùng chung và tham số rồi ⌘S vào dự án Desktop cho TMDL trùng
/// tệp Desktop ghi sau cùng thao tác (golden `vm/pbip-params-steps`, QUAN-SAT §6). GUID mới thay bằng `<new>` trước khi so (R8).
@Suite("024 — Lưu .pbip ghi truy vấn, tham số vào TMDL như Desktop", .serialized)
@MainActor
struct PBIPQueryTMDLTests {
    static let stepsRoot = PhaseP2Fixtures.evidence.appendingPathComponent("vm/pbip-params-steps", isDirectory: true)
    static let model = "cvproj.SemanticModel/"
    static let threshold = #"IsParameterQuery=true, Type="Number", IsParameterQueryRequired=true]"#
    static let region = #"IsParameterQuery=true, List={"North", "South"}, DefaultValue="North", Type="Text", IsParameterQueryRequired=true]"#
    static let countries = "let\n    Source = Financials,\n    Countries = Table.Distinct(Table.SelectColumns(Source, {\"Country\"}))\nin\n    Countries"
    static let sorted = "let\n    Source = Financials,\n    Countries = Table.Distinct(Table.SelectColumns(Source, {\"Country\"})),\n"
        + "    Sorted = Table.Sort(Countries, {{\"Country\", Order.Ascending}})\nin\n    Sorted"

    static func pbip(_ step: String) -> URL {
        step == "00" ? PhaseP2Fixtures.pbipDesktop : stepsRoot.appendingPathComponent("\(step)/cvproj.pbip")
    }

    static func metadata(_ step: String) throws -> ModelMetadata {
        let url = pbip(step).deletingLastPathComponent().appendingPathComponent(model + ".pbi/cache.abf")
        let (abf, _) = try DataModelStream.decompress(try PhaseP2Fixtures.data(url))
        return try ModelMetadata(sqlite: try ABFBackup(data: abf).contents(named: "metadata.sqlitedb"))
    }

    /// Đồng bộ thư mục/thứ tự truy vấn như `QueryApply` phát: trạng thái đủ của mô hình, sửa theo `folders` và `order`.
    static func sync(_ meta: ModelMetadata, groups: [String]? = nil, folders: [String: String]? = nil,
                     order: [String]? = nil) -> ModelEdit {
        let groupDefs = groups.map { $0.enumerated().map { ModelMetadata.QueryGroupDefinition(folder: $0.element, description: nil, order: $0.offset) } }
        return .syncQueryMetadata(ModelEdit.QueryMetadataSync(
            groups: groupDefs ?? meta.queryGroups, queryGroupFolders: folders ?? meta.queryGroupFolders, tableDescriptions: [:],
            expressionDescriptions: [:], excludedFromRefresh: meta.excludedFromRefreshTables, queryOrder: order))
    }

    /// Bước golden: bước trước, thao tác BI Pro tương ứng thao tác Desktop.
    static let operations: [(step: String, previous: String, edits: (ModelMetadata) -> [ModelEdit])] = [
        ("01-first-param", "00", { _ in [.setQuery(name: "Threshold", expression: "10 meta [" + threshold, description: "Sales threshold")] }),
        ("02-param-add", "01-first-param", { _ in [.setQuery(name: "Region", expression: "\"North\" meta [" + region, description: "Sales region")] }),
        ("03-query-add", "02-param-add", { m in
            [.setQuery(name: "Countries", expression: countries), sync(m, groups: ["Helpers"], folders: ["Countries": "Helpers"])]
        }),
        ("04-param-value", "03-query-add", { _ in [.setQuery(name: "Threshold", expression: "20 meta [" + threshold)] }),
        ("05-param-list-value", "04-param-value", { _ in [.setQuery(name: "Region", expression: "\"South\" meta [" + region)] }),
        ("06-query-edit", "05-param-list-value", { _ in [.setQuery(name: "Countries", expression: sorted)] }),
        ("07-group-move", "06-query-edit", { m in [sync(m, folders: ["Countries": "Helpers", "Threshold": "Helpers"])] }),
        ("08-query-reorder", "07-group-move", { m in [sync(m, order: ["Financials", "Countries", "Threshold", "Region"])] }),
        ("09-query-rename", "08-query-reorder", { _ in [.setQuery(name: "CountryList", expression: sorted, previousName: "Countries")] }),
        ("10-query-delete", "09-query-rename", { _ in [.dropQuery(name: "CountryList")] }),
        ("11-all-delete", "10-query-delete", { _ in [.dropQuery(name: "Threshold"), .dropQuery(name: "Region")] }),
    ]

    /// Tệp của dự án ngoài `.pbi/` (đường dẫn tương đối → bytes).
    static func snapshot(_ root: URL) -> [String: Data] {
        var out: [String: Data] = [:]
        for rel in PBIPReader.files(under: root) where !rel.contains("/.pbi/") && !rel.hasPrefix(".pbi/") {
            out[rel] = try? Data(contentsOf: root.appendingPathComponent(rel))
        }
        return out
    }

    static let guid = try! Regex("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")

    /// Thay GUID không có trong `known` bằng `<new>` (research R8).
    static func masked(_ text: String, known: Set<String>) -> String {
        text.replacing(guid) { match in
            let value = String(text[match.range])
            return known.contains(value) ? value : "<new>"
        }
    }

    static func guids(_ files: [String: Data]) -> Set<String> {
        Set(files.values.flatMap { data -> [String] in
            let text = String(decoding: data, as: UTF8.self)
            return text.matches(of: guid).map { String(text[$0.range]) }
        })
    }

    @Test("SC-001/SC-002: mỗi thao tác cho tệp dự án trùng Desktop (GUID mới che), cache khớp expressions.tmdl",
          arguments: operations.map(\.step))
    func stepMatchesDesktop(_ step: String) async throws {
        let op = try #require(Self.operations.first { $0.step == step })
        let pbip = try PhaseP2Fixtures.copyProject(Self.pbip(op.previous))
        let root = pbip.deletingLastPathComponent()
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        defer { PBIPOpener.discard(opened.workingURL) }
        let before = Self.snapshot(root)
        let editor = try #require(state.modelEditor)
        #expect(editor.apply(op.edits(try Self.metadata(op.previous))) == nil)
        try state.saveToPBIPProject()
        #expect(state.pbip.lastRewritten.isEmpty, "\(state.pbip.lastRewritten)")

        let after = Self.snapshot(root)
        let desktop = Self.snapshot(Self.pbip(step).deletingLastPathComponent())
        let known = Self.guids(before)
        #expect(Set(after.keys) == Set(desktop.keys), "\(Set(after.keys).symmetricDifference(desktop.keys).sorted())")
        for path in Set(after.keys).union(desktop.keys).sorted() {
            let ours = Self.masked(String(decoding: after[path] ?? Data(), as: UTF8.self), known: known)
            let theirs = Self.masked(String(decoding: desktop[path] ?? Data(), as: UTF8.self), known: known)
            #expect(ours == theirs, "\(step): \(path)")
        }

        // M3: phần expression của cache.abf vừa lưu khớp expressions.tmdl (tên, M, mô tả, lineageTag).
        let saved = try savedMetadata(root)
        let tmdl = String(decoding: after[Self.model + "definition/expressions.tmdl"] ?? Data(), as: UTF8.self)
        let parsed = tmdl.isEmpty ? [] : try TMDLParser.parse(documents: [(path: "expressions.tmdl", text: tmdl)]).expressions
        #expect(parsed.map(\.name) == saved.expressions)
        for e in parsed {
            #expect(e.expression == saved.expressionBodies[e.name], "\(e.name)")
            #expect(e.description == saved.expressionDescriptions[e.name], "\(e.name)")
            #expect(e.other["lineageTag"] == saved.expressionLineageTags[e.name], "\(e.name)")
        }
    }

    func savedMetadata(_ root: URL) throws -> ModelMetadata {
        let data = try Data(contentsOf: root.appendingPathComponent(Self.model + ".pbi/cache.abf"))
        let (abf, _) = try DataModelStream.decompress(data)
        return try ModelMetadata(sqlite: try ABFBackup(data: abf).contents(named: "metadata.sqlitedb"))
    }

    // MARK: T024 — US3: mở dự án đọc đủ truy vấn, tham số, chú thích mô hình (FR-006–FR-008)

    /// Bản chép một bước, `prepare` sửa thư mục trước khi mở. Trả (trạng thái, thư mục, cảnh báo lúc mở).
    func open(_ step: String, prepare: ((URL) throws -> Void)? = nil) async throws -> (DocumentState, URL, [String]) {
        let pbip = try PhaseP2Fixtures.copyProject(Self.pbip(step))
        let root = pbip.deletingLastPathComponent()
        try prepare?(root)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        return (state, root, opened.warnings)
    }

    static func removeCache(_ root: URL) throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent(model + ".pbi/cache.abf"))
    }

    static func metadata(of state: DocumentState) throws -> ModelMetadata {
        try #require(state.workspace.metadata)
    }

    @Test("Không có cache: tham số và truy vấn dùng chung đọc từ TMDL đúng tên, M, mô tả, thứ tự, thư mục")
    func openWithoutCache() async throws {
        let (state, _, warnings) = try await open("03-query-add", prepare: Self.removeCache)
        defer { PBIPOpener.discard(state.fileURL!) }
        let meta = try Self.metadata(of: state)
        let desktop = try Self.metadata("03-query-add")
        #expect(meta.expressions == desktop.expressions)
        #expect(meta.expressionBodies == desktop.expressionBodies)
        #expect(meta.expressionDescriptions == desktop.expressionDescriptions)
        #expect(meta.queryGroupFolders["Countries"] == "Helpers", "\(warnings)")
        #expect(meta.modelAnnotations["PBI_QueryOrder"] == desktop.modelAnnotations["PBI_QueryOrder"])
    }

    @Test("Có cache: sửa giá trị tham số trong expressions.tmdl bên ngoài rồi mở lại: giá trị mới, không cảnh báo")
    func externalParameterEditApplies() async throws {
        let (state, _, warnings) = try await open("03-query-add") { root in
            let url = root.appendingPathComponent(Self.model + "definition/expressions.tmdl")
            let text = try String(contentsOf: url, encoding: .utf8)
            try text.replacingOccurrences(of: "expression Threshold = 10 meta", with: "expression Threshold = 30 meta")
                .write(to: url, atomically: true, encoding: .utf8)
        }
        defer { PBIPOpener.discard(state.fileURL!) }
        #expect(warnings.isEmpty, "\(warnings)")
        #expect(try Self.metadata(of: state).expressionBodies["Threshold"]?.hasPrefix("30 meta [") == true)
        #expect(try Self.metadata(of: state).expressionLineageTags["Threshold"] == "24d2f291-672d-4552-871a-69fa166445ac")
    }

    @Test("T031 (FR-007): chuyển thư mục truy vấn bên ngoài (06 → 07 của Desktop) áp dụng được, không cảnh báo, lưu không đổi tệp")
    func externalQueryGroupMoveApplies() async throws {
        let golden = Self.pbip("07-group-move").deletingLastPathComponent()
        let (state, root, warnings) = try await open("06-query-edit") { root in
            for rel in ["definition/expressions.tmdl", "definition/model.tmdl"] {
                let target = root.appendingPathComponent(Self.model + rel)
                try FileManager.default.removeItem(at: target)
                try FileManager.default.copyItem(at: golden.appendingPathComponent(Self.model + rel), to: target)
            }
        }
        defer { PBIPOpener.discard(state.fileURL!) }
        #expect(warnings.isEmpty, "\(warnings)")
        let meta = try Self.metadata(of: state), desktop = try Self.metadata("07-group-move")
        #expect(meta.queryGroupFolders == desktop.queryGroupFolders)
        #expect(meta.queryGroups == desktop.queryGroups)
        #expect(meta.excludedFromRefreshTables == desktop.excludedFromRefreshTables)
        let before = Self.snapshot(root)
        try state.saveToPBIPProject()
        let after = Self.snapshot(root)
        #expect(Set(before.keys).union(after.keys).filter { $0.hasSuffix(".tmdl") && before[$0] != after[$0] }.isEmpty)
    }

    @Test("T031 (FR-007): thêm thư mục có mô tả, thứ tự và chuyển tham số vào bên ngoài: áp dụng được, lưu không đổi tệp")
    func externalNewQueryGroupApplies() async throws {
        let (state, root, warnings) = try await open("07-group-move") { root in
            let model = root.appendingPathComponent(Self.model + "definition/model.tmdl")
            try (try String(contentsOf: model, encoding: .utf8)).replacingOccurrences(
                of: "queryGroup Helpers\r\n\r\n\tannotation PBI_QueryGroupOrder = 0\r\n\r\n",
                with: "queryGroup Helpers\r\n\r\n\tannotation PBI_QueryGroupOrder = 0\r\n\r\n/// Sales parameters\r\nqueryGroup Params\r\n\r\n\tannotation PBI_QueryGroupOrder = 1\r\n\r\n")
                .write(to: model, atomically: true, encoding: .utf8)
            let expressions = root.appendingPathComponent(Self.model + "definition/expressions.tmdl")
            let text = try String(contentsOf: expressions, encoding: .utf8)
            let regionTag = "\tlineageTag: 1fdc3a6e-ee35-47d6-beb9-5bcd369a4458\r\n"
            #expect(text.contains(regionTag))
            try text.replacingOccurrences(of: regionTag, with: regionTag + "\tqueryGroup: Params\r\n").write(to: expressions, atomically: true, encoding: .utf8)
        }
        defer { PBIPOpener.discard(state.fileURL!) }
        #expect(warnings.isEmpty, "\(warnings)")
        let meta = try Self.metadata(of: state)
        #expect(meta.queryGroupFolders["Region"] == "Params")
        #expect(meta.queryGroups.first { $0.folder == "Params" } == ModelMetadata.QueryGroupDefinition(folder: "Params", description: "Sales parameters", order: 1))
        let before = Self.snapshot(root)
        try state.saveToPBIPProject()
        let after = Self.snapshot(root)
        #expect(Set(before.keys).union(after.keys).filter { $0.hasSuffix(".tmdl") && before[$0] != after[$0] }.isEmpty)
    }

    @Test("M1: mở rồi lưu không sửa: không tệp TMDL nào đổi (pbip-desktop, pbip-params; có và không có cache)",
          arguments: ["00", "03-query-add"], [true, false])
    func openSaveRoundTrip(_ step: String, withCache: Bool) async throws {
        let prepare: ((URL) throws -> Void)? = withCache ? nil : { try Self.removeCache($0) }
        let (state, root, _) = try await open(step, prepare: prepare)
        defer { PBIPOpener.discard(state.fileURL!) }
        let before = Self.snapshot(root)
        try state.saveToPBIPProject()
        let after = Self.snapshot(root)
        let changed = Set(before.keys).union(after.keys).filter { $0.hasSuffix(".tmdl") && before[$0] != after[$0] }
        #expect(changed.isEmpty, "\(step) cache=\(withCache): \(changed.sorted())")
    }

    @Test("Dự án 0.5.x: tham số có trong cache nhưng không có expressions.tmdl: mở không xoá, lưu tạo tệp như Desktop")
    func legacyProjectWithoutExpressionsFile() async throws {
        let (state, root, _) = try await open("03-query-add") { root in
            try FileManager.default.removeItem(at: root.appendingPathComponent(Self.model + "definition/expressions.tmdl"))
        }
        defer { PBIPOpener.discard(state.fileURL!) }
        #expect(try Self.metadata(of: state).expressions == ["Threshold", "Region", "Countries"])
        try state.saveToPBIPProject()
        let written = try String(contentsOf: root.appendingPathComponent(Self.model + "definition/expressions.tmdl"), encoding: .utf8)
        let desktop = try String(contentsOf: Self.pbip("03-query-add").deletingLastPathComponent()
            .appendingPathComponent(Self.model + "definition/expressions.tmdl"), encoding: .utf8)
        #expect(written == desktop)
    }
}
