// Phase L Đợt 4 (T034–T036): Data Groups / Binning, Numeric Range & Fields Parameters, Calculation Groups.
import ColumnStore
import DAXEngine
import Foundation
import MEngine
import PBIXKit

// MARK: - L4-01: Data Groups & Binning

/// Một nhóm giá trị đặt tên trong chế độ List của Data Groups.
struct DataGroupBucket: Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var values: [String]

    init(id: UUID = UUID(), name: String, values: [String]) {
        self.id = id
        self.name = name
        self.values = values
    }
}

/// Đặc tả tạo cột nhóm / chia khoảng (Data Groups / Binning — L4-01).
struct DataGroupSpec: Hashable, Sendable {
    enum Mode: Hashable, Sendable {
        case list(groups: [DataGroupBucket], includeOther: Bool, otherLabel: String)
        case binBySize(size: Double, min: Double?, max: Double?)
        case binByCount(count: Int, min: Double?, max: Double?)
    }

    var name: String
    var sourceTable: String
    var sourceColumn: String
    var mode: Mode

    /// Biểu thức DAX cột tính toán tương ứng cho đặc tả nhóm.
    func daxExpression(columnType: ModelMetadata.DataType, minValue: Double? = nil, maxValue: Double? = nil) -> String {
        let escapedTable = sourceTable.replacingOccurrences(of: "'", with: "''")
        let escapedCol = sourceColumn.replacingOccurrences(of: "]", with: "]]")
        let colRef = "'\(escapedTable)'[\(escapedCol)]"

        switch mode {
        case .list(let groups, let includeOther, let otherLabel):
            let nonEmptyGroups = groups.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.values.isEmpty }
            let fallback: String
            if includeOther {
                let lbl = otherLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Other" : otherLabel
                fallback = Self.daxStringLiteral(lbl)
            } else {
                fallback = columnType.isNumeric ? "FORMAT(\(colRef), \"General Number\")" : colRef
            }
            guard !nonEmptyGroups.isEmpty else { return fallback }
            var branches: [String] = []
            for bucket in nonEmptyGroups {
                let literals = bucket.values.map { Self.daxValueLiteral($0, for: columnType) }.joined(separator: ", ")
                branches.append("\(colRef) IN {\(literals)}, \(Self.daxStringLiteral(bucket.name))")
            }
            return "SWITCH(TRUE(), \(branches.joined(separator: ", ")), \(fallback))"

        case .binBySize(let rawSize, let minOverride, _):
            let size = max(1e-9, abs(rawSize))
            let origin = minOverride ?? 0
            return Self.binExpression(colRef: colRef, size: size, origin: origin)

        case .binByCount(let rawCount, let minOverride, let maxOverride):
            let count = max(1, rawCount)
            let lo = minOverride ?? minValue ?? 0
            let hi = maxOverride ?? maxValue ?? (lo + Double(count))
            let span = max(1e-9, hi - lo)
            let size = span / Double(count)
            return Self.binExpression(colRef: colRef, size: size, origin: lo)
        }
    }

    private static func binExpression(colRef: String, size: Double, origin: Double) -> String {
        let sizeStr = formatNumber(size)
        if abs(origin) < 1e-12 {
            return "VAR _v = \(colRef) RETURN IF(ISBLANK(_v), BLANK(), INT(_v / \(sizeStr)) * \(sizeStr))"
        }
        let originStr = formatNumber(origin)
        return "VAR _v = \(colRef) RETURN IF(ISBLANK(_v), BLANK(), INT((_v - \(originStr)) / \(sizeStr)) * \(sizeStr) + \(originStr))"
    }

    private static func daxStringLiteral(_ raw: String) -> String {
        "\"" + raw.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func daxValueLiteral(_ raw: String, for type: ModelMetadata.DataType) -> String {
        switch type {
        case .int64, .double, .decimal:
            if let num = Double(raw.trimmingCharacters(in: .whitespaces)) {
                return formatNumber(num)
            }
            return daxStringLiteral(raw)
        case .boolean:
            let lower = raw.trimmingCharacters(in: .whitespaces).lowercased()
            if lower == "true" || lower == "1" { return "TRUE()" }
            if lower == "false" || lower == "0" { return "FALSE()" }
            return daxStringLiteral(raw)
        default:
            return daxStringLiteral(raw)
        }
    }

    static func formatNumber(_ value: Double) -> String {
        if value.rounded() == value, abs(value) < 1e15 {
            return String(Int64(value))
        }
        return String(format: "%.6g", value)
    }
}

