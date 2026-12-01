// Phase K Đợt 4 (`K6` + `K7`): Toàn bộ phương thức hợp đồng `docs/phase-k-contracts/dot-4.md` trên `QueryEditorState`.
// - K6-01: Quản lý tham số (`addParameter`, `updateParameter`, `deleteParameter`, `setAllowsParameterization`)
// - K6-02: Data Source Settings (`dataSources`, `changeSource`)
// - K6-03: New Source, Recent Sources, Enter Data khi Editor đang mở
// - K6-04: `Folder.Files` (`addFolderQuery`) và Combine Files (`combineFiles`)
// - K6-05: Export Query Results ra CSV RFC 4180 UTF-8 BOM (`exportQueryResults`)
// - K7-01: Danh mục gợi ý M (`completionItems`)
// - K7-02: Hồ sơ cột toàn bộ dữ liệu huỷ được (`columnProfiles(scope:)`, `setColumnProfileScope`)
// - K7-03: Chẩn đoán truy vấn (`setDiagnosticsOptions`, `startDiagnostics`, `stopDiagnostics`, `diagnoseStep`, `diagnosticsTable`)

import ColumnStore
import Connectors
import Foundation
import MEngine
import PBIXKit

extension QueryEditorState {

    // MARK: - K6-01: Tham số Power Query

