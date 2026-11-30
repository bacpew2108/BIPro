// Phase K5-02: Create Function & Invoke Custom Function dialogs (REA: createfunctionquerycontrol.js, insertcolumninvocationbuilder.js).

import Foundation
import MEngine
import SwiftUI

// MARK: - Create Function Dialog

struct CreateFunctionDialog: View {
    let sourceQueryName: String
    let candidateSourceQueries: [String]
    @State private var functionName: String
    @State private var paramRows: [ParamRow]
    @State private var errorMessage: String? = nil

    struct ParamRow: Identifiable {
        let id = UUID()
        var name: String
        var sourceQuery: String
    }

    let onCommit: (_ name: String, _ parameters: [QueryFunctionParameter]) -> String?
    let onCancel: () -> Void

    init(
        sourceQueryName: String,
        candidateSourceQueries: [String],
        suggestedName: String,
        onCommit: @escaping (_ name: String, _ parameters: [QueryFunctionParameter]) -> String?,
        onCancel: @escaping () -> Void
    ) {
        self.sourceQueryName = sourceQueryName
        self.candidateSourceQueries = candidateSourceQueries
        self._functionName = State(initialValue: suggestedName)
        self._paramRows = State(initialValue: candidateSourceQueries.prefix(1).map { ParamRow(name: $0, sourceQuery: $0) })
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "function")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(bi("Tạo hàm tuỳ chỉnh", "Create Function"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            Text(bi("Tạo hàm M từ truy vấn \"\(sourceQueryName)\".", "Create an M function from query \"\(sourceQueryName)\"."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Tên hàm", "Function name"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("", text: $functionName)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
                    .accessibilityIdentifier("bipro.pq.createFn.name")
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(bi("Tham số hàm", "Parameters"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    Spacer()
                    Button {
                        let nextName = "Parameter\(paramRows.count + 1)"
                        paramRows.append(ParamRow(name: nextName, sourceQuery: candidateSourceQueries.first ?? ""))
                    } label: {
                        Label(bi("Thêm tham số", "Add parameter"), systemImage: "plus")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                if paramRows.isEmpty {
                    Text(bi("Hàm không tham số (có thể thêm tham số nếu cần).", "No parameters (you can add parameters if needed)."))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                } else {
                    ForEach(Array(paramRows.indices), id: \.self) { idx in
                        HStack(spacing: 6) {
                            TextField(bi("Tên tham số", "Parameter"), text: $paramRows[idx].name)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 140)
                            Text("←").foregroundStyle(DS.Palette.tertiaryLabel)
                            TextField(bi("Thay tham chiếu (tuỳ chọn)", "Replace ref (optional)"), text: $paramRows[idx].sourceQuery)
                                .textFieldStyle(.roundedBorder)
                            Button {
                                paramRows.remove(at: idx)
                            } label: {
                                Image(systemName: "trash").font(.system(size: 10)).frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain).biHover()
                        }
                    }
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.danger)
            }

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(bi("OK", "OK")) {
                    let params = paramRows.map { QueryFunctionParameter(name: $0.name, sourceQuery: $0.sourceQuery) }
                    if let err = onCommit(functionName.trimmingCharacters(in: .whitespacesAndNewlines), params) {
                        errorMessage = err
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(functionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.createFn.ok")
            }
        }
        .padding(18)
        .frame(width: 480)
        .background(DS.Palette.chrome)
    }
}

// MARK: - Invoke Custom Function Dialog Model + View

public struct InvokeFunctionDialogModel: Sendable, Equatable {
    public enum ArgMode: String, Sendable, Equatable, CaseIterable {
        case column
        case literal
        case query
    }

    public struct ArgRow: Identifiable, Sendable, Equatable {
        public let id: UUID
        public var parameter: String
        public var mode: ArgMode
        public var columnName: String
        public var literalText: String
        public var queryName: String

        public init(id: UUID = UUID(), parameter: String, mode: ArgMode = .column,
                    columnName: String = "", literalText: String = "", queryName: String = "") {
            self.id = id
            self.parameter = parameter
            self.mode = mode
            self.columnName = columnName
            self.literalText = literalText
            self.queryName = queryName
        }
    }

    public struct FunctionOption: Sendable, Equatable {
        public let name: String
        public let parameters: [String]
        public init(name: String, parameters: [String]) {
            self.name = name
            self.parameters = parameters
        }
    }

    public var newColumnName: String
    public var availableFunctions: [FunctionOption]
    public var availableColumns: [String]
    public var availableQueries: [String]
    public var selectedFunction: String
    public var arguments: [ArgRow]

    public init(
        newColumnName: String = "",
        availableFunctions: [FunctionOption],
        availableColumns: [String],
        availableQueries: [String] = [],
        selectedFunction: String? = nil
    ) {
        self.availableFunctions = availableFunctions
        self.availableColumns = availableColumns
        self.availableQueries = availableQueries
        let chosen = selectedFunction ?? availableFunctions.first?.name ?? ""
        self.selectedFunction = chosen
        self.newColumnName = newColumnName.isEmpty ? chosen : newColumnName
        self.arguments = Self.defaultRows(for: chosen, in: availableFunctions, columns: availableColumns, queries: availableQueries)
    }

    public init?(from command: StepCommand, availableFunctions: [FunctionOption],
                 availableColumns: [String], availableQueries: [String] = []) {
        guard case .invokeFunction(let name, let fn, let args) = command else { return nil }
        self.availableFunctions = availableFunctions
        self.availableColumns = availableColumns
        self.availableQueries = availableQueries
        self.selectedFunction = fn
        self.newColumnName = name
        let firstCol = availableColumns.first ?? ""
        let firstQ = availableQueries.first ?? ""
        self.arguments = args.map { arg in
            switch arg.value {
            case .column(let c):
                return ArgRow(parameter: arg.parameter, mode: .column, columnName: c, literalText: "", queryName: firstQ)
            case .literal(let lit):
                let str: String
                switch lit {
                case .text(let s): str = s
                case .number(let d): str = d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d)
                case .logical(let b): str = b ? "true" : "false"
                default: str = ""
                }
                return ArgRow(parameter: arg.parameter, mode: .literal, columnName: firstCol, literalText: str, queryName: firstQ)
            case .query(let q):
                return ArgRow(parameter: arg.parameter, mode: .query, columnName: firstCol, literalText: "", queryName: q)
            }
        }
    }

    public mutating func selectFunction(_ name: String) {
        selectedFunction = name
        if newColumnName.isEmpty || availableFunctions.contains(where: { $0.name == newColumnName }) {
            newColumnName = name
        }
        arguments = Self.defaultRows(for: name, in: availableFunctions, columns: availableColumns, queries: availableQueries)
    }

    public var isValid: Bool {
        !newColumnName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !selectedFunction.isEmpty
    }

    public func command() -> StepCommand? {
        guard isValid else { return nil }
        let built = arguments.map { row -> FunctionArgument in
            let val: FunctionArgumentValue
            switch row.mode {
            case .column:
                val = .column(row.columnName)
            case .query:
                val = .query(row.queryName)
            case .literal:
                let t = row.literalText.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty || t.lowercased() == "null" { val = .literal(.null) }
                else if t.lowercased() == "true" { val = .literal(.logical(true)) }
                else if t.lowercased() == "false" { val = .literal(.logical(false)) }
                else if let n = Double(t), n.isFinite { val = .literal(.number(n)) }
                else { val = .literal(.text(row.literalText)) }
            }
            return FunctionArgument(parameter: row.parameter, value: val)
        }
        return .invokeFunction(
            name: newColumnName.trimmingCharacters(in: .whitespacesAndNewlines),
            function: selectedFunction,
            arguments: built
        )
    }

    private static func defaultRows(for fn: String, in options: [FunctionOption],
                                    columns: [String], queries: [String]) -> [ArgRow] {
        guard let opt = options.first(where: { $0.name == fn }) else { return [] }
        let firstCol = columns.first ?? ""
        let firstQ = queries.first ?? ""
        return opt.parameters.map { p in
            ArgRow(parameter: p, mode: columns.isEmpty ? .literal : .column, columnName: firstCol, literalText: "", queryName: firstQ)
        }
    }
}

struct InvokeFunctionDialog: View {
    @State private var model: InvokeFunctionDialogModel
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    init(
        model: InvokeFunctionDialogModel,
        onCommit: @escaping (StepCommand) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self._model = State(initialValue: model)
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "function")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(bi("Gọi hàm tuỳ chỉnh", "Invoke Custom Function"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            if model.availableFunctions.isEmpty {
                Text(bi("Chưa có truy vấn hàm nào. Bấm chuột phải vào một truy vấn ở khung Truy vấn và chọn \"Tạo hàm…\".", "No function queries exist yet. Right-click a query in the Queries pane and choose \"Create Function…\"."))
                    .font(DS.Typeface.body)
                    .foregroundStyle(DS.Palette.secondaryLabel)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Tên cột mới", "New column name"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("", text: $model.newColumnName)
                        .textFieldStyle(.roundedBorder)
                        .font(DS.Typeface.body)
                        .accessibilityIdentifier("bipro.pq.invokeFn.name")
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Truy vấn hàm", "Function query"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    Picker("", selection: Binding(
                        get: { model.selectedFunction },
                        set: { model.selectFunction($0) }
                    )) {
                        ForEach(model.availableFunctions, id: \.name) { opt in
                            Text(opt.name).tag(opt.name)
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("bipro.pq.invokeFn.picker")
                }

                if !model.arguments.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(bi("Đối số", "Arguments"))
                            .font(DS.Typeface.labelSmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                        ForEach(Array(model.arguments.indices), id: \.self) { idx in
                            HStack(spacing: 8) {
                                Text(model.arguments[idx].parameter)
                                    .font(DS.Typeface.body)
                                    .frame(width: 110, alignment: .leading)
                                Picker("", selection: $model.arguments[idx].mode) {
                                    Text(bi("Cột", "Column")).tag(InvokeFunctionDialogModel.ArgMode.column)
                                    Text(bi("Giá trị", "Value")).tag(InvokeFunctionDialogModel.ArgMode.literal)
                                    if !model.availableQueries.isEmpty {
                                        Text(bi("Truy vấn", "Query")).tag(InvokeFunctionDialogModel.ArgMode.query)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 90)

                                switch model.arguments[idx].mode {
                                case .column:
                                    Picker("", selection: $model.arguments[idx].columnName) {
                                        ForEach(model.availableColumns, id: \.self) { Text($0).tag($0) }
                                    }
                                    .labelsHidden()
                                case .literal:
                                    TextField(bi("Nhập giá trị", "Enter value"), text: $model.arguments[idx].literalText)
                                        .textFieldStyle(.roundedBorder)
                                case .query:
                                    Picker("", selection: $model.arguments[idx].queryName) {
                                        ForEach(model.availableQueries, id: \.self) { Text($0).tag($0) }
                                    }
                                    .labelsHidden()
                                }
                            }
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(bi("OK", "OK")) {
                    if let cmd = model.command() { onCommit(cmd) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.isValid)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.invokeFn.ok")
            }
        }
        .padding(18)
        .frame(width: 480)
        .background(DS.Palette.chrome)
    }
}
