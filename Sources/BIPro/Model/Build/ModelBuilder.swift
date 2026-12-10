// Đợt 022 (T008, research R3): dựng tài liệu `.pbix` có dữ liệu từ `ModelDefinition`, dùng cho Load của mẫu `.pbit` và cho dự án `.pbip`
// không có `cache.abf`. Bắt đầu từ tài liệu trống (`NewDocument.blank()`) mang báo cáo của mẫu/dự án, đánh giá các truy vấn M theo thứ
// tự phụ thuộc (bảng tham chiếu bảng khác hoặc tham số) trong cùng môi trường với "Làm mới" (`SourceFunctions.bindings`), rồi đưa vào
// mô hình bằng các `ModelEdit` T3 đã qua cổng Desktop và lưu qua `DocumentSaver` (đọc lại, kiểm từng ô).
// Bảng Auto date/time trong định nghĩa không phát lại: `AutoDateTime.expand` tạo lại khi nạp bảng có cột ngày, như Desktop làm khi Load.

import ColumnStore
import Foundation
import MEngine
import PBIXKit

@MainActor
enum ModelBuilder {
    struct Result {
        /// Bytes `.pbix` đã lưu và đọc lại kiểm.
        var data: Data
        /// Bảng không nạp được → lý do (đã dịch theo ngôn ngữ giao diện).
        var tableErrors: [String: String]
        /// Phần định nghĩa bị bỏ (quan hệ tới bảng lỗi, measure sai…), để báo người dùng.
        var warnings: [String]
    }

    struct BuildError: Error, CustomStringConvertible {
        var description: String
    }