// MARK: - L4-02: Model Parameters (Numeric Range & Fields)

/// Một mục trường trong Fields Parameter (L4-02).
struct FieldParameterItem: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var displayName: String
    var table: String
    var field: String
    var isMeasure: Bool
    var ordinal: Int

    init(id: UUID = UUID(), displayName: String, table: String, field: String, isMeasure: Bool, ordinal: Int) {
        self.id = id
        self.displayName = displayName
        self.table = table
        self.field = field
        self.isMeasure = isMeasure
        self.ordinal = ordinal
    }

    /// Chuỗi tham chiếu chuẩn DAX (`'Table'[Field]`, đầu ra của `NAMEOF`).
    var nameOfValue: String {
        let escapedTable = table.replacingOccurrences(of: "'", with: "''")
        let escapedField = field.replacingOccurrences(of: "]", with: "]]")
        return "'\(escapedTable)'[\(escapedField)]"
    }
}

/// Siêu dữ liệu Fields Parameter lưu trong chú thích mô hình `BIPro_FieldsParameters` (`PBI_ParameterMetadata` kind = 2).
struct FieldsParameterDefinition: Hashable, Codable, Sendable {
    static let annotationKey = "BIPro_FieldsParameters"

    var tableName: String
    var displayColumnName: String
    var fieldsColumnName: String
    var orderColumnName: String
    var items: [FieldParameterItem]

    static func loadAll(from metadata: ModelMetadata) -> [FieldsParameterDefinition] {
        guard let raw = metadata.modelAnnotations[annotationKey],
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([FieldsParameterDefinition].self, from: data) else {
            return []
        }
        return decoded
    }