    @discardableResult
    public func addParameter(_ parameter: QueryParameter) -> Result<UUID, QueryEditError> {
        let trimmedName = parameter.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return .failure(.rejected(biN("Tên tham số không được để trống.", "Parameter name can't be empty.")))
        }
        let lower = trimmedName.lowercased()
        if queries.contains(where: { $0.name.lowercased() == lower })
            || parameters.contains(where: { $0.name.lowercased() == lower }) {
            return .failure(.rejected(biN("Tên \"\(trimmedName)\" đã tồn tại.", "Name \"\(trimmedName)\" already exists.")))
        }
        var normalized = parameter
        normalized.name = trimmedName
        let source = QueryParameterCodec.serialize(normalized)
        let parsed: MExpression
        do {
            parsed = try MParser.parse(source)
        } catch {
            return .failure(.rejected(biN("Biểu thức tham số không hợp lệ: \(error.localizedDescription)",
                                                   "Invalid parameter expression: \(error.localizedDescription)")))
        }
        pushUndoSnapshot()
        let entry = QueryParameterEntry(
            parameter: normalized,
            savedName: nil,
            originalSource: nil,
            currentSource: source,
            parsed: parsed,
            binaryIdentifier: nil,
            isModified: true,
            originalDescription: ""
        )
        parameters.append(normalized)
        parameterEntries[normalized.id] = entry
        deletedSavedParameters.removeAll { $0.caseInsensitiveCompare(trimmedName) == .orderedSame }
        queryMetadataDirty = true
        invalidatePreviewsForDot4()
        triggerRefreshAfterEdit()
        return .success(normalized.id)
    }

    @discardableResult
    public func updateParameter(_ parameter: QueryParameter) -> Result<Void, QueryEditError> {
        guard let idx = parameters.firstIndex(where: { $0.id == parameter.id }),
              let oldEntry = parameterEntries[parameter.id] else {
            return .failure(.rejected(biN("Không tìm thấy tham số \"\(parameter.name)\".", "Parameter \"\(parameter.name)\" not found.")))
        }
        let trimmedName = parameter.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return .failure(.rejected(biN("Tên tham số không được để trống.", "Parameter name can't be empty.")))
        }
        let lower = trimmedName.lowercased()
        if queries.contains(where: { $0.name.lowercased() == lower })
            || parameters.contains(where: { $0.id != parameter.id && $0.name.lowercased() == lower }) {
            return .failure(.rejected(biN("Tên \"\(trimmedName)\" đã tồn tại.", "Name \"\(trimmedName)\" already exists.")))
        }

        var normalized = parameter
        normalized.name = trimmedName

        // Nếu người dùng không thay đổi gì, giữ nguyên byte biểu thức gốc.
        let valueChanged = normalized.isRequired != oldEntry.parameter.isRequired
            || normalized.type != oldEntry.parameter.type
            || normalized.suggestions != oldEntry.parameter.suggestions
            || normalized.currentValue != oldEntry.parameter.currentValue
        let nameChanged = normalized.name != oldEntry.parameter.name
        let descChanged = normalized.description != oldEntry.parameter.description
        guard valueChanged || nameChanged || descChanged else { return .success(()) }

        let newSource = valueChanged
            ? QueryParameterCodec.serialize(normalized, binaryIdentifier: oldEntry.binaryIdentifier)
            : oldEntry.currentSource
        let parsed: MExpression
        do {
            parsed = try MParser.parse(newSource)
        } catch {
            return .failure(.rejected(biN("Biểu thức tham số không hợp lệ: \(error.localizedDescription)",
                                                   "Invalid parameter expression: \(error.localizedDescription)")))
        }

        pushUndoSnapshot()
        let oldName = oldEntry.parameter.name
        if nameChanged {
            // Đổi tên tham chiếu trong các truy vấn và tham số khác.
            for qIdx in queries.indices {
                var didChange = false
                for sIdx in queries[qIdx].steps.indices {
                    let rewritten = Self.renameIdentifier(oldName, to: trimmedName, in: queries[qIdx].steps[sIdx].expression)
                    if rewritten != queries[qIdx].steps[sIdx].expression {
                        queries[qIdx].steps[sIdx].expression = rewritten
                        didChange = true
                    }
                }
                if didChange { queries[qIdx].dataChanged = true }
            }
        }
        var updatedEntry = oldEntry
        updatedEntry.parameter = normalized
        updatedEntry.currentSource = newSource
        updatedEntry.parsed = parsed
        updatedEntry.isModified = oldEntry.isModified || valueChanged || nameChanged
        parameters[idx] = normalized
        parameterEntries[normalized.id] = updatedEntry
        queryMetadataDirty = true
        invalidatePreviewsForDot4()
        triggerRefreshAfterEdit()
        return .success(())
    }

    @discardableResult
    public func deleteParameter(_ id: UUID) -> Result<Void, QueryEditError> {
        guard let idx = parameters.firstIndex(where: { $0.id == id }),
              let entry = parameterEntries[id] else {
            return .failure(.rejected(biN("Không tìm thấy tham số.", "Parameter not found.")))
        }
        let targetName = entry.parameter.name
        var dependents: [String] = []
        for query in queries {
            if QueryDependencies.references(of: query.mquery, among: [targetName]).contains(targetName) {
                dependents.append(query.name)
            }
        }
        for other in parameters where other.id != id {
            if let otherEntry = parameterEntries[other.id],
               otherEntry.parsed.externalNames.contains(targetName) {
                dependents.append(other.name)
            }
        }
        if !dependents.isEmpty {
            return .failure(.hasDependents(dependents))
        }
        pushUndoSnapshot()
        if let saved = entry.savedName, !deletedSavedParameters.contains(saved) {
            deletedSavedParameters.append(saved)
        }
        parameters.remove(at: idx)
        parameterEntries[id] = nil
        queryMetadataDirty = true
        invalidatePreviewsForDot4()
        triggerRefreshAfterEdit()
        return .success(())
    }

    @discardableResult
    public func setAllowsParameterization(_ value: Bool) -> Result<Void, QueryEditError> {
        allowsParameterization = value
        return .success(())
    }

    /// Thêm tham số nhị phân nội bộ cho Combine Files (giữ `BinaryIdentifier = #"Sample File"`).
    @discardableResult
    func addBinaryParameterInternal(name: String, sampleQueryName: String) -> Result<UUID, QueryEditError> {
        let param = QueryParameter(
            name: name,
            description: "",
            isRequired: true,
            type: .column(.binary),
            suggestions: .anyValue,
            currentValue: MQuery.reference(to: sampleQueryName)
        )
        let source = QueryParameterCodec.serialize(param, binaryIdentifier: sampleQueryName)
        guard let parsed = try? MParser.parse(source) else {
            return .failure(.rejected(biN("Không dựng được tham số nhị phân.", "Couldn't build binary parameter.")))
        }
        let entry = QueryParameterEntry(
            parameter: param,
            savedName: nil,
            originalSource: nil,
            currentSource: source,
            parsed: parsed,
            binaryIdentifier: sampleQueryName,
            isModified: true,
            originalDescription: ""
        )
        parameters.append(param)
        parameterEntries[param.id] = entry
        return .success(param.id)
    }

    // MARK: - K6-02: Data Source Settings

    public var dataSources: [QueryDataSource] {
        QuerySourceInspector.aggregateSources(from: queries)
    }

    @discardableResult
    public func changeSource(
        _ id: String,
        to location: QuerySourceLocation,
        credentials: CredentialVault = .shared
    ) async -> Result<Void, QueryEditError> {
        guard let existing = dataSources.first(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không tìm thấy nguồn dữ liệu.", "Data source not found.")))
        }
        // Kiểm tra địa chỉ mới trước khi cập nhật bất kỳ truy vấn nào
        switch (existing.kind, location) {
        case (.folder, .folder(let path)):
            let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return .failure(.rejected(biN("Đường dẫn thư mục không được để trống.", "Folder path can't be empty.")))
            }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDir), isDir.boolValue else {
                return .failure(.rejected(biN("Không tìm thấy thư mục \"\(trimmed)\".", "Couldn't find folder \"\(trimmed)\".")))
            }
        case (.postgres, .database(let server, let database)):
            let srv = server.trimmingCharacters(in: .whitespacesAndNewlines)
            let db = database.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !srv.isEmpty, !db.isEmpty else {
                return .failure(.rejected(biN("Cần nhập máy chủ và tên cơ sở dữ liệu.", "Server and database name are required.")))
            }
            _ = credentials.credential(for: PostgresAddress(server: srv, database: db).server)
        case (_, .file(let path)):
            let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return .failure(.rejected(biN("Đường dẫn tệp không được để trống.", "File path can't be empty.")))
            }
            guard FileManager.default.fileExists(atPath: trimmed) else {
                return .failure(.rejected(biN("Không tìm thấy tệp \"\(trimmed)\".", "Couldn't find file \"\(trimmed)\".")))
            }
        default:
            return .failure(.rejected(biN("Loại địa chỉ không khớp với loại nguồn dữ liệu.", "Location kind doesn't match the data source kind.")))
        }

        pushUndoSnapshot()
        var updatedAny = false
        for qIdx in queries.indices {
            var queryChanged = false
            for sIdx in queries[qIdx].steps.indices {
                let (rewritten, changed) = QuerySourceInspector.rewrite(
                    expression: queries[qIdx].steps[sIdx].expression,
                    kind: existing.kind,
                    from: existing.location,
                    to: location
                )
                if changed {
                    queries[qIdx].steps[sIdx].expression = rewritten
                    queryChanged = true
                }
            }
            if queryChanged {
                // Gỡ khoá bảng nền cũ để xem trước và Apply đọc lại từ nguồn mới
                queries[qIdx].lockedStepCount = 0
                queries[qIdx].dataChanged = true
                bases[queries[qIdx].id] = nil
                baseLoaders[queries[qIdx].id] = nil
                updatedAny = true
            }
        }
        guard updatedAny else {
            return .failure(.rejected(biN("Không tìm thấy nguồn dữ liệu.", "Data source not found.")))
        }
        recordRecentSource(kind: existing.kind, location: location)
        invalidatePreviewsForDot4()
        triggerRefreshAfterEdit()
        return .success(())
    }

    // MARK: - K6-03: New Source, Recent Sources, Enter Data

    public func recordRecentSource(kind: SourceKind, location: QuerySourceLocation, at date: Date = Date()) {
        let entryID = "\(kind.rawValue)|\(location.canonicalKey)"
        recentSources.removeAll { $0.id == entryID }
        recentSources.insert(RecentQuerySource(id: entryID, kind: kind, location: location, lastUsed: date), at: 0)
        if recentSources.count > 20 {
            recentSources = Array(recentSources.prefix(20))
        }
    }

    @discardableResult
    public func addQueries(from loadedTables: [LoadedTable]) -> Result<[UUID], QueryEditError> {
        guard !loadedTables.isEmpty else {
            return .failure(.rejected(biN("Chưa chọn bảng nào để thêm.", "No tables selected to add.")))
        }
        pushUndoSnapshot()
        var createdIDs: [UUID] = []
        for loaded in loadedTables {
            let taken = Set(queries.map(\.name)).union(parameterNames)
            let name = TableNaming.uniqueName(loaded.queryName, taken: taken)
            let steps = loaded.initialSteps.isEmpty
                ? [QueryStep(name: "Source", expression: Self.baseBindingForDot4, kind: StepKind.source)]
                : loaded.initialSteps
            let model = QueryModel(
                name: name,
                steps: steps,
                enableLoad: true,
                lockedStepCount: loaded.origin == nil ? 1 : 0
            )
            queries.append(model)
            bases[model.id] = loaded.data
            createdIDs.append(model.id)
            if let origin = loaded.origin {
                recordRecentSource(kind: origin.kind, location: Self.location(for: origin))
            }
        }
        if let lastID = createdIDs.last, let last = queries.first(where: { $0.id == lastID }) {
            selectedQueryID = lastID
            selectedStepIndex = last.steps.isEmpty ? nil : last.steps.count - 1
        }
        queryMetadataDirty = true
        triggerRefreshAfterEdit()
        return .success(createdIDs)
    }

    @discardableResult
    public func addQueries(
        fromRecentSource source: RecentQuerySource,
        selectedItemIDs: [String],
        credentials: CredentialVault = .shared
    ) async -> Result<[UUID], QueryEditError> {
        let locationString: String
        switch source.location {
        case .file(let path), .folder(let path):
            locationString = path
        case .database(let server, let database):
            locationString = "\(server);\(database)"
        }
        do {
            let dataSource = try SourceFactory.make(kind: source.kind, location: locationString, credentials: credentials)
            let items = try await dataSource.items()
            let picked: [any SourceItem]
            if selectedItemIDs.isEmpty {
                picked = items
            } else {
                let wanted = Set(selectedItemIDs)
                picked = items.filter { wanted.contains($0.name) || wanted.contains($0.loadName) }
            }
            guard !picked.isEmpty else {
                return .failure(.rejected(biN("Không tìm thấy mục đã chọn trong nguồn.", "Selected items not found in source.")))
            }
            var loaded: [LoadedTable] = []
            for item in picked {
                let data = try await item.load(progress: nil)
                let origin = LoadedOrigin(
                    kind: source.kind,
                    location: locationString,
                    itemName: item.name,
                    itemKind: item.kind,
                    odbcDriver: source.kind == .sqlite ? SQLiteODBC.defaultDriver : nil
                )
                loaded.append(LoadedTable(name: item.loadName, queryName: item.loadName, data: data, origin: origin))
            }
            return addQueries(from: loaded)
        } catch {
            return .failure(.rejected(SourceMessage.text(for: error)))
        }
    }

    @discardableResult
    public func addEnteredData(name: String, columns: [String], rows: [[String]]) -> Result<UUID, QueryEditError> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.rejected(biN("Tên bảng không được để trống.", "Table name can't be empty.")))
        }
        guard !columns.isEmpty else {
            return .failure(.rejected(biN("Bảng phải có ít nhất một cột.", "Table must have at least one column.")))
        }
        let taken = Set(queries.map(\.name)).union(parameterNames)
        let uniqueName = TableNaming.uniqueName(trimmed, taken: taken)
        var table = EnterDataTable(name: uniqueName)
        while table.columns.count < columns.count { table.addColumn() }
        for (i, colName) in columns.enumerated() {
            table.renameColumn(i, to: colName.isEmpty ? "Column\(i + 1)" : colName)
        }
        let effectiveRows = rows.isEmpty ? [Array(repeating: "", count: columns.count)] : rows
        while table.rows.count < effectiveRows.count { table.addRow() }
        for (r, rowValues) in effectiveRows.enumerated() {
            for c in 0..<columns.count {
                let val = c < rowValues.count ? rowValues[c] : ""
                table.set(row: r, column: c, to: val)
            }
        }
        guard let mQuery = try? MQuery.parse(table.m) else {
            return .failure(.rejected(biN("Không sinh được truy vấn M từ dữ liệu nhập tay.", "Couldn't generate M query from entered data.")))
        }
        pushUndoSnapshot()
        let steps = mQuery.steps.enumerated().map { offset, s in
            QueryStep(name: s.name, expression: s.expression, kind: offset == 0 ? StepKind.source : StepKind.type)
        }
        let model = QueryModel(name: uniqueName, steps: steps, enableLoad: true, lockedStepCount: 0)
        queries.append(model)
        selectedQueryID = model.id
        selectedStepIndex = steps.isEmpty ? nil : steps.count - 1
        queryMetadataDirty = true
        triggerRefreshAfterEdit()
        return .success(model.id)
    }

    // MARK: - K6-04: Folder.Files & Combine Files

    @discardableResult
    public func addFolderQuery(url: URL, name: String? = nil) -> Result<UUID, QueryEditError> {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return .failure(.rejected(biN("Không tìm thấy thư mục \"\(url.path)\".", "Couldn't find folder \"\(url.path)\".")))
        }
        let baseName = (name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? (url.lastPathComponent.isEmpty ? "Folder" : url.lastPathComponent)
        let taken = Set(queries.map(\.name)).union(parameterNames)
        let uniqueName = TableNaming.uniqueName(baseName, taken: taken)
        pushUndoSnapshot()
        let step = QueryStep(name: "Source", expression: "Folder.Files(\(StepFactory.quote(url.path)))", kind: StepKind.source)
        let model = QueryModel(name: uniqueName, steps: [step], enableLoad: true, lockedStepCount: 0)
        queries.append(model)
        selectedQueryID = model.id
        selectedStepIndex = 0
        recordRecentSource(kind: .folder, location: .folder(path: url.path))
        queryMetadataDirty = true
        triggerRefreshAfterEdit()
        return .success(model.id)
    }

    /// Gộp tệp nhị phân chuẩn Desktop 2.160 (REA `CombineBinariesDataImporterBehavior`, `ev_49f9c57948c5cf5b`):
    /// sinh `Sample File`, tham số nhị phân `Parameter1`, `Transform Sample File`, hàm `Transform File` và các bước mở rộng trong 1 giao dịch Undo.
    @discardableResult
    public func combineFiles(
        from queryID: UUID,
        options: CombineFilesOptions,
        name: String? = nil
    ) -> Result<UUID, QueryEditError> {
        guard let sourceIdx = queries.firstIndex(where: { $0.id == queryID }) else {
            return .failure(.rejected(biN("Không tìm thấy truy vấn nguồn.", "Source query not found.")))
        }
        let sourceQuery = queries[sourceIdx]
        guard let lastStep = sourceQuery.steps.last else {
            return .failure(.rejected(biN("Truy vấn nguồn chưa có bước nào.", "Source query has no steps.")))
        }

        let contentCol = options.contentColumn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !contentCol.isEmpty else {
            return .failure(.rejected(biN("Tên cột nhị phân không được để trống.", "Binary column name can't be empty.")))
        }

        var taken = Set(queries.map(\.name)).union(parameterNames)
        func nextName(_ base: String) -> String {
            let unique = TableNaming.uniqueName(base, taken: taken)
            taken.insert(unique)
            return unique
        }

        let sampleName = nextName("Sample File")
        let paramName = nextName("Parameter1")
        let transformSampleName = nextName("Transform Sample File")
        let transformFnName = nextName("Transform File")

        // Tạo nhóm thư mục trợ giúp (giống Desktop: Transform File from <Query>)
        let helperGroupName = "Helper Queries"

        // Bước lọc tệp ẩn & chọn tệp mẫu
        let sourceExpr = sourceQuery.steps.first?.expression ?? lastStep.expression
        let sampleFilterExpr: String
        if let sampleFile = options.sampleFileName, !sampleFile.isEmpty {
            sampleFilterExpr = "Table.SelectRows(Source, each [Name] = \(StepFactory.quote(sampleFile)))"
        } else {
            sampleFilterExpr = "Table.SelectRows(Source, each [Attributes]?[Hidden]? <> true)"
        }
        let sampleSteps: [QueryStep] = [
            QueryStep(name: "Source", expression: sourceExpr, kind: StepKind.source),
            QueryStep(name: "Filtered", expression: sampleFilterExpr, kind: StepKind.custom),
            QueryStep(name: "Navigation1", expression: "Filtered{0}\(StepFactory.fieldSelector(contentCol))", kind: StepKind.navigation),
        ]

        // Biểu thức đọc tệp mẫu theo định dạng CSV hoặc Excel
        let transformSampleSteps: [QueryStep]
        let functionBodySteps: String
        let paramRef = MQuery.reference(to: paramName)
        switch options.format {
        case .csv:
            transformSampleSteps = [
                QueryStep(name: "Source", expression: "Csv.Document(\(paramRef), [Delimiter=\",\", Encoding=65001, QuoteStyle=QuoteStyle.None])", kind: StepKind.source),
                QueryStep(name: "Promoted Headers", expression: "Table.PromoteHeaders(Source, [PromoteAllScalars=true])", kind: StepKind.promote),
            ]
            functionBodySteps = """
            (\(paramRef) as binary) => let
                Source = Csv.Document(\(paramRef), [Delimiter=",", Encoding=65001, QuoteStyle=QuoteStyle.None]),
                #"Promoted Headers" = Table.PromoteHeaders(Source, [PromoteAllScalars=true])
            in
                #"Promoted Headers"
            """
        case .excel(let itemName, let itemKind):
            let kindStr = itemKind == .namedTable ? "Table" : "Sheet"
            let navExpr = "Source{[Item=\(StepFactory.quote(itemName)),Kind=\(StepFactory.quote(kindStr))]}[Data]"
            transformSampleSteps = [
                QueryStep(name: "Source", expression: "Excel.Workbook(\(paramRef), null, true)", kind: StepKind.source),
                QueryStep(name: "Navigation", expression: navExpr, kind: StepKind.navigation),
                QueryStep(name: "Promoted Headers", expression: "Table.PromoteHeaders(Navigation, [PromoteAllScalars=true])", kind: StepKind.promote),
            ]
            functionBodySteps = """
            (\(paramRef) as binary) => let
                Source = Excel.Workbook(\(paramRef), null, true),
                Navigation = \(navExpr),
                #"Promoted Headers" = Table.PromoteHeaders(Navigation, [PromoteAllScalars=true])
            in
                #"Promoted Headers"
            """
        }

        // Xây chuỗi bước gộp áp vào truy vấn chính (hoặc truy vấn mới nếu truyền `name`)
        var targetSteps = sourceQuery.steps
        var usedStepNames = Set(targetSteps.map(\.name))
        func stepName(_ base: String) -> String {
            let unique = StepFactory.uniqueName(base, existing: usedStepNames)
            usedStepNames.insert(unique)
            return unique
        }
        var prev = MQuery.reference(to: lastStep.name)

        let filterHidden = stepName("Filtered Hidden Files1")
        targetSteps.append(QueryStep(
            name: filterHidden,
            expression: "Table.SelectRows(\(prev), each [Attributes]?[Hidden]? <> true)",
            kind: StepKind.custom
        ))
        prev = MQuery.reference(to: filterHidden)

        let fnRef = MQuery.reference(to: transformFnName)
        let invokeStep = stepName("Invoke Custom Function1")
        targetSteps.append(QueryStep(
            name: invokeStep,
            expression: "Table.AddColumn(\(prev), \(StepFactory.quote(transformFnName)), each \(fnRef)(\(StepFactory.fieldSelector(contentCol))))",
            kind: StepKind.custom
        ))
        prev = MQuery.reference(to: invokeStep)

        if options.skipFilesWithErrors {
            let removeErrStep = stepName("Removed Errors1")
            targetSteps.append(QueryStep(
                name: removeErrStep,
                expression: "Table.RemoveRowsWithErrors(\(prev), {\(StepFactory.quote(transformFnName))})",
                kind: StepKind.custom
            ))
            prev = MQuery.reference(to: removeErrStep)
        }

        let renameStep = stepName("Renamed Columns1")
        targetSteps.append(QueryStep(
            name: renameStep,
            expression: "Table.RenameColumns(\(prev), {{\"Name\", \"Source.Name\"}})",
            kind: StepKind.custom
        ))
        prev = MQuery.reference(to: renameStep)

        let selectStep = stepName("Removed Other Columns1")
        targetSteps.append(QueryStep(
            name: selectStep,
            expression: "Table.SelectColumns(\(prev), {\"Source.Name\", \(StepFactory.quote(transformFnName))})",
            kind: StepKind.custom
        ))
        prev = MQuery.reference(to: selectStep)

        let sampleRef = MQuery.reference(to: sampleName)
        let expandStep = stepName("Expanded Table Column1")
        targetSteps.append(QueryStep(
            name: expandStep,
            expression: "Table.ExpandTableColumn(\(prev), \(StepFactory.quote(transformFnName)), Table.ColumnNames(\(fnRef)(\(sampleRef))))",
            kind: StepKind.custom
        ))

        pushUndoSnapshot()

        let groupID: UUID
        if let existingGroup = queryGroups.first(where: { $0.name.caseInsensitiveCompare(helperGroupName) == .orderedSame }) {
            groupID = existingGroup.id
        } else {
            let group = QueryGroup(name: helperGroupName, description: biN("Truy vấn trợ giúp gộp tệp", "Helper queries for combining files"))
            queryGroups.append(group)
            groupID = group.id
        }

        let sampleQuery = QueryModel(
            name: sampleName,
            steps: sampleSteps,
            enableLoad: false,
            lockedStepCount: 0,
            groupID: groupID,
            includeInRefresh: false
        )
        let transformSampleQuery = QueryModel(
            name: transformSampleName,
            steps: transformSampleSteps,
            enableLoad: false,
            lockedStepCount: 0,
            groupID: groupID,
            includeInRefresh: false
        )
        let transformFnQuery = QueryModel(
            name: transformFnName,
            steps: [QueryStep(name: "Source", expression: functionBodySteps, kind: StepKind.source)],
            enableLoad: false,
            lockedStepCount: 0,
            groupID: groupID,
            includeInRefresh: false
        )

        queries.append(sampleQuery)
        if case .failure(let err) = addBinaryParameterInternal(name: paramName, sampleQueryName: sampleName) {
            return .failure(err)
        }
        queries.append(transformSampleQuery)
        queries.append(transformFnQuery)

        let resultID: UUID
        if let customName = name?.trimmingCharacters(in: .whitespacesAndNewlines), !customName.isEmpty {
            let combinedName = nextName(customName)
            let combined = QueryModel(name: combinedName, steps: targetSteps, enableLoad: true, lockedStepCount: 0)
            queries.append(combined)
            resultID = combined.id
        } else {
            queries[sourceIdx].steps = targetSteps
            queries[sourceIdx].dataChanged = true
            resultID = sourceQuery.id
        }

        selectedQueryID = resultID
        selectedStepIndex = targetSteps.count - 1
        queryMetadataDirty = true
        invalidatePreviewsForDot4()
        triggerRefreshAfterEdit()
        return .success(resultID)
    }

    // MARK: - K6-05: Export Query Results (CSV RFC 4180 UTF-8 BOM)

    public func exportQueryResults(of queryID: UUID, to destination: URL) async throws {
        guard let query = queries.first(where: { $0.id == queryID }) else {
            throw ExportError.noData(reason: biN("Không tìm thấy truy vấn để xuất.", "Couldn't find the query to export."))
        }
        let table = try await evaluateFull(query, rowLimit: nil)
        let bytes: Data
        if destination.pathExtension.lowercased() == "xlsx" {
            bytes = try XLSXExporter.export(table: table, sheetName: query.name)
        } else {
            bytes = VisualCSVExporter.exportTable(table)
        }
        try bytes.write(to: destination, options: Data.WritingOptions.atomic)
    }

    // MARK: - K7-01: Danh mục gợi ý M (`completionItems`)

    public func completionItems(for source: String, cursorUTF16Offset: Int) -> [MCompletionItem] {
        let units = Array(source.utf16)
        let clamped = min(max(cursorUTF16Offset, 0), units.count)

        // Tìm tiền tố đang gõ ngay trước con trỏ (hỗ trợ `[Col`, `Table.Add`, `#"Step`, hoặc rỗng)
        var tokenStart = clamped
        var inColumnBracket = false
        while tokenStart > 0 {
            let u = units[tokenStart - 1]
            let isWord = (u >= 0x41 && u <= 0x5A) || (u >= 0x61 && u <= 0x7A)
                || (u >= 0x30 && u <= 0x39) || u == 0x5F || u == 0x2E || u >= 0x80
            if isWord {
                tokenStart -= 1
            } else if u == 0x5B { // `[`
                inColumnBracket = true
                tokenStart -= 1
                break
            } else {
                break
            }
        }
        let rawPrefix = String(decoding: units[tokenStart..<clamped], as: UTF16.self)
        let queryPrefix = inColumnBracket ? String(rawPrefix.dropFirst()) : rawPrefix
        let lowerPrefix = queryPrefix.lowercased()

        var items: [MCompletionItem] = []

        // 1. Cột của bảng xem trước hiện hành
        if let cols = preview?.columns {
            for col in cols {
                if !lowerPrefix.isEmpty && !col.name.lowercased().contains(lowerPrefix) { continue }
                let selector = StepFactory.fieldSelector(col.name)
                let insert = inColumnBracket ? String(selector.dropFirst()) : selector
                items.append(MCompletionItem(
                    label: col.name,
                    insertText: insert,
                    detail: String(describing: col.data.type),
                    kind: .column
                ))
            }
        }

        if !inColumnBracket {
            // 2. Các bước trước bước đang chọn trong truy vấn hiện hành
            if let query = selectedQuery {
                let limit = selectedStepIndex ?? query.steps.count
                for step in query.steps.prefix(limit) {
                    if !lowerPrefix.isEmpty && !step.name.lowercased().contains(lowerPrefix) { continue }
                    items.append(MCompletionItem(
                        label: step.name,
                        insertText: MQuery.reference(to: step.name),
                        detail: biN("Bước", "Step"),
                        kind: .step
                    ))
                }
            }

            // 3. Tham số truy vấn
            for param in parameters {
                if !lowerPrefix.isEmpty && !param.name.lowercased().contains(lowerPrefix) { continue }
                items.append(MCompletionItem(
                    label: param.name,
                    insertText: MQuery.reference(to: param.name),
                    detail: "\(param.type.desktopMetadataName) = \(param.currentValue)",
                    kind: .parameter
                ))
            }

            // 4. Hàm M trong thư viện + hàm nguồn (`SourceFunctions`)
            var seenFuncs = Set<String>()
            for fn in MLibrary.functions.values.sorted(by: { $0.name < $1.name }) {
                if !lowerPrefix.isEmpty && !fn.name.lowercased().contains(lowerPrefix) { continue }
                seenFuncs.insert(fn.name)
                let sig = fn.parameters.map { $0.isOptional ? "optional \($0.name)" : $0.name }.joined(separator: ", ")
                items.append(MCompletionItem(
                    label: fn.name,
                    insertText: fn.name,
                    detail: "(\(sig))",
                    kind: .function
                ))
            }
            for (name, val) in SourceFunctions.bindings.sorted(by: { $0.key < $1.key }) where !seenFuncs.contains(name) {
                if !lowerPrefix.isEmpty && !name.lowercased().contains(lowerPrefix) { continue }
                var detail: String?
                if case .function(let fn) = val {
                    detail = "(" + fn.parameters.map { $0.isOptional ? "optional \($0.name)" : $0.name }.joined(separator: ", ") + ")"
                }
                items.append(MCompletionItem(label: name, insertText: name, detail: detail, kind: .function))
            }
        }

        // Xếp hạng: khớp đầu từ ưu tiên trước, rồi cột → bước → tham số → hàm
        func kindRank(_ kind: MCompletionKind) -> Int {
            switch kind {
            case .column: 0
            case .step: 1
            case .parameter: 2
            case .function: 3
            }
        }
        items.sort { a, b in
            if !lowerPrefix.isEmpty {
                let aStarts = a.label.lowercased().hasPrefix(lowerPrefix)
                let bStarts = b.label.lowercased().hasPrefix(lowerPrefix)
                if aStarts != bStarts { return aStarts }
            }
            let ra = kindRank(a.kind), rb = kindRank(b.kind)
            if ra != rb { return ra < rb }
            return a.label.localizedCaseInsensitiveCompare(b.label) == .orderedAscending
        }
        return items
    }

    // MARK: - K7-02: Hồ sơ cột (1.000 dòng đầu / Toàn bộ dữ liệu, huỷ được)

    public func setColumnProfileScope(_ scope: ColumnProfileScope) {
        guard columnProfileScope != scope else { return }
        columnProfileScope = scope
        fullProfileTask?.cancel()
        fullProfileTask = nil
        isProfilingAllRows = false
        switch scope {
        case .preview:
            if let table = preview {
                profiles = ColumnProfiler.profile(table).map(Self.profileForDot4)
            }
        case .allRows:
            scheduleAllRowsProfiling(generation: currentGenerationForDot4)
        }
    }

    public func columnProfiles(scope: ColumnProfileScope) async -> [ColumnProfile]? {
        guard !Task.isCancelled,
              let query = selectedQuery,
              let step = selectedStepIndex,
              query.steps.indices.contains(step) else { return nil }
        let startQueryID = query.id
        let startStep = step
        let startGen = currentGenerationForDot4

        switch scope {
        case .preview:
            if let current = preview {
                return ColumnProfiler.profile(current).map(Self.profileForDot4)
            }
            guard case .table(let table)? = try? await previewValueForDot4(
                for: query, step: step, rowLimit: ColumnProfiler.defaultRowLimit
            ) else { return nil }
            guard !Task.isCancelled, selectedQueryID == startQueryID, selectedStepIndex == startStep,
                  currentGenerationForDot4 == startGen else { return nil }
            return ColumnProfiler.profile(table).map(Self.profileForDot4)

        case .allRows:
            guard case .table(let fullTable)? = try? await previewValueForDot4(
                for: query, step: step, rowLimit: nil
            ) else { return nil }
            guard !Task.isCancelled, selectedQueryID == startQueryID, selectedStepIndex == startStep,
                  currentGenerationForDot4 == startGen else { return nil }
            let computed = await Task.detached(priority: .userInitiated) { () -> [ColumnStats]? in
                guard !Task.isCancelled else { return nil }
                return ColumnProfiler.profile(fullTable, rowLimit: max(fullTable.rowCount, 1))
            }.value
            guard !Task.isCancelled, let computed,
                  selectedQueryID == startQueryID, selectedStepIndex == startStep,
                  currentGenerationForDot4 == startGen else { return nil }
            return computed.map(Self.profileForDot4)
        }
    }

    func scheduleAllRowsProfiling(generation expectedGen: Int) {
        fullProfileTask?.cancel()
        isProfilingAllRows = true
        fullProfileTask = Task { [weak self] in
            guard let self else { return }
            let result = await self.columnProfiles(scope: .allRows)
            guard !Task.isCancelled, self.currentGenerationForDot4 == expectedGen else { return }
            self.isProfilingAllRows = false
            if let result {
                self.profiles = result
            }
        }
    }

    // MARK: - K7-03: Chẩn đoán truy vấn (Tools)

    @discardableResult
    public func setDiagnosticsOptions(_ options: QueryDiagnosticsOptions) -> Result<Void, QueryEditError> {
        diagnosticsOptions = options
        return .success(())
    }

    @discardableResult
    public func startDiagnostics() -> Result<Void, QueryEditError> {
        guard !isRecordingDiagnostics else {
            return .failure(.rejected(biN("Phiên chẩn đoán đang chạy.", "Diagnostics recording is already running.")))
        }
        recordedDiagnosticRows.removeAll()
        isRecordingDiagnostics = true
        return .success(())
    }

    public func stopDiagnostics() -> [QueryDiagnosticRow] {
        isRecordingDiagnostics = false
        let rows = recordedDiagnosticRows
        recordedDiagnosticRows.removeAll()
        return rows
    }

    public func diagnoseStep(at index: Int) async -> Result<QueryDiagnosticRow, QueryEditError> {
        guard let query = selectedQuery else {
            return .failure(.rejected(biN("Chưa chọn truy vấn", "No query selected")))
        }
        guard query.steps.indices.contains(index) else {
            return .failure(.rejected(biN("Bước \(index + 1)", "Step \(index + 1)")))
        }
        let stepName = query.steps[index].name
        let clock = ContinuousClock()
        let start = clock.now
        do {
            let value = try await previewValueForDot4(for: query, step: index, rowLimit: nil)
            let elapsed = clock.now - start
            let rowCount: Int? = if case .table(let tbl) = value { tbl.rowCount } else { nil }
            return .success(QueryDiagnosticRow(
                queryID: query.id,
                queryName: query.name,
                stepName: stepName,
                duration: elapsed,
                rowCount: rowCount,
                errorMessage: nil
            ))
        } catch {
            let elapsed = clock.now - start
            return .success(QueryDiagnosticRow(
                queryID: query.id,
                queryName: query.name,
                stepName: stepName,
                duration: elapsed,
                rowCount: nil,
                errorMessage: message(for: error, in: query)
            ))
        }
    }

    public func diagnosticsTable(for rows: [QueryDiagnosticRow]) -> TableData? {
        try? TableData(columns: [
            TableColumn(name: "Query", data: ColumnBuilder.strings(rows.map(\.queryName))),
            TableColumn(name: "Step", data: ColumnBuilder.strings(rows.map(\.stepName))),
            TableColumn(name: "Duration (ms)", data: ColumnBuilder.doubles(rows.map(\.durationMilliseconds))),
            TableColumn(name: "Rows", data: ColumnBuilder.integers(rows.map { $0.rowCount.map(Int64.init) })),
            TableColumn(name: "Error", data: ColumnBuilder.strings(rows.map(\.errorMessage))),
        ])
    }

    /// Thêm truy vấn kết quả chẩn đoán (`enableLoad = false`) để người dùng xem ngay trong lưới Power Query.
    @discardableResult
    public func addDiagnosticsResultQuery(prefix: String, rows: [QueryDiagnosticRow]) -> UUID? {
        guard !rows.isEmpty else { return nil }
        let taken = Set(queries.map(\.name)).union(parameterNames)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        let baseName = "\(prefix)_\(formatter.string(from: Date()))"
        let uniqueName = TableNaming.uniqueName(baseName, taken: taken)

        let rowLiterals = rows.map { row -> String in
            let ms = String(format: "%.3f", row.durationMilliseconds)
            let rowCountLiteral = row.rowCount.map(String.init) ?? "null"
            let errLiteral = row.errorMessage.map(StepFactory.quote) ?? "null"
            return "{\(StepFactory.quote(row.queryName)), \(StepFactory.quote(row.stepName)), \(ms), \(rowCountLiteral), \(errLiteral)}"
        }.joined(separator: ", ")

        let expr = "#table(type table [Query = text, Step = text, #\"Duration (ms)\" = number, Rows = nullable Int64.Type, Error = nullable text], {\(rowLiterals)})"

        pushUndoSnapshot()
        let groupName = "Diagnostics"
        let groupID: UUID
        if let existing = queryGroups.first(where: { $0.name.caseInsensitiveCompare(groupName) == .orderedSame }) {
            groupID = existing.id
        } else {
            let g = QueryGroup(name: groupName, description: biN("Kết quả chẩn đoán truy vấn", "Query diagnostics results"))
            queryGroups.append(g)
            groupID = g.id
        }
        let model = QueryModel(
            name: uniqueName,
            steps: [QueryStep(name: "Source", expression: expr, kind: StepKind.source)],
            enableLoad: false,
            lockedStepCount: 0,
            groupID: groupID,
            includeInRefresh: false
        )
        queries.append(model)
        selectedQueryID = model.id
        selectedStepIndex = 0
        queryMetadataDirty = true
        triggerRefreshAfterEdit()
        return model.id
    }

    // MARK: - Helpers

    private static let baseBindingForDot4 = "__BaseTable"

    private static func location(for origin: LoadedOrigin) -> QuerySourceLocation {
        switch origin.kind {
        case .folder:
            return .folder(path: origin.location)
        case .postgres, .mysql, .sqlServer:
            let parsed = PostgresLocation(origin.location)
            return .database(server: parsed.address.server, database: parsed.address.database)
        default:
            return .file(path: origin.location)
        }
    }

    private static func renameIdentifier(_ oldName: String, to newName: String, in expression: String) -> String {
        let oldRef = MQuery.reference(to: oldName)
        let newRef = MQuery.reference(to: newName)
        if oldRef == newRef { return expression }
        var out = expression
        if oldRef.hasPrefix("#\"") {
            out = out.replacingOccurrences(of: oldRef, with: newRef)
        } else {
            let escaped = NSRegularExpression.escapedPattern(for: oldName)
            if let regex = try? NSRegularExpression(pattern: "(?<![A-Za-z0-9_.])\(escaped)(?![A-Za-z0-9_])") {
                let range = NSRange(location: 0, length: (out as NSString).length)
                out = regex.stringByReplacingMatches(in: out, range: range, withTemplate: NSRegularExpression.escapedTemplate(for: newRef))
            }
        }
        return out
    }
}