    /// `reportParts`: các phần báo cáo của mẫu/dự án (`Report/**`, `DiagramLayout`); rỗng thì giữ báo cáo một trang của tài liệu trống.
    static func build(_ def: ModelDefinition, reportParts: [String: Data], progress: RefreshProgressState?) async throws -> Result {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("BIPro-ModelBuilder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let baseURL = work.appendingPathComponent("base.pbix")
        try baseDocument(reportParts: reportParts).write(to: baseURL)

        let state = DocumentState(workspace: try Workspace(data: try Data(contentsOf: baseURL)), fileName: baseURL.lastPathComponent, fileURL: baseURL)
        let layout = state.layout
        // Quan hệ lấy đúng từ định nghĩa: tắt tự phát hiện trong lúc dựng, trả lại giá trị của tệp trước khi lưu.
        let autodetect = layout.autodetectRelationships
        layout.setAutodetectRelationships(false)
        layout.autoDatePreset = AutoDateTime.PresetNames(definition: def)

        var warnings: [String] = []
        let autoDate = def.annotations[AutoDateTime.modelAnnotation] ?? "1"
        try apply(state, [.setModelAnnotation(name: AutoDateTime.modelAnnotation, value: autoDate == "0" ? "0" : "1")], what: "Auto date/time")

        // 1. Truy vấn M theo thứ tự phụ thuộc.
        let tables = def.tables.filter { !$0.isAutoDateTable }
        let mTables = tables.compactMap { table -> (String, String)? in
            if case .m(let source) = table.partition { (table.name, source) } else { nil }
        }
        progress?.items = mTables.map { TableRefreshItem(id: $0.0, tableName: $0.0, status: .pending) }
        progress?.isRunning = true
        let evaluated = await evaluate(expressions: def.expressions.map { ($0.name, $0.expression) }, tables: mTables, progress: progress)
        progress?.isRunning = false

        var loaded: [LoadedTable] = []
        for table in tables {
            guard case .m(let source) = table.partition, let data = evaluated.tables[table.name] else { continue }
            loaded.append(LoadedTable(name: table.name, data: renamed(data, table: table), status: .new, queryText: source))
        }
        var queryEdits = def.expressions.map { ModelEdit.setQuery(name: $0.name, expression: $0.expression, description: $0.description) }
        // Thư mục truy vấn của truy vấn dùng chung và tham số (specs/024 US3).
        if !def.queryGroups.isEmpty {
            let folders = Dictionary(def.expressions.compactMap { e in e.queryGroup.map { (e.name, $0) } }, uniquingKeysWith: { a, _ in a })
            queryEdits.append(.syncQueryMetadata(ModelEdit.QueryMetadataSync(
                groups: def.queryGroups.enumerated().map { ModelMetadata.QueryGroupDefinition(folder: $0.element, description: def.queryGroupDescriptions[$0.element], order: def.queryGroupOrders[$0.element] ?? $0.offset) },
                queryGroupFolders: folders, tableDescriptions: [:], expressionDescriptions: [:], excludedFromRefresh: [])))
        }
        try apply(state, TableLoader.edits(for: loaded) + queryEdits, what: biN("nạp bảng", "loading tables"))

        // 2. Bảng và cột tính toán DAX (cần dữ liệu đã nạp).
        for table in tables {
            guard case .dax(let expression) = table.partition else { continue }
            do {
                let edit = try CalculatedEditor.tableEdit(name: table.name, expression: expression, engine: try state.workspace.daxEngine())
                try apply(state, [edit], what: table.name)
            } catch {
                warnings.append(biN("Bảng tính toán \(table.name) bị bỏ: \(reason(error))", "Calculated table \(table.name) was skipped: \(reason(error))"))
            }
        }
        let present = Set(state.workspace.metadata?.tables.map(\.name) ?? [])
        for table in tables where present.contains(table.name) {
            for column in table.columns {
                guard let expression = column.expression else { continue }
                do {
                    let edit = try CalculatedEditor.columnEdit(table: table.name, name: column.name, expression: expression,
                                                               engine: try state.workspace.daxEngine())
                    try apply(state, [edit], what: "\(table.name)[\(column.name)]")
                } catch {
                    warnings.append(biN("Cột tính toán \(table.name)[\(column.name)] bị bỏ: \(reason(error))",
                                        "Calculated column \(table.name)[\(column.name)] was skipped: \(reason(error))"))
                }
            }
        }

        // 3. Thuộc tính cột/bảng, measure, quan hệ.
        let model = state.workspace.metadata
        var edits: [ModelEdit] = []
        for table in tables where present.contains(table.name) {
            if table.isHidden { edits.append(.updateTable(name: table.name, patch: TablePatch(isHidden: true))) }
            for column in table.columns {
                guard let existing = model?.columns.first(where: { $0.tableName == table.name && $0.name == column.name }) else { continue }
                if let patch = columnPatch(column, existing: existing) { edits.append(.updateColumn(table: table.name, name: column.name, patch: patch)) }
            }
            for measure in table.measures {
                edits.append(.addMeasure(NewMeasure(table: table.name, name: measure.name, expression: measure.expression,
                                                    formatString: measure.formatString, displayFolder: measure.displayFolder,
                                                    description: measure.description, isHidden: measure.isHidden)))
            }
        }
        for relationship in def.relationships {
            let ends = [relationship.fromTable, relationship.toTable]
            if ends.contains(where: { ModelDefinition.isAutoDateTableName($0) }) { continue }
            guard ends.allSatisfy(present.contains) else {
                warnings.append(biN("Quan hệ \(relationship.name) bị bỏ vì bảng \(ends.filter { !present.contains($0) }.joined(separator: ", ")) không nạp được.",
                                    "Relationship \(relationship.name) was skipped because table \(ends.filter { !present.contains($0) }.joined(separator: ", ")) could not be loaded."))
                continue
            }
            edits.append(.addRelationship(NewRelationship(
                name: relationship.name, fromTable: relationship.fromTable, fromColumn: relationship.fromColumn,
                toTable: relationship.toTable, toColumn: relationship.toColumn, isActive: relationship.isActive,
                crossFilteringBehavior: relationship.crossFilteringBehavior,
                joinOnDateBehavior: relationship.joinOnDateBehavior == "datePartOnly" ? 2 : 1)))
        }
        // Từng thao tác một: một measure sai không làm mất cả mô hình.
        for edit in edits {
            if let refusal = state.modelEditor.apply(edit) { warnings.append(refusal) }
        }
        // 4. Nhóm tính toán (specs/025 R5): sau measure; bật `discourageImplicitMeasures` trước (Desktop bắt buộc khi có nhóm).
        if def.discourageImplicitMeasures || !def.calculationGroups.isEmpty {
            if let refusal = state.modelEditor.apply(.setDiscourageImplicitMeasures(true)) { warnings.append(refusal) }
        }
        for group in def.calculationGroups {
            if let refusal = state.modelEditor.apply(.upsertCalculationGroup(previousName: nil, group: group)) {
                warnings.append(biN("Nhóm tính toán \(group.tableName) bị bỏ: \(refusal)", "Calculation group \(group.tableName) was skipped: \(refusal)"))
            }
        }
        layout.setAutodetectRelationships(autodetect)

        // 5. Lưu (đọc lại, kiểm) rồi trả bytes.
        let outURL = work.appendingPathComponent("built.pbix")
        try DocumentSaver.save(editor: layout, source: baseURL, to: outURL, expectedStamp: nil, readOnlyRoots: [], backupDirectory: work)
        return Result(data: try Data(contentsOf: outURL), tableErrors: evaluated.errors, warnings: warnings)
    }

    // MARK: - Tài liệu nền

    /// Tài liệu trống, thay báo cáo bằng `reportParts` (khi có) và thêm các phần khác của mẫu (`DiagramLayout`).
    /// `dataModel`: thay phần `DataModel` (ví dụ `cache.abf` của dự án `.pbip`, cùng định dạng).
    static func baseDocument(reportParts: [String: Data], dataModel: Data? = nil) throws -> Data {
        let blank = try ZipArchive(data: try NewDocument.blank())
        let replacesReport = reportParts.keys.contains { $0.hasPrefix("Report/") }
        var members: [(path: String, source: ZipWriter.Source)] = []
        var overrides: [String] = []
        for entry in blank.entries {
            if replacesReport, entry.path.hasPrefix("Report/") { continue }
            if entry.path == "[Content_Types].xml" { continue }
            let bytes: Data
            if entry.path == "DataModel", let dataModel { bytes = dataModel } else { bytes = try blank.read(entry) }
            members.append((entry.path, .bytes(bytes, method: entry.path == "DataModel" ? 0 : 8)))
            if !entry.path.contains("/") { overrides.append(entry.path) }
        }
        for (path, data) in reportParts.sorted(by: { $0.key < $1.key }) where path.hasPrefix("Report/") || path == "DiagramLayout" {
            members.append((path, .bytes(data, method: 8)))
            if !path.contains("/") { overrides.append(path) }
        }
        members.insert(("[Content_Types].xml", .bytes(contentTypes(overrides: overrides), method: 8)), at: 0)
        return try ZipWriter.write(members, modified: nil)
    }

    /// `[Content_Types].xml` như Desktop: `Settings`/`Metadata` là JSON, các phần gốc khác kiểu rỗng.
    private static func contentTypes(overrides: [String]) -> Data {
        let order = ["Version", "DataModel", "DiagramLayout", "Settings", "Metadata"]
        let parts = overrides.sorted { (order.firstIndex(of: $0) ?? 99, $0) < (order.firstIndex(of: $1) ?? 99, $1) }
        let lines = parts.map { part in
            #"<Override PartName="/\#(part)" ContentType="\#(part == "Settings" || part == "Metadata" ? "application/json" : "")" />"#
        }
        return Data([0xEF, 0xBB, 0xBF]) + Data((#"<?xml version="1.0" encoding="utf-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="json" ContentType="" />"#
            + lines.joined() + "</Types>").utf8)
    }

    // MARK: - Đánh giá M

    /// Đánh giá biểu thức (tham số, truy vấn không nạp) và truy vấn bảng theo thứ tự phụ thuộc. Truy vấn lỗi hoặc phụ thuộc truy vấn
    /// lỗi được ghi vào `errors`; phụ thuộc vòng cũng là lỗi.
    static func evaluate(expressions: [(String, String)], tables: [(String, String)], progress: RefreshProgressState?) async
        -> (tables: [String: TableData], errors: [String: String]) {
        let tableNames = Set(tables.map(\.0))
        let all = expressions + tables
        let names = all.map(\.0)
        var pending = all
        var bindings = SourceFunctions.bindings
        var results: [String: TableData] = [:]
        var errors: [String: String] = [:]
        var failed = Set<String>()
        while !pending.isEmpty {
            let resolved = Set(names).subtracting(pending.map(\.0))
            guard let index = pending.firstIndex(where: { item in
                references(in: item.1, among: names, excluding: item.0).isSubset(of: resolved)
            }) else {
                for (name, _) in pending where tableNames.contains(name) {
                    errors[name] = biN("Truy vấn phụ thuộc vòng.", "The query has a circular dependency.")
                    progress?.updateStatus(table: name, .failed(reason: errors[name]!))
                }
                break
            }
            let (name, source) = pending.remove(at: index)
            let needs = references(in: source, among: names, excluding: name)
            if let broken = needs.first(where: failed.contains) {
                failed.insert(name)
                if tableNames.contains(name) {
                    errors[name] = biN("Truy vấn dùng \(broken) bị lỗi.", "The query uses \(broken), which has an error.")
                    progress?.updateStatus(table: name, .failed(reason: errors[name]!))
                }
                continue
            }
            if tableNames.contains(name) { progress?.updateStatus(table: name, .running) }
            let snapshot = bindings
            let outcome: Swift.Result<MValue, Error> = await Task.detached(priority: .userInitiated) {
                do { return .success(try await MEvaluator(environment: MEnvironment(bindings: snapshot)).evaluate(source: source)) }
                catch { return .failure(error) }
            }.value
            switch outcome {
            case .success(let value):
                bindings[name] = value
                guard tableNames.contains(name) else { continue }
                if case .table(let data) = value {
                    results[name] = data
                    progress?.updateStatus(table: name, .succeeded(rowCount: data.rowCount, changed: true))
                } else {
                    failed.insert(name)
                    errors[name] = biN("Truy vấn trả về \(value.kindName), không phải bảng.", "The query returned \(value.kindName), not a table.")
                    progress?.updateStatus(table: name, .failed(reason: errors[name]!))
                }
            case .failure(let error):
                failed.insert(name)
                guard tableNames.contains(name) else { continue }
                errors[name] = (error as? MError)?.message ?? String(describing: error)
                progress?.updateStatus(table: name, .failed(reason: errors[name]!))
            }
        }
        return (results, errors)
    }

    /// Tên truy vấn khác mà `source` tham chiếu: định danh đứng riêng (`T_EnteredData`) hoặc trích dẫn (`#"Bảng 1"`).
    static func references(in source: String, among names: [String], excluding own: String) -> Set<String> {
        var found = Set<String>()
        for name in names where name != own {
            if source.contains("#\"\(name.replacingOccurrences(of: "\"", with: "\"\""))\"") { found.insert(name); continue }
            let escaped = NSRegularExpression.escapedPattern(for: name)
            if source.range(of: #"(?<![\w.#"])"# + escaped + #"(?![\w"])"#, options: .regularExpression) != nil { found.insert(name) }
        }
        return found
    }