    static func encode(_ definitions: [FieldsParameterDefinition]) -> String {
        guard let data = try? JSONEncoder().encode(definitions),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    /// Giải mã chuỗi `"'Table'[Field]"` về `(table, field)`.
    static func parseNameOf(_ raw: String) -> (table: String, field: String)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let openBracket = trimmed.lastIndex(of: "["), trimmed.hasSuffix("]") else { return nil }
        var tablePart = String(trimmed[..<openBracket]).trimmingCharacters(in: .whitespaces)
        if tablePart.hasPrefix("'"), tablePart.hasSuffix("'"), tablePart.count >= 2 {
            tablePart = String(tablePart.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        let fieldPart = String(trimmed[trimmed.index(after: openBracket)..<trimmed.index(before: trimmed.endIndex)])
            .replacingOccurrences(of: "]]", with: "]")
        guard !tablePart.isEmpty, !fieldPart.isEmpty else { return nil }
        return (tablePart, fieldPart)
    }
}

/// Đặc tả tạo tham số mô hình (`Modeling ▸ New parameter` — L4-02).
enum ModelParameterSpec: Hashable, Sendable {
    case numericRange(
        name: String,
        dataType: ModelMetadata.DataType,
        min: Double,
        max: Double,
        increment: Double,
        defaultValue: Double?,
        addSlicer: Bool
    )
    case fields(
        name: String,
        items: [FieldParameterItem],
        addSlicer: Bool
    )
}

// MARK: - Giải mã động Fields Parameter trên VisualDataLoader

enum FieldsParameterResolver {
    /// Nếu `spec` có trường trỏ vào cột hiển thị của bảng Fields Parameter, giải mã tên trường đang được lọc (theo `spec.filters`)
    /// và thay thế động vào `primary`, `secondary`, `measures` của `spec`. Không tốn truy vấn nếu visual không dùng Fields Parameter.
    static func resolve(spec: VisualQuerySpec, metadata: ModelMetadata?, engine: DAXEngine) async -> VisualQuerySpec {
        guard let metadata else { return spec }
        let defs = FieldsParameterDefinition.loadAll(from: metadata)
        guard !defs.isEmpty else { return spec }

        func findDef(table: String, column: String) -> FieldsParameterDefinition? {
            defs.first {
                $0.tableName.caseInsensitiveCompare(table) == .orderedSame
                    && $0.displayColumnName.caseInsensitiveCompare(column) == .orderedSame
            }
        }

        let usesParam = spec.primary.contains(where: { findDef(table: $0.column.table, column: $0.column.column) != nil })
            || spec.secondary.contains(where: { findDef(table: $0.column.table, column: $0.column.column) != nil })
            || spec.measures.contains(where: { findDef(table: $0.table, column: $0.measure) != nil })
        guard usesParam else { return spec }

        // Tránh ảnh hưởng chính slicer đang chọn Fields Parameter.
        if case .slicer = spec.shape { return spec }

        var cacheSelected: [String: [FieldParameterItem]] = [:]
        func selectedItems(for def: FieldsParameterDefinition) async -> [FieldParameterItem] {
            if let hit = cacheSelected[def.tableName] { return hit }
            let colRef = QueryColumn(table: def.tableName, column: def.displayColumnName).dax
            let query: String
            if spec.filters.isEmpty {
                query = "EVALUATE VALUES(\(colRef))"
            } else {
                let names = DAXQueryBuilder.filterNames(count: spec.filters.count)
                let vars = zip(names, spec.filters).map { "\tVAR \($0) = \($1.tableExpression)" }.joined(separator: "\n")
                let filterArgs = names.map { "KEEPFILTERS(\($0))" }.joined(separator: ", ")
                query = "DEFINE\n\(vars)\nEVALUATE CALCULATETABLE(VALUES(\(colRef)), \(filterArgs))"
            }
            let activeLabels: Set<String>
            if let res = try? await engine.execute(query), let rows = res.tables.first?.rows {
                activeLabels = Set(rows.compactMap { row -> String? in
                    guard case .string(let s)? = row.first else { return nil }
                    return s.lowercased()
                })
            } else {
                activeLabels = []
            }
            let ordered = def.items.sorted { $0.ordinal < $1.ordinal }
            let matched = ordered.filter { activeLabels.contains($0.displayName.lowercased()) }
            let resolved = matched.isEmpty ? Array(ordered.prefix(1)) : matched
            cacheSelected[def.tableName] = resolved
            return resolved
        }

        var out = spec
        var newPrimary: [GroupField] = []
        for g in spec.primary {
            if let def = findDef(table: g.column.table, column: g.column.column) {
                let items = await selectedItems(for: def)
                for item in items where !item.isMeasure {
                    let col = QueryColumn(table: item.table, column: item.field)
                    let info = FieldInfo(
                        queryRef: "\(item.table).\(item.field)",
                        displayName: item.displayName,
                        role: g.field.role,
                        formatString: metadata.columns.first(where: { $0.tableName == item.table && $0.name == item.field })?.formatString,
                        isMeasure: false
                    )
                    newPrimary.append(GroupField(field: info, column: col, sortBy: nil))
                }
            } else {
                newPrimary.append(g)
            }
        }
        out.primary = newPrimary

        var newSecondary: [GroupField] = []
        for g in spec.secondary {
            if let def = findDef(table: g.column.table, column: g.column.column) {
                let items = await selectedItems(for: def)
                for item in items where !item.isMeasure {
                    let col = QueryColumn(table: item.table, column: item.field)
                    let info = FieldInfo(
                        queryRef: "\(item.table).\(item.field)",
                        displayName: item.displayName,
                        role: g.field.role,
                        formatString: metadata.columns.first(where: { $0.tableName == item.table && $0.name == item.field })?.formatString,
                        isMeasure: false
                    )
                    newSecondary.append(GroupField(field: info, column: col, sortBy: nil))
                }
            } else {
                newSecondary.append(g)
            }
        }
        out.secondary = newSecondary

        var newMeasures: [QueryMeasure] = []
        for m in spec.measures {
            if let def = findDef(table: m.table, column: m.measure) {
                let items = await selectedItems(for: def)
                for item in items {
                    let fmt = item.isMeasure
                        ? metadata.measures.first(where: { $0.tableName == item.table && $0.name == item.field })?.formatString
                        : metadata.columns.first(where: { $0.tableName == item.table && $0.name == item.field })?.formatString
                    let info = FieldInfo(
                        queryRef: "\(item.table).\(item.field)",
                        displayName: item.displayName,
                        role: m.field.role,
                        formatString: fmt,
                        isMeasure: item.isMeasure
                    )
                    let agg: AggregateFunction? = item.isMeasure ? nil : .sum
                    newMeasures.append(QueryMeasure(
                        field: info,
                        table: item.table,
                        measure: item.field,
                        resultName: item.displayName,
                        ignore: m.ignore,
                        purpose: m.purpose,
                        aggregation: agg
                    ))
                }
            } else {
                newMeasures.append(m)
            }
        }
        out.measures = newMeasures
        return out
    }
}

// MARK: - DocumentState: Thao tác Modeling Phase L Đợt 4

extension DocumentState {
    /// L4-01: Tạo cột nhóm / chia khoảng (Data Group / Binning) trên bảng nguồn. Hoàn tác 1 bước bằng ⌘Z.
    @discardableResult
    func createDataGroup(_ spec: DataGroupSpec) async -> String? {
        if let blocker = modelEditingBlocker { return blocker }
        let trimmedName = spec.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return biN("Tên cột nhóm không được để trống.", "Group column name can't be empty.")
        }
        guard let metadata = workspace.metadata,
              let col = metadata.columns.first(where: {
                  $0.tableName.caseInsensitiveCompare(spec.sourceTable) == .orderedSame
                      && $0.name.caseInsensitiveCompare(spec.sourceColumn) == .orderedSame
              }) else {
            return biN("Không tìm thấy cột nguồn \(spec.sourceTable)[\(spec.sourceColumn)].", "Source column \(spec.sourceTable)[\(spec.sourceColumn)] not found.")
        }

        // Tính min/max thực tế của cột số nếu dùng chế độ binByCount mà chưa truyền tay.
        var detectedMin: Double?
        var detectedMax: Double?
        if case .binByCount(_, let lo, let hi) = spec.mode, (lo == nil || hi == nil) {
            let ws = self.workspace
            let table = col.tableName
            let colName = col.name
            let range: (Double?, Double?) = await Task.detached {
                guard let engine = try? ws.daxEngine() else { return (nil, nil) }
                let qCol = QueryColumn(table: table, column: colName).dax
                guard let res = try? await engine.execute("EVALUATE ROW(\"Min\", MIN(\(qCol)), \"Max\", MAX(\(qCol)))"),
                      let row = res.tables.first?.rows.first, row.count >= 2 else { return (nil, nil) }
                return (row[0].numericDouble, row[1].numericDouble)
            }.value
            detectedMin = range.0
            detectedMax = range.1
        }

        let expr = spec.daxExpression(columnType: col.dataType, minValue: detectedMin, maxValue: detectedMax)
        return await addCalculatedColumn(table: col.tableName, formula: "\(trimmedName) = \(expr)")
    }

    /// L4-02: Tạo tham số mô hình (Numeric Range / What-if hoặc Fields Parameter). Hoàn tác 1 bước bằng ⌘Z.
    @discardableResult
    func createModelParameter(_ spec: ModelParameterSpec) async -> String? {
        if let blocker = modelEditingBlocker { return blocker }
        guard let metadata = workspace.metadata else {
            return biN("File không có mô hình dữ liệu.", "The file has no data model.")
        }

        switch spec {
        case .numericRange(let rawName, let dataType, let minVal, let maxVal, let rawInc, let defaultValue, let addSlicer):
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                return biN("Tên tham số không được để trống.", "Parameter name can't be empty.")
            }
            guard rawInc > 0 else {
                return biN("Bước tăng phải lớn hơn 0.", "Increment must be greater than 0.")
            }
            guard maxVal >= minVal else {
                return biN("Giá trị tối đa phải lớn hơn hoặc bằng giá trị tối thiểu.", "Maximum must be greater than or equal to minimum.")
            }
            let minStr = DataGroupSpec.formatNumber(minVal)
            let maxStr = DataGroupSpec.formatNumber(maxVal)
            let incStr = DataGroupSpec.formatNumber(rawInc)
            let tableExpr = "GENERATESERIES(\(minStr), \(maxStr), \(incStr))"

            let ws = self.workspace
            let built: Result<ModelEdit, Error> = await Task.detached {
                Result { try CalculatedEditor.tableEdit(name: name, expression: tableExpr, engine: try ws.daxEngine()) }
            }.value
            let tableEdit: ModelEdit
            switch built {
            case .success(let edit): tableEdit = edit
            case .failure(let error):
                return (error as? ModelEditError)?.reason ?? (error as? DAXError)?.message ?? "\(error)"
            }

            let escapedTable = name.replacingOccurrences(of: "'", with: "''")
            let measureName = "\(name) Value"
            let measureExpr: String
            if let def = defaultValue {
                measureExpr = "SELECTEDVALUE('\(escapedTable)'[Value], \(DataGroupSpec.formatNumber(def)))"
            } else {
                measureExpr = "SELECTEDVALUE('\(escapedTable)'[Value])"
            }
            let newMeasure = NewMeasure(
                table: name,
                name: measureName,
                expression: measureExpr,
                formatString: dataType == .int64 ? "0" : "0.00",
                dataType: dataType.rawValue
            )
            var edits: [ModelEdit] = [tableEdit, .addMeasure(newMeasure)]
            if dataType == .int64 {
                edits.append(.updateColumn(table: name, name: "Value", patch: ColumnPatch(formatString: .set("0"), dataType: .int64)))
            }
            if let reason = modelEditor.apply(edits) { return reason }
            if addSlicer {
                insertParameterSlicer(table: name, column: "Value", family: .numeric)
            }
            return nil

        case .fields(let rawName, let items, let addSlicer):
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                return biN("Tên tham số không được để trống.", "Parameter name can't be empty.")
            }
            guard !items.isEmpty else {
                return biN("Chọn ít nhất 1 trường hoặc measure cho Fields Parameter.", "Select at least 1 field or measure for the Fields parameter.")
            }
            let ordered = items.enumerated().map { idx, item in
                FieldParameterItem(
                    id: item.id,
                    displayName: item.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? item.field : item.displayName,
                    table: item.table,
                    field: item.field,
                    isMeasure: item.isMeasure,
                    ordinal: idx
                )
            }
            let fieldsColName = "\(name) Fields"
            let orderColName = "\(name) Order"
            let displayCol = TableColumn(name: name, data: ColumnBuilder.strings(ordered.map { Optional($0.displayName) }))
            let fieldsCol = TableColumn(name: fieldsColName, data: ColumnBuilder.strings(ordered.map { Optional($0.nameOfValue) }))
            let orderCol = TableColumn(name: orderColName, data: ColumnBuilder.integers(ordered.map { Optional(Int64($0.ordinal)) }))
            guard let tableData = try? TableData(columns: [displayCol, fieldsCol, orderCol]) else {
                return biN("Không dựng được dữ liệu bảng Fields Parameter.", "Couldn't build Fields parameter table data.")
            }
            let loaded = LoadedTable(name: name, queryName: name, data: tableData, status: .new)
            let newTable = TableLoader.newTable(from: loaded, queryExpression: nil, enableLoad: true)

            var allDefs = FieldsParameterDefinition.loadAll(from: metadata)
            let newDef = FieldsParameterDefinition(
                tableName: name,
                displayColumnName: name,
                fieldsColumnName: fieldsColName,
                orderColumnName: orderColName,
                items: ordered
            )
            allDefs.removeAll { $0.tableName.caseInsensitiveCompare(name) == .orderedSame }
            allDefs.append(newDef)

            let edits: [ModelEdit] = [
                .addTable(newTable),
                .updateColumn(table: name, name: name, patch: ColumnPatch(sortBy: .set(orderColName))),
                .updateColumn(table: name, name: fieldsColName, patch: ColumnPatch(isHidden: true)),
                .updateColumn(table: name, name: orderColName, patch: ColumnPatch(isHidden: true)),
                .setModelAnnotation(name: FieldsParameterDefinition.annotationKey, value: FieldsParameterDefinition.encode(allDefs)),
            ]
            if let reason = modelEditor.apply(edits) { return reason }
            if addSlicer {
                insertParameterSlicer(table: name, column: name, family: .text)
            }
            return nil
        }
    }

    // MARK: Nhóm tính toán (specs/025)

    /// Tạo nhóm cần người dùng đồng ý bỏ implicit measures (hộp hỏi Desktop, QUAN-SAT §7): chỉ khi mô hình chưa bật.
    var calculationGroupNeedsImplicitMeasuresConsent: Bool {
        !(workspace.metadata?.discourageImplicitMeasures ?? false)
    }

    /// Nhóm mới với tên mặc định như Desktop 2.160 (FR-010): bảng `Calculation group` (trùng thì `Calculation group 2`…), cột
    /// `Calculation group column`, một mục `Calculation item = SELECTEDMEASURE()`, precedence lớn nhất hiện có + 1 (nhóm đầu là 0).
    func defaultCalculationGroup() -> ModelMetadata.CalculationGroupDefinition {
        let meta = workspace.metadata
        let taken = Set((meta?.tables.map(\.name) ?? []).map { $0.lowercased() })
        var name = "Calculation group", n = 2
        while taken.contains(name.lowercased()) { name = "Calculation group \(n)"; n += 1 }
        let precedence = (meta?.calculationGroupDefinitions.map(\.precedence).max()).map { $0 + 1 } ?? 0
        return ModelMetadata.CalculationGroupDefinition(tableName: name, columnName: "Calculation group column", precedence: precedence,
                                                        items: [.init(name: "Calculation item", expression: "SELECTEDMEASURE()", ordinal: 0)])
    }

    /// Tên mục mới trong nhóm như Desktop: `Calculation item`, trùng thì `Calculation item 2`, …
    static func nextCalculationItemName(in names: [String]) -> String {
        let taken = Set(names.map { $0.lowercased() })
        var name = "Calculation item", n = 2
        while taken.contains(name.lowercased()) { name = "Calculation item \(n)"; n += 1 }
        return name
    }

    /// Tạo hoặc sửa nhóm tính toán: một thao tác `.upsertCalculationGroup` (bảng, cột và dòng TOM do PBIXKit dựng), cộng
    /// `.setDiscourageImplicitMeasures(true)` khi mô hình chưa bật và người dùng đã bấm Yes (`discouragingImplicitMeasures`). Một bước ⌘Z.
    /// Precedence trùng nhóm khác: Desktop lặng lẽ giữ giá trị cũ; nhóm mới nhận lớn nhất + 1.
    @discardableResult
    func upsertCalculationGroup(previousName: String?, group: ModelMetadata.CalculationGroupDefinition,
                                discouragingImplicitMeasures: Bool = false) -> String? {
        if let blocker = modelEditingBlocker { return blocker }
        let tableName = group.tableName.trimmingCharacters(in: .whitespacesAndNewlines)
        let colName = group.columnName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tableName.isEmpty, !colName.isEmpty else {
            return biN("Tên Calculation Group và tên cột không được để trống.", "Calculation group name and column name can't be empty.")
        }
        let sortedItems = group.items.enumerated()
            .sorted { ($0.element.ordinal, $0.offset) < ($1.element.ordinal, $1.offset) }
            .map(\.element).enumerated().map { idx, item in
                ModelMetadata.CalculationItemDefinition(
                    name: item.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    expression: item.expression.trimmingCharacters(in: .whitespacesAndNewlines),
                    ordinal: idx,
                    formatStringExpression: item.formatStringExpression.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .flatMap { $0.isEmpty ? nil : $0 }
                )
            }.filter { !$0.name.isEmpty && !$0.expression.isEmpty }
        guard !sortedItems.isEmpty else {
            return biN("Calculation Group cần ít nhất 1 Calculation Item hợp lệ.", "Calculation group requires at least 1 valid calculation item.")
        }
        let groups = workspace.metadata?.calculationGroupDefinitions ?? []
        let current = previousName ?? tableName
        let same: (String, String) -> Bool = { $0.caseInsensitiveCompare($1) == .orderedSame }
        let existing = groups.first { same($0.tableName, current) }
        var precedence = group.precedence
        if groups.contains(where: { !same($0.tableName, current) && $0.precedence == precedence }) {
            precedence = existing?.precedence ?? ((groups.map(\.precedence).max() ?? -1) + 1)
        }
        var edits: [ModelEdit] = []
        if calculationGroupNeedsImplicitMeasuresConsent {
            guard discouragingImplicitMeasures else {
                return biN("Cần đồng ý bỏ implicit measures trước khi tạo nhóm tính toán.", "Implicit measures must be discouraged before adding a calculation group.")
            }
            edits.append(.setDiscourageImplicitMeasures(true))
        }
        edits.append(.upsertCalculationGroup(previousName: previousName, group: ModelMetadata.CalculationGroupDefinition(
            tableName: tableName, columnName: colName, precedence: precedence, items: sortedItems)))
        return modelEditor.apply(edits)
    }

    /// Xoá nhóm tính toán cùng bảng của nó (một bước ⌘Z). Desktop giữ `discourageImplicitMeasures` và `PBI_ProTooling`.
    @discardableResult
    func deleteCalculationGroup(tableName: String) -> String? {
        if let blocker = modelEditingBlocker { return blocker }
        return modelEditor.apply([.deleteCalculationGroup(tableName: tableName)])
    }

    private func insertParameterSlicer(table: String, column: String, family: FieldRef.Family) {
        guard canEditLayout, editMode, let id = layout.insertVisual(type: "slicer", visibleRect: visibleRect) else { return }
        let ref = FieldRef(kind: .column, entity: table, property: column, family: family, summarizeBy: 2)
        _ = layout.addField(ref, to: "Values", visual: id)
        visualID = id
    }
}

private extension Value {
    var numericDouble: Double? {
        switch self {
        case .integer(let v): Double(v)
        case .double(let v): v
        case .currency(let v): Double(v) / 10_000.0
        case .dateTime(let v): v
        default: nil
        }
    }
}
