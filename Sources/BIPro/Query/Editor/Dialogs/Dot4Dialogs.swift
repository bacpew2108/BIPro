// Phase K Đợt 4 (K6 + K7): 5 hộp thoại mới cho Power Query Editor:
// - `ManageParametersDialog` (K6-01)
// - `DataSourceSettingsDialog` (K6-02)
// - `RecentSourcesDialog` (K6-03)
// - `CombineFilesDialog` (K6-04)
// - `DiagnosticOptionsDialog` (K7-03)

import AppKit
import Connectors
import MEngine
import SwiftUI

// MARK: - 1. Manage Parameters Dialog (K6-01)

struct ManageParametersDialog: View {
    let state: QueryEditorState
    var startWithNew: Bool = false
    let onClose: () -> Void

    @State private var selectedID: UUID?
    @State private var name: String = ""
    @State private var descriptionText: String = ""
    @State private var isRequired: Bool = true
    @State private var selectedType: QueryParameterType = .any
    @State private var suggestionMode: SuggestionMode = .anyValue
    @State private var listValuesText: String = ""
    @State private var defaultValueText: String = ""
    @State private var suggestionQueryName: String = ""
    @State private var currentValueText: String = ""
    @State private var errorMessage: String?

    enum SuggestionMode: String, CaseIterable, Identifiable {
        case anyValue, list, query
        var id: String { rawValue }
        @MainActor var title: String {
            switch self {
            case .anyValue: bi("Giá trị bất kỳ", "Any value")
            case .list: bi("Danh sách giá trị", "List of values")
            case .query: bi("Truy vấn", "Query")
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Quản lý tham số", "Manage Parameters"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            HStack(alignment: .top, spacing: 12) {
                // Danh sách tham số bên trái
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Button(bi("+ Mới", "+ New")) { createDraftParameter() }
                            .buttonStyle(SecondaryButtonStyle())
                            .accessibilityIdentifier("bipro.pq.params.new")
                        Button(bi("Xoá", "Delete")) { deleteSelected() }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(selectedID == nil)
                            .accessibilityIdentifier("bipro.pq.params.delete")
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            if state.parameters.isEmpty {
                                Text(bi("Chưa có tham số nào", "No parameters yet"))
                                    .font(DS.Typeface.bodySmall)
                                    .foregroundStyle(DS.Palette.secondaryLabel)
                                    .padding(8)
                            } else {
                                ForEach(state.parameters) { param in
                                    Button {
                                        load(param)
                                    } label: {
                                        HStack {
                                            Image(systemName: "slider.horizontal.3")
                                                .font(.system(size: 11))
                                                .foregroundStyle(DS.Palette.accent)
                                            Text(param.name)
                                                .font(DS.Typeface.bodySmall)
                                                .foregroundStyle(DS.Palette.label)
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 5)
                                                .fill(selectedID == param.id ? DS.Palette.accent.opacity(0.16) : Color.clear)
                                        )
                                    }
                                    .buttonStyle(.biPlain)
                                    .accessibilityIdentifier("bipro.pq.params.item.\(param.name)")
                                }
                            }
                        }
                    }
                    .frame(width: 175, height: 245)
                    .background(RoundedRectangle(cornerRadius: 6).fill(DS.Palette.canvas))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator))
                }

                // Biểu mẫu chỉnh sửa bên phải
                VStack(alignment: .leading, spacing: 8) {
                    labeledRow(bi("Tên", "Name")) {
                        TextField(bi("Tên tham số", "Parameter name"), text: $name)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("bipro.pq.params.name")
                    }
                    labeledRow(bi("Mô tả", "Description")) {
                        TextField(bi("Mô tả tuỳ chọn", "Optional description"), text: $descriptionText)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("bipro.pq.params.description")
                    }
                    HStack(spacing: 12) {
                        Toggle(bi("Bắt buộc", "Required"), isOn: $isRequired)
                            .toggleStyle(.checkbox)
                            .accessibilityIdentifier("bipro.pq.params.required")
                        Spacer()
                        Picker(bi("Kiểu", "Type"), selection: $selectedType) {
                            ForEach(QueryParameterType.pickerChoices, id: \.type) { choice in
                                Text(bi(choice.vi, choice.en)).tag(choice.type)
                            }
                        }
                        .frame(width: 210)
                        .accessibilityIdentifier("bipro.pq.params.type")
                    }
                    labeledRow(bi("Giá trị gợi ý", "Suggested Values")) {
                        Picker("", selection: $suggestionMode) {
                            ForEach(SuggestionMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .accessibilityIdentifier("bipro.pq.params.suggestions")
                    }
                    if suggestionMode == .list {
                        labeledRow(bi("Danh sách (mỗi dòng 1 biểu thức M)", "List (one M value per line)")) {
                            TextField("\"A\", \"B\"", text: $listValuesText)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("bipro.pq.params.listValues")
                        }
                        labeledRow(bi("Giá trị mặc định", "Default Value")) {
                            TextField("\"A\"", text: $defaultValueText)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("bipro.pq.params.defaultValue")
                        }
                    } else if suggestionMode == .query {
                        labeledRow(bi("Truy vấn danh sách", "Query")) {
                            Picker("", selection: $suggestionQueryName) {
                                Text(bi("— Chọn truy vấn —", "— Select query —")).tag("")
                                ForEach(state.queries) { q in
                                    Text(q.name).tag(q.name)
                                }
                            }
                            .labelsHidden()
                            .accessibilityIdentifier("bipro.pq.params.queryName")
                        }
                    }
                    labeledRow(bi("Giá trị hiện tại (biểu thức M)", "Current Value (M expression)")) {
                        TextField(bi("VD: \"North\" hoặc 100", "e.g. \"North\" or 100"), text: $currentValueText)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("bipro.pq.params.currentValue")
                    }
                }
                .frame(maxWidth: .infinity)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.danger)
            }

            HStack {
                Spacer()
                Button(bi("Đóng", "Close"), action: onClose)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("bipro.pq.params.cancel")
                Button(bi("Lưu", "Save")) { saveCurrent() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("bipro.pq.params.ok")
            }
        }
        .padding(16)
        .frame(width: 580)
        .background(DS.Palette.chrome)
        .onAppear {
            if startWithNew || state.parameters.isEmpty {
                createDraftParameter()
            } else if let first = state.parameters.first {
                load(first)
            }
        }
    }

    @ViewBuilder
    private func labeledRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)
            content()
        }
    }

    private func load(_ param: QueryParameter) {
        selectedID = param.id
        name = param.name
        descriptionText = param.description
        isRequired = param.isRequired
        selectedType = param.type
        currentValueText = param.currentValue
        errorMessage = nil
        switch param.suggestions {
        case .anyValue:
            suggestionMode = .anyValue
            listValuesText = ""
            defaultValueText = ""
            suggestionQueryName = ""
        case .list(let values, let def):
            suggestionMode = .list
            listValuesText = values.joined(separator: ", ")
            defaultValueText = def ?? ""
            suggestionQueryName = ""
        case .query(let qName):
            suggestionMode = .query
            suggestionQueryName = qName
            listValuesText = ""
            defaultValueText = ""
        }
    }

    private func createDraftParameter() {
        selectedID = nil
        var idx = state.parameters.count + 1
        var candidate = "Parameter\(idx)"
        let taken = Set(state.parameters.map { $0.name.lowercased() }).union(state.queries.map { $0.name.lowercased() })
        while taken.contains(candidate.lowercased()) {
            idx += 1
            candidate = "Parameter\(idx)"
        }
        name = candidate
        descriptionText = ""
        isRequired = true
        selectedType = .any
        suggestionMode = .anyValue
        listValuesText = ""
        defaultValueText = ""
        suggestionQueryName = ""
        currentValueText = "\"\""
        errorMessage = nil
    }

    private func buildSuggestions() -> ParameterSuggestedValues {
        switch suggestionMode {
        case .anyValue:
            return .anyValue
        case .list:
            let parts = listValuesText
                .split(whereSeparator: { $0 == "\n" || $0 == "," })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let def = defaultValueText.trimmingCharacters(in: .whitespacesAndNewlines)
            return .list(values: parts, defaultValue: def.isEmpty ? nil : def)
        case .query:
            return .query(name: suggestionQueryName)
        }
    }

    private func saveCurrent() {
        let param = QueryParameter(
            id: selectedID ?? UUID(),
            name: name,
            description: descriptionText,
            isRequired: isRequired,
            type: selectedType,
            suggestions: buildSuggestions(),
            currentValue: currentValueText
        )
        if selectedID != nil {
            switch state.updateParameter(param) {
            case .success:
                errorMessage = nil
                onClose()
            case .failure(let err):
                errorMessage = err.localizedDescription
            }
        } else {
            switch state.addParameter(param) {
            case .success(let newID):
                selectedID = newID
                errorMessage = nil
                onClose()
            case .failure(let err):
                errorMessage = err.localizedDescription
            }
        }
    }

    private func deleteSelected() {
        guard let id = selectedID else { return }
        switch state.deleteParameter(id) {
        case .success:
            errorMessage = nil
            if let first = state.parameters.first {
                load(first)
            } else {
                createDraftParameter()
            }
        case .failure(let err):
            errorMessage = err.localizedDescription
        }
    }
}