    // MARK: - Cột

    /// Cột có `sourceColumn` khác tên hiển thị: đổi tên cột dữ liệu M cho khớp tên trong mô hình.
    private static func renamed(_ data: TableData, table: ModelDefinition.Table) -> TableData {
        var map: [String: String] = [:]
        for column in table.columns where column.expression == nil {
            if let source = column.sourceColumn, source != column.name { map[source] = column.name }
        }
        guard !map.isEmpty else { return data }
        let columns = data.columns.map { TableColumn(name: map[$0.name] ?? $0.name, data: $0.data, sourceType: $0.sourceType) }
        return (try? TableData(columns: columns)) ?? data
    }

    private static func columnPatch(_ column: ModelDefinition.Column, existing: ModelMetadata.Column) -> ColumnPatch? {
        var patch = ColumnPatch()
        var changed = false
        if column.isHidden != existing.isHidden { patch.isHidden = column.isHidden; changed = true }
        if let format = column.formatString, format != existing.formatString { patch.formatString = .set(format); changed = true }
        if let summarize = column.summarizeBy.flatMap(summarizeByCode), summarize != existing.summarizeBy {
            patch.summarizeBy = summarize; changed = true
        }
        if let category = column.dataCategory { patch.dataCategory = .set(category); changed = true }
        if let sortBy = column.sortByColumn { patch.sortBy = .set(sortBy); changed = true }
        if let folder = column.displayFolder { patch.displayFolder = .set(folder); changed = true }
        if let description = column.description { patch.description = .set(description); changed = true }
        if column.expression == nil, let wanted = column.dataType.flatMap(dataType), wanted != existing.dataType, wanted != .unknown {
            patch.dataType = wanted; changed = true
        }
        return changed ? patch : nil
    }

