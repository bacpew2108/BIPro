import SwiftUI
import ColumnStore
import MEngine

// MARK: - Popover Parameter Sheet / View

struct QueryFilterValue {
    let label: String
    let literal: MLiteral
    let count: Int
}

enum PopoverCommandType {
    case rowCount
    case rowRange
    case alternateRows
    case replaceValue
    case replaceErrors
    case splitByDelimiter
    case splitByNumberOfChars
    case splitByPositions
    case charCount
    case singleDelimiter
    case betweenDelimiters
    case filterEquals([QueryFilterValue])
    case chooseColumns
    case changeTypeUsingLocale
    case pivot
}

struct QueryCommandPopoverView: View {
    let command: QueryRibbonCommand
    let type: PopoverCommandType
    let selectedColumns: [String]
    let columnTypes: [String: DAXType]
    let columnSourceTypes: [String: MSourceType]
    let allColumns: [String]
    let parameterNames: [String]
    let alwaysAllowParameters: Bool
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    // Local form states
    @State private var rowCountText: String = "10"
    @State private var firstRowText: String = "1"
    @State private var rowsToKeepText: String = "1"
    @State private var replaceOldText: String = ""
    @State private var replaceNewText: String = ""
    @State private var replaceOldUsesParam: Bool = false
    @State private var replaceNewUsesParam: Bool = false
    @State private var replaceOldParam: String = ""
    @State private var replaceNewParam: String = ""
    @State private var replaceErrorText: String = "0"
    @State private var delimiterText: String = " "
    @State private var endDelimiterText: String = ")"
    @State private var charCountText: String = "3"
    @State private var splitCountText: String = "2"
    @State private var splitPositionsText: String = "0,3"
    @State private var selectedFilterIndices: Set<Int> = []
    @State private var keptColumns: Set<String> = []
    @State private var localeColumnType: MColumnType = .decimal
    @State private var culture = "en-US"
    @State private var pivotValueColumn: String?
    @State private var pivotAggregation: PivotAggregation?

    init(
        command: QueryRibbonCommand,
        type: PopoverCommandType,
        selectedColumns: [String],
        columnTypes: [String: DAXType],
        columnSourceTypes: [String: MSourceType] = [:],
        allColumns: [String],
        initialReplaceOld: String? = nil,
        parameterNames: [String] = [],
        alwaysAllowParameters: Bool = false,
        onCommit: @escaping (StepCommand) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.command = command
        self.type = type
        self.selectedColumns = selectedColumns
        self.columnTypes = columnTypes
        self.columnSourceTypes = columnSourceTypes
        self.allColumns = allColumns
        self.parameterNames = parameterNames
        self.alwaysAllowParameters = alwaysAllowParameters
        self.onCommit = onCommit
        self.onCancel = onCancel

        if let firstParam = parameterNames.first {
            _replaceOldParam = State(initialValue: firstParam)
            _replaceNewParam = State(initialValue: firstParam)
        }

        if let initialReplaceOld {
            _replaceOldText = State(initialValue: initialReplaceOld)
        }
        if case .filterEquals(let options) = type {
            _selectedFilterIndices = State(initialValue: Set(options.indices))
        }
        if case .changeTypeUsingLocale = type, let first = selectedColumns.first {
            let inferred = MColumnTypeCatalog.defaultType(for: columnTypes[first], sourceType: columnSourceTypes[first])
            _localeColumnType = State(initialValue: inferred)
        }
        _keptColumns = State(initialValue: Set(allColumns))
        if case .alternateRows = type {
            _rowCountText = State(initialValue: "1")
        }
        if case .pivot = type {
            _pivotValueColumn = State(initialValue: allColumns.first { !selectedColumns.contains($0) })
        }
    }

    /// Dựng ngữ cảnh lệnh giữ đủ `columnSourceTypes` và `dateColumns` để Replace Values / Replace Errors
    /// trên cột Date sinh `#date(...)` thay vì `#datetime(...)` (B-F8).
    static func makeContext(
        selectedColumns: [String],
        columnTypes: [String: DAXType],
        columnSourceTypes: [String: MSourceType] = [:],
        allColumns: [String]
    ) -> QueryRibbonContext {
        var ctx = QueryRibbonContext(
            selectedColumns: selectedColumns,
            columnTypes: columnTypes,
            allColumns: allColumns
        )
        ctx.columnSourceTypes = columnSourceTypes
        ctx.dateColumns = Set(columnSourceTypes.compactMap { $0.value == .date ? $0.key : nil })
        return ctx
    }