// MARK: - 2. Data Source Settings Dialog (K6-02)

struct DataSourceSettingsDialog: View {
    let state: QueryEditorState
    let onClose: () -> Void

    @State private var selectedSourceID: String?
    @State private var editingPath: String = ""
    @State private var editingServer: String = ""
    @State private var editingDatabase: String = ""
    @State private var statusMessage: String?
    @State private var isError: Bool = false

    private var selectedSource: QueryDataSource? {
        state.dataSources.first { $0.id == selectedSourceID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Cài đặt nguồn dữ liệu", "Data source settings"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            Text(bi("Quản lý đường dẫn tệp, thư mục hoặc máy chủ dùng trong các truy vấn của tệp hiện tại.",
                    "Manage file, folder, or server locations used across queries in the current file."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if state.dataSources.isEmpty {
                        Text(bi("Chưa phát hiện nguồn dữ liệu ngoài nào trong các truy vấn.",
                                "No external data sources detected in the current queries."))
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                            .padding(12)
                    } else {
                        ForEach(state.dataSources) { src in
                            Button {
                                select(src)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: iconName(for: src.kind))
                                        .foregroundStyle(DS.Palette.accent)
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(src.location.displayText)
                                            .font(DS.Typeface.bodySmall)
                                            .foregroundStyle(DS.Palette.label)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        Text("\(src.kind.rawValue.uppercased()) · \(src.queryNames.joined(separator: ", "))")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(DS.Palette.secondaryLabel)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(selectedSourceID == src.id ? DS.Palette.accent.opacity(0.14) : Color.clear)
                                )
                            }
                            .buttonStyle(.biPlain)
                            .accessibilityIdentifier("bipro.pq.datasources.item.\(src.kind.rawValue)")
                        }
                    }
                }
            }
            .frame(height: 150)
            .background(RoundedRectangle(cornerRadius: 6).fill(DS.Palette.canvas))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator))

            if let src = selectedSource {
                VStack(alignment: .leading, spacing: 8) {
                    Text(bi("Đổi nguồn cho \(src.queryNames.count) truy vấn", "Change source for \(src.queryNames.count) query(s)"))
                        .font(DS.Typeface.bodySmall.weight(.semibold))
                        .foregroundStyle(DS.Palette.label)

                    if case .database = src.location {
                        HStack(spacing: 8) {
                            TextField(bi("Máy chủ (host:port)", "Server (host:port)"), text: $editingServer)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("bipro.pq.datasources.server")
                            TextField(bi("Cơ sở dữ liệu", "Database"), text: $editingDatabase)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("bipro.pq.datasources.database")
                        }
                    } else {
                        HStack(spacing: 8) {
                            TextField(bi("Đường dẫn mới", "New path"), text: $editingPath)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("bipro.pq.datasources.path")
                            Button(bi("Duyệt…", "Browse…")) {
                                if let picked = GetDataFilePicker.pick(src.kind) {
                                    editingPath = picked
                                }
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            .accessibilityIdentifier("bipro.pq.datasources.browse")
                        }
                    }

                    HStack {
                        Button(bi("Áp dụng đổi nguồn", "Change Source")) {
                            applyChange(for: src)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("bipro.pq.datasources.apply")
                        Spacer()
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 6).fill(DS.Palette.canvas))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator))
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(isError ? DS.Palette.danger : DS.Palette.accent)
            }

            HStack {
                Spacer()
                Button(bi("Đóng", "Close"), action: onClose)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("bipro.pq.datasources.close")
            }
        }
        .padding(16)
        .frame(width: 540)
        .background(DS.Palette.chrome)
        .onAppear {
            if let first = state.dataSources.first { select(first) }
        }
    }

    private func select(_ src: QueryDataSource) {
        selectedSourceID = src.id
        statusMessage = nil
        switch src.location {
        case .file(let p), .folder(let p):
            editingPath = p
            editingServer = ""
            editingDatabase = ""
        case .database(let srv, let db):
            editingPath = ""
            editingServer = srv
            editingDatabase = db
        }
    }

    private func applyChange(for src: QueryDataSource) {
        let newLoc: QuerySourceLocation
        switch src.location {
        case .file: newLoc = .file(path: editingPath)
        case .folder: newLoc = .folder(path: editingPath)
        case .database: newLoc = .database(server: editingServer, database: editingDatabase)
        }
        Task { @MainActor in
            let res = await state.changeSource(src.id, to: newLoc)
            switch res {
            case .success:
                isError = false
                statusMessage = bi("Đã cập nhật nguồn dữ liệu cho các truy vấn liên quan.", "Updated the data source across referencing queries.")
                if let updated = state.dataSources.first(where: { $0.location == newLoc }) {
                    selectedSourceID = updated.id
                }
            case .failure(let err):
                isError = true
                statusMessage = err.localizedDescription
            }
        }
    }

    private func iconName(for kind: SourceKind) -> String {
        switch kind {
        case .excel: "tablecells.fill"
        case .csv: "doc.text.fill"
        case .json: "curlybraces"
        case .parquet: "square.stack.3d.down.right.fill"
        case .sqlite: "cylinder.split.1x2.fill"
        case .postgres: "server.rack"
        case .mysql: "cylinder.fill"
        case .sqlServer: "externaldrive.connected.to.line.below.fill"
        case .web: "globe"
        case .odata: "dot.radiowaves.left.and.right"
        case .folder: "folder.fill"
        }
    }
}