    /// Enum TOM `AggregateFunction`.
    static func summarizeByCode(_ name: String) -> Int? {
        ["default": 1, "none": 2, "sum": 3, "min": 4, "max": 5, "count": 6, "average": 7, "distinctCount": 8][name]
    }

    static func dataType(_ name: String) -> ModelMetadata.DataType? {
        ["string": .string, "int64": .int64, "double": .double, "dateTime": .dateTime, "decimal": .decimal,
         "boolean": .boolean, "binary": .binary][name]
    }

    // MARK: - Áp dụng

    private static func apply(_ state: DocumentState, _ edits: [ModelEdit], what: String) throws {
        guard !edits.isEmpty else { return }
        if let refusal = state.modelEditor.apply(edits) {
            throw BuildError(description: biN("Không dựng được mô hình (\(what)): \(refusal)", "Couldn't build the model (\(what)): \(refusal)"))
        }
    }

    private static func reason(_ error: Error) -> String {
        (error as? ModelEditError)?.reason ?? (error as? BuildError)?.description ?? "\(error)"
    }
}

extension AutoDateTime.PresetNames {
    /// Tên bảng ngày và quan hệ đã có trong định nghĩa: bảng mẫu `DateTableTemplate_<guid>`, mỗi quan hệ tới `LocalDateTable_<guid>`.
    init(definition def: ModelDefinition) {
        func guid(_ name: String, prefix: String) -> UUID? { name.hasPrefix(prefix) ? UUID(uuidString: String(name.dropFirst(prefix.count))) : nil }
        self.init()
        template = def.tables.lazy.compactMap { guid($0.name, prefix: AutoDateTime.templateTablePrefix) }.first
        for r in def.relationships {
            guard let table = guid(r.toTable, prefix: AutoDateTime.localTablePrefix), let relationship = UUID(uuidString: r.name) else { continue }
            local[Self.key(r.fromTable, r.fromColumn)] = Local(table: table, relationship: relationship)
        }
    }
}