    private var currentContext: QueryRibbonContext {
        var ctx = Self.makeContext(
            selectedColumns: selectedColumns,
            columnTypes: columnTypes,
            columnSourceTypes: columnSourceTypes,
            allColumns: allColumns
        )
        switch type {
        case .rowCount:
            ctx.rowCount = Int(rowCountText)
        case .rowRange:
            ctx.firstRow = Int(firstRowText)
            ctx.rowCount = Int(rowCountText)
        case .alternateRows:
            ctx.firstRow = Int(firstRowText)
            ctx.rowCount = Int(rowCountText)
            ctx.alternateKeepRows = Int(rowsToKeepText)
        case .replaceValue:
            if replaceOldUsesParam {
                ctx.replaceOldParameter = replaceOldParam
            } else {
                ctx.replaceOld = replaceOldText
            }
            if replaceNewUsesParam {
                ctx.replaceNewParameter = replaceNewParam
            } else {
                ctx.replaceNew = replaceNewText
            }
        case .replaceErrors:
            ctx.replaceErrorText = replaceErrorText
        case .splitByDelimiter:
            ctx.delimiter = delimiterText
            ctx.splitColumnCount = Int(splitCountText)
        case .splitByNumberOfChars:
            ctx.charCount = Int(charCountText)
            ctx.splitColumnCount = Int(splitCountText)
        case .splitByPositions:
            let parts = splitPositionsText.split(separator: ",", omittingEmptySubsequences: false)
            let positions = parts.compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            if positions.count == parts.count { ctx.splitPositions = positions }
        case .charCount:
            ctx.charCount = Int(charCountText)
        case .singleDelimiter:
            ctx.delimiter = delimiterText
        case .betweenDelimiters:
            ctx.delimiter = delimiterText
            ctx.endDelimiter = endDelimiterText
        case .filterEquals(let options):
            if selectedFilterIndices.count != options.count {
                ctx.filterValues = options.indices.filter { selectedFilterIndices.contains($0) }.map { options[$0].literal }
            }
        case .chooseColumns:
            ctx.selectedColumns = allColumns.filter { keptColumns.contains($0) }
        case .changeTypeUsingLocale:
            ctx.localeColumnType = localeColumnType
            ctx.culture = culture.trimmingCharacters(in: .whitespacesAndNewlines)
        case .pivot:
            ctx.pivotValueColumn = pivotValueColumn
            ctx.pivotAggregation = currentPivotAggregation
        }
        return ctx
    }