// MARK: - 3. Recent Sources Dialog (K6-03)

struct RecentSourcesDialog: View {
    let state: QueryEditorState
    let onClose: () -> Void

    @State private var selectedID: String?
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Nguồn gần đây", "Recent Sources"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if state.recentSources.isEmpty {
                        Text(bi("Chưa có nguồn nào được mở gần đây.", "No recent sources yet."))
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                            .padding(12)
                    } else {
                        ForEach(state.recentSources) { src in
                            Button {
                                selectedID = src.id
                                errorMessage = nil
                            } label: {
                                HStack(spacing: 8) {
                                    Text(src.kind.rawValue.uppercased())
                                        .font(.system(size: 10, weight: .semibold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(RoundedRectangle(cornerRadius: 4).fill(DS.Palette.accent.opacity(0.14)))
                                        .foregroundStyle(DS.Palette.accent)
                                    Text(src.location.displayText)
                                        .font(DS.Typeface.bodySmall)
                                        .foregroundStyle(DS.Palette.label)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer()
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(selectedID == src.id ? DS.Palette.accent.opacity(0.14) : Color.clear)
                                )
                            }
                            .buttonStyle(.biPlain)
                        }
                    }
                }
            }
            .frame(height: 180)
            .background(RoundedRectangle(cornerRadius: 6).fill(DS.Palette.canvas))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator))

            if let errorMessage {
                Text(errorMessage)
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.danger)
            }

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onClose)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("bipro.pq.recent.cancel")
                Button(bi("Kết nối", "Connect")) {
                    connectSelected()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(selectedID == nil || isLoading)
                .accessibilityIdentifier("bipro.pq.recent.connect")
            }
        }
        .padding(16)
        .frame(width: 480)
        .background(DS.Palette.chrome)
        .onAppear { selectedID = state.recentSources.first?.id }
    }

    private func connectSelected() {
        guard let src = state.recentSources.first(where: { $0.id == selectedID }) else { return }
        isLoading = true
        Task { @MainActor in
            let res = await state.addQueries(fromRecentSource: src, selectedItemIDs: [])
            isLoading = false
            switch res {
            case .success: onClose()
            case .failure(let err): errorMessage = err.localizedDescription
            }
        }
    }
}

// MARK: - 4. Combine Files Dialog (K6-04)

struct CombineFilesDialog: View {
    let availableColumns: [String]
    let sampleFileNames: [String]
    let onCommit: (CombineFilesOptions) -> Void
    let onCancel: () -> Void

    @State private var contentColumn: String
    @State private var sampleChoice: String = ""
    @State private var formatKind: FormatChoice = .csv
    @State private var excelItemName: String = "Sheet1"
    @State private var excelIsTable: Bool = false
    @State private var skipErrors: Bool = false

    enum FormatChoice: String, CaseIterable, Identifiable {
        case csv, excel
        var id: String { rawValue }
    }

    init(
        availableColumns: [String],
        sampleFileNames: [String],
        onCommit: @escaping (CombineFilesOptions) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.availableColumns = availableColumns
        self.sampleFileNames = sampleFileNames
        self.onCommit = onCommit
        self.onCancel = onCancel
        let defaultCol = availableColumns.first(where: { $0.caseInsensitiveCompare("Content") == .orderedSame })
            ?? availableColumns.first ?? "Content"
        _contentColumn = State(initialValue: defaultCol)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Gộp tệp", "Combine Files"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Cột nhị phân", "Binary column"))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                Picker("", selection: $contentColumn) {
                    ForEach(availableColumns.isEmpty ? ["Content"] : availableColumns, id: \.self) { col in
                        Text(col).tag(col)
                    }
                }
                .labelsHidden()
                .accessibilityIdentifier("bipro.pq.combine.column")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Tệp mẫu", "Sample File"))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                Picker("", selection: $sampleChoice) {
                    Text(bi("Tệp đầu tiên", "First File")).tag("")
                    ForEach(sampleFileNames, id: \.self) { fn in
                        Text(fn).tag(fn)
                    }
                }
                .labelsHidden()
                .accessibilityIdentifier("bipro.pq.combine.sample")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Định dạng tệp", "File format"))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                Picker("", selection: $formatKind) {
                    Text("CSV").tag(FormatChoice.csv)
                    Text("Excel (.xlsx)").tag(FormatChoice.excel)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("bipro.pq.combine.format")
            }

            if formatKind == .excel {
                HStack(spacing: 8) {
                    TextField(bi("Tên trang tính / bảng", "Sheet / Table name"), text: $excelItemName)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("bipro.pq.combine.excelItem")
                    Toggle(bi("Là Table", "Named Table"), isOn: $excelIsTable)
                        .toggleStyle(.checkbox)
                }
            }

            Toggle(bi("Bỏ qua tệp bị lỗi", "Skip files with errors"), isOn: $skipErrors)
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("bipro.pq.combine.skipErrors")

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("bipro.pq.combine.cancel")
                Button(bi("OK", "OK")) {
                    let fmt: CombineFileFormat = formatKind == .csv
                        ? .csv
                        : .excel(itemName: excelItemName.trimmingCharacters(in: .whitespacesAndNewlines),
                                 itemKind: excelIsTable ? .namedTable : .sheet)
                    onCommit(CombineFilesOptions(
                        contentColumn: contentColumn,
                        sampleFileName: sampleChoice.isEmpty ? nil : sampleChoice,
                        format: fmt,
                        skipFilesWithErrors: skipErrors
                    ))
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(formatKind == .excel && excelItemName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("bipro.pq.combine.ok")
            }
        }
        .padding(16)
        .frame(width: 430)
        .background(DS.Palette.chrome)
    }
}

// MARK: - 5. Diagnostic Options Dialog (K7-03)

struct DiagnosticOptionsDialog: View {
    @State var options: QueryDiagnosticsOptions
    let onCommit: (QueryDiagnosticsOptions) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Tuỳ chọn chẩn đoán", "Diagnostic Options"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            Text(bi("Chọn các sự kiện được ghi lại khi bật Start Diagnostics.",
                    "Choose which evaluations are recorded while Start Diagnostics is active."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

            Toggle(bi("Ghi thời gian xem trước bước (Preview)", "Record step preview evaluations"), isOn: $options.includePreview)
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("bipro.pq.diag.includePreview")

            Toggle(bi("Ghi thời gian Close & Apply", "Record Close & Apply evaluations"), isOn: $options.includeApply)
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("bipro.pq.diag.includeApply")

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("bipro.pq.diag.cancel")
                Button(bi("OK", "OK")) { onCommit(options) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("bipro.pq.diag.ok")
            }
        }
        .padding(16)
        .frame(width: 400)
        .background(DS.Palette.chrome)
    }
}