    private var stepCommand: StepCommand? {
        command.stepCommand(context: currentContext)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi(command.title, command.localizedTitle(language: .en)))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            contentFields

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel")) {
                    onCancel()
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)

                Button("OK") {
                    if let cmd = stepCommand {
                        onCommit(cmd)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(stepCommand == nil)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(14)
        .frame(width: popoverWidth)
        .background(DS.Palette.canvas)
        .popoverElevation()
    }

    private var popoverWidth: CGFloat {
        switch type {
        case .filterEquals, .chooseColumns, .changeTypeUsingLocale, .splitByPositions: return 300
        case .pivot: return 360
        default: return 240
        }
    }

    private var pivotValueType: DAXType? { pivotValueColumn.flatMap { columnTypes[$0] } }

    private var currentPivotAggregation: PivotAggregation {
        if let pivotAggregation, pivotAggregation.isAvailable(for: pivotValueType) { return pivotAggregation }
        return PivotAggregation.sum.isAvailable(for: pivotValueType) ? .sum : .countAll
    }

    private func parameterField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(DS.Typeface.labelSmall)
                .foregroundStyle(DS.Palette.secondaryLabel)
            TextField(label, text: text, prompt: Text(""))
                .accessibilityLabel(label)
                .textFieldStyle(.roundedBorder)
                .font(DS.Typeface.body)
        }
    }

    @ViewBuilder
    private func replaceField(
        label: String,
        text: Binding<String>,
        usesParam: Binding<Bool>,
        paramName: Binding<String>,
        showParams: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                Spacer()
                if showParams {
                    Menu {
                        Button(bi("Giá trị", "Value")) { usesParam.wrappedValue = false }
                        Button(bi("Tham số", "Parameter")) { usesParam.wrappedValue = true }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: usesParam.wrappedValue ? "slider.horizontal.3" : "textformat.abc")
                                .font(.system(size: 10))
                            Text(usesParam.wrappedValue ? bi("Tham số", "Parameter") : bi("Giá trị", "Value"))
                                .font(DS.Typeface.labelSmall)
                        }
                        .foregroundStyle(usesParam.wrappedValue ? DS.Palette.accent : DS.Palette.secondaryLabel)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain).biHover()
                    .menuIndicator(.hidden)
                }
            }
            if showParams && usesParam.wrappedValue {
                if parameterNames.isEmpty {
                    Text(bi("Chưa có tham số nào", "No parameters defined"))
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                } else {
                    Picker("", selection: paramName) {
                        ForEach(parameterNames, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    .labelsHidden()
                }
            } else {
                TextField("", text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
            }
        }
    }

    @ViewBuilder
    private var contentFields: some View {
        switch type {
        case .rowCount:
            parameterField(bi("Số dòng", "Number of rows"), text: $rowCountText)

        case .rowRange:
            VStack(alignment: .leading, spacing: 8) {
                parameterField(bi("Dòng đầu tiên", "First row"), text: $firstRowText)
                parameterField(bi("Số dòng", "Number of rows"), text: $rowCountText)
            }

        case .alternateRows:
            VStack(alignment: .leading, spacing: 8) {
                parameterField(bi("Dòng đầu tiên cần xoá", "First row to remove"), text: $firstRowText)
                parameterField(bi("Số dòng cần xoá", "Number of rows to remove"), text: $rowCountText)
                parameterField(bi("Số dòng cần giữ", "Number of rows to keep"), text: $rowsToKeepText)
            }

        case .replaceValue:
            let showParams = alwaysAllowParameters || !parameterNames.isEmpty
            VStack(alignment: .leading, spacing: 8) {
                replaceField(
                    label: bi("Tìm:", "Find:"),
                    text: $replaceOldText,
                    usesParam: $replaceOldUsesParam,
                    paramName: $replaceOldParam,
                    showParams: showParams
                )
                replaceField(
                    label: bi("Thay bằng:", "Replace with:"),
                    text: $replaceNewText,
                    usesParam: $replaceNewUsesParam,
                    paramName: $replaceNewParam,
                    showParams: showParams
                )
            }

        case .replaceErrors:
            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Giá trị thay thế lỗi (nhập (null) để đặt giá trị rỗng)", "Replacement value (enter (null) for null)"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("0", text: $replaceErrorText)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
            }

        case .splitByDelimiter:
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Dấu phân cách:", "Delimiter:"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    TextField(bi("Dấu phân cách", "Delimiter"), text: $delimiterText)
                        .textFieldStyle(.roundedBorder)
                        .font(DS.Typeface.body)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Số cột (tối thiểu 2):", "Number of columns (min 2):"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("2", text: $splitCountText)
                        .textFieldStyle(.roundedBorder)
                        .font(DS.Typeface.body)
                }
            }

        case .splitByNumberOfChars:
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Số ký tự mỗi phần:", "Characters per split:"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("3", text: $charCountText)
                        .textFieldStyle(.roundedBorder)
                        .font(DS.Typeface.body)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Số cột (tối thiểu 2):", "Number of columns (min 2):"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("2", text: $splitCountText)
                        .textFieldStyle(.roundedBorder)
                        .font(DS.Typeface.body)
                }
            }

        case .splitByPositions:
            VStack(alignment: .leading, spacing: 6) {
                parameterField(bi("Vị trí", "Positions"), text: $splitPositionsText)
                Text(bi("Nhập vị trí từ 0 theo thứ tự tăng dần, cách nhau bằng dấu phẩy. Ví dụ 0, 3, 6.",
                        "Enter increasing positions from 0, separated by commas. Example 0, 3, 6."))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }

        case .charCount:
            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Số ký tự:", "Count:"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("3", text: $charCountText)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
            }

        case .singleDelimiter:
            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Dấu phân cách:", "Delimiter:"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("-", text: $delimiterText)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
            }

        case .betweenDelimiters:
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Dấu phân cách đầu:", "Start delimiter:"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("(", text: $delimiterText)
                        .textFieldStyle(.roundedBorder)
                        .font(DS.Typeface.body)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Dấu phân cách cuối:", "End delimiter:"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    TextField(")", text: $endDelimiterText)
                        .textFieldStyle(.roundedBorder)
                        .font(DS.Typeface.body)
                }
            }

        case .filterEquals(let options):
            VStack(alignment: .leading, spacing: 6) {
                Text(bi("Chọn giá trị để giữ lại:", "Select values to keep:"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(options.indices, id: \.self) { i in
                            let bucket = options[i]
                            let isChecked = selectedFilterIndices.contains(i)
                            Button {
                                if isChecked {
                                    selectedFilterIndices.remove(i)
                                } else {
                                    selectedFilterIndices.insert(i)
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    CheckboxMark(isOn: isChecked)
                                    Text(bucket.label.isEmpty ? biN("(Trống)", "(Blank)") : bucket.label)
                                        .font(DS.Typeface.bodySmall)
                                        .foregroundStyle(DS.Palette.label)
                                    Spacer()
                                    Text("\(bucket.count)")
                                        .font(DS.Typeface.mono)
                                        .foregroundStyle(DS.Palette.tertiaryLabel)
                                }
                            }
                            .buttonStyle(.plain).biHover()
                        }
                    }
                    .padding(4)
                }
                .frame(maxHeight: 140)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(DS.Palette.separator))

                HStack {
                    Button(bi("Chọn tất cả", "Select all")) {
                            selectedFilterIndices = Set(options.indices)
                    }
                    .buttonStyle(.plain).biHover()
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.accent)

                    Spacer()

                    Button(bi("Bỏ chọn", "Deselect all")) {
                            selectedFilterIndices.removeAll()
                    }
                    .buttonStyle(.plain).biHover()
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                }
            }

        case .chooseColumns:
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(allColumns, id: \.self) { name in
                        Toggle(name, isOn: Binding(get: { keptColumns.contains(name) }, set: { selected in
                            if selected { keptColumns.insert(name) } else { keptColumns.remove(name) }
                        }))
                        .toggleStyle(.checkbox)
                    }
                }
            }
            .frame(maxHeight: 220)

        case .changeTypeUsingLocale:
            VStack(alignment: .leading, spacing: 8) {
                Picker(bi("Kiểu dữ liệu", "Data Type"), selection: $localeColumnType) {
                    ForEach(MColumnTypeCatalog.orderedTypes, id: \.self) { colType in
                        Text(MColumnTypeCatalog.title(for: colType).localized).tag(colType)
                    }
                }
                TextField(bi("Thiết đặt vùng (ví dụ en-US, vi-VN)", "Locale (e.g. en-US, en-GB)"), text: $culture)
                    .textFieldStyle(.roundedBorder)
                if let samples = MColumnTypeCatalog.sampleInputs(for: localeColumnType, locale: culture.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(bi("Giá trị đầu vào mẫu:", "Sample input values:"))
                            .font(DS.Typeface.labelSmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                        Text(samples)
                            .font(DS.Typeface.mono)
                            .foregroundStyle(DS.Palette.tertiaryLabel)
                    }
                }
            }

        case .pivot:
            VStack(alignment: .leading, spacing: 10) {
                if let attribute = selectedColumns.first {
                    Text(bi("Dùng giá trị của cột “\(attribute)” làm tiêu đề cột mới.",
                            "Use the values in “\(attribute)” as the new column headers."))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                }
                Picker(bi("Cột giá trị", "Values Column"), selection: $pivotValueColumn) {
                    ForEach(allColumns.filter { !selectedColumns.contains($0) }, id: \.self) { name in
                        Text(name).tag(Optional(name))
                    }
                }
                .axID(AXID.pqPivotValues)
                Picker(bi("Phép tổng hợp", "Aggregate Value Function"),
                       selection: Binding(get: { currentPivotAggregation }, set: { pivotAggregation = $0 })) {
                    ForEach(PivotAggregation.allCases.filter { $0.isAvailable(for: pivotValueType) }, id: \.self) { aggregation in
                        Text(aggregation.localizedTitle).tag(aggregation)
                    }
                }
                .axID(AXID.pqPivotAggregation)
            }
        }
    }
}
