import SwiftUI
import ColumnStore
import MEngine

public struct QueryEditorWindow: View {
    public let state: QueryEditorState
    public let existingTableNames: Set<String>
    public let onApply: (_ closeAfterApplying: Bool) -> Void
    public let onClose: () -> Void
    public var scrollable: Bool = true

    // UI State
    @State private var activeTab: QueryRibbonTab = .home
    @State private var selectedColumns: [String] = []

    // View toggles
    @State private var options = PQViewOptions()
    @State private var queriesCollapsed: Bool = false

    // Popover / Sheet / Modal states
    @State private var activePopover: PopoverInfo? = nil
    @State private var activeSheet: ActiveSheet? = nil
    @State private var activeExpandColumn: String? = nil
    @State private var isAdvancedEditorPresented: Bool = false
    @State private var pendingInsertConfirmation: StepCommand? = nil
    @State private var showUnappliedChangesDialog: Bool = false
    @State private var ribbonErrorMessage: String? = nil

    private enum ActiveSheet: Identifiable {
        case merge
        case append
        case groupBy
        case customColumn
        case dependencies

        var id: Int {
            switch self {
            case .merge: return 1
            case .append: return 2
            case .groupBy: return 3
            case .customColumn: return 4
            case .dependencies: return 5
            }
        }
    }

    private struct PopoverInfo: Identifiable {
        let id = UUID()
        let command: QueryRibbonCommand
        let type: PopoverCommandType
    }

    public init(
        state: QueryEditorState,
        existingTableNames: Set<String>,
        onApply: @escaping (_ closeAfterApplying: Bool) -> Void,
        onClose: @escaping () -> Void,
        scrollable: Bool = true,
        initialTab: QueryRibbonTab = .home,
        initialSelectedColumns: [String] = []
    ) {
        self.state = state
        self.existingTableNames = existingTableNames
        self.onApply = onApply
        self.onClose = onClose
        self.scrollable = scrollable
        self._activeTab = State(initialValue: initialTab)
        self._selectedColumns = State(initialValue: initialSelectedColumns)
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Window Title Bar
                windowTitleBar
                    .hairline(.bottom)

                // Ribbon
                QueryRibbonView(
                    activeTab: $activeTab,
                    context: ribbonContext,
                    options: $options,
                    hasMergeCandidates: !state.mergeCandidates.isEmpty,
                    scrollable: scrollable,
                    onCommand: handleRibbonCommand,
                    onAction: handleRibbonAction
                )

                // Ribbon Error message strip
                if let err = ribbonErrorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(DS.Palette.danger)

                        Text(err)
                            .font(DS.Typeface.labelSmall)
                            .foregroundStyle(DS.Palette.danger)
                            .lineLimit(2)

                        Spacer()

                        Button {
                            ribbonErrorMessage = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(DS.Palette.secondaryLabel)
                        }
                        .buttonStyle(.plain).biHover()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(DS.Palette.danger.opacity(0.08))
                    .hairline(.bottom)
                }

                // Main 3-Column Layout (như Power BI: thanh công thức nằm trên lưới, giữa hai khung)
                HStack(spacing: 0) {
                    // Left Column: Queries Pane
                    QueryListView(
                        state: state,
                        existingTableNames: existingTableNames,
                        scrollable: scrollable,
                        collapsed: $queriesCollapsed
                    )
                    .hairline(.trailing)

                    // Center Column: Formula Bar + Grid + Column Profile
                    VStack(spacing: 0) {
                        if options.formulaBar {
                            FormulaBarView(state: state, scrollable: scrollable)
                        }

                        PreviewGridView(
                            state: state,
                            selectedColumns: $selectedColumns,
                            showColumnQuality: options.columnQuality,
                            showColumnDistribution: options.columnDistribution,
                            monospaced: options.monospaced,
                            showWhitespace: options.showWhitespace,
                            scrollable: scrollable,
                            onFilterColumn: { col in
                                openFilterPopover(for: col)
                            },
                            onExpandColumn: { col in
                                // Cột danh sách: mở thành dòng mới ngay (Desktop: "Expand to New Rows"); bảng/bản ghi: hộp chọn cột.
                                if state.expandableKind(of: col) == .list {
                                    executeCommand(.expandList(column: col))
                                } else {
                                    activeExpandColumn = col
                                }
                            }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if options.columnProfile, let singleCol = singleSelectedColumnProfile {
                            ColumnProfileView(
                                profile: singleCol,
                                previewRows: state.preview?.rowCount ?? 0,
                                scrollable: scrollable,
                                onClose: {
                                    options.columnProfile = false
                                }
                            )
                            .padding(8)
                            .background(DS.Palette.chrome)
                            .hairline(.top)
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                    // Right Column: Query Settings / Applied Steps
                    if options.querySettings {
                        AppliedStepsView(
                            state: state,
                            existingTableNames: existingTableNames,
                            scrollable: scrollable,
                            onClose: { options.querySettings = false }
                        )
                        .hairline(.leading)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Status Bar
                statusBar
                    .hairline(.top)
            }
            // Kích thước cố định chỉ để xuất ảnh PNG; trong cửa sổ thật (sheet) bố cục co giãn theo khung.
            .modifier(FixedImageFrame(enabled: !scrollable))
            .background(DS.Palette.canvas)
            .disabled(state.isApplying)
            .allowsHitTesting(!state.isApplying)

            // Overlays / Dialogs
            if let popover = activePopover {
                Color.black.opacity(0.2)
                    .ignoresSafeArea()
                    .onTapGesture {   // biHover-exempt: nền mờ, bấm để đóng hộp
                        activePopover = nil
                    }

                QueryCommandPopoverView(
                    command: popover.command,
                    type: popover.type,
                    selectedColumns: selectedColumns,
                    columnTypes: ribbonContext.columnTypes,
                    allColumns: ribbonContext.allColumns,
                    onCommit: { cmd in
                        activePopover = nil
                        executeCommand(cmd)
                    },
                    onCancel: {
                        activePopover = nil
                    }
                )
            }

            if let colName = activeExpandColumn, let nestedCols = state.nestedColumns(of: colName) {
                Color.black.opacity(0.2)
                    .ignoresSafeArea()
                    .onTapGesture {   // biHover-exempt: nền mờ, bấm để đóng hộp
                        activeExpandColumn = nil
                    }

                ExpandColumnPopover(
                    sourceColumn: colName,
                    columns: nestedCols,
                    kind: state.expandableKind(of: colName) == .record ? .record : .table,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        activeExpandColumn = nil
                        executeCommand(cmd)
                    },
                    onCancel: {
                        activeExpandColumn = nil
                    }
                )
            }

            if let pending = pendingInsertConfirmation {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()

                insertStepDialog(command: pending)
            }

            if showUnappliedChangesDialog {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()

                unappliedChangesDialog
            }
        }
        .sheet(isPresented: $isAdvancedEditorPresented) {
            AdvancedEditorSheet(state: state, scrollable: scrollable) {
                isAdvancedEditorPresented = false
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .merge:
                MergeDialog(
                    state: state,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        let outcome = executeCommand(cmd)
                        if case .applied = outcome { activeSheet = nil }
                        if case .needsInsertConfirmation = outcome { activeSheet = nil }
                        return outcome
                    },
                    onCancel: { activeSheet = nil }
                )
            case .append:
                AppendDialog(
                    state: state,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        let outcome = executeCommand(cmd)
                        if case .applied = outcome { activeSheet = nil }
                        if case .needsInsertConfirmation = outcome { activeSheet = nil }
                        return outcome
                    },
                    onCancel: { activeSheet = nil }
                )
            case .groupBy:
                GroupByDialog(
                    state: state,
                    initialSelectedColumns: selectedColumns,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        let outcome = executeCommand(cmd)
                        if case .applied = outcome { activeSheet = nil }
                        if case .needsInsertConfirmation = outcome { activeSheet = nil }
                        return outcome
                    },
                    onCancel: { activeSheet = nil }
                )
            case .customColumn:
                CustomColumnDialog(
                    state: state,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        let outcome = executeCommand(cmd)
                        if case .applied = outcome { activeSheet = nil }
                        if case .needsInsertConfirmation = outcome { activeSheet = nil }
                        return outcome
                    },
                    onCancel: { activeSheet = nil }
                )
            case .dependencies:
                QueryDependenciesView(
                    state: state,
                    scrollable: scrollable,
                    onClose: { activeSheet = nil }
                )
            }
        }
        .onAppear {
            initDefaultColumnSelection()
        }
        .onChange(of: state.preview?.columns.map(\.name)) { _, _ in
            initDefaultColumnSelection()
        }
    }

    // MARK: - Window Title Bar

    private var windowTitleBar: some View {
        HStack(spacing: 8) {
            // Ba nút đèn chỉ vẽ trong ảnh PNG (không có thanh tiêu đề hệ thống); trong sheet thật không vẽ nút giả.
            if !scrollable {
                HStack(spacing: 6) {
                    Circle().fill(Color(hex: "#FF5F57")!).frame(width: 12, height: 12)
                    Circle().fill(Color(hex: "#FEBC2E")!).frame(width: 12, height: 12)
                    Circle().fill(Color(hex: "#28C840")!).frame(width: 12, height: 12)
                }
                .padding(.leading, 8)
            }

            Spacer()

            // Window title
            HStack(spacing: 6) {
                Text("\(state.selectedQuery?.name ?? bi("Truy vấn", "Query")) — \(bi("Trình chỉnh sửa truy vấn", "Power Query Editor"))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.Palette.label)
                    .lineLimit(1)

                if state.hasPendingChanges {
                    Badge(text: bi("Đã sửa", "Modified"), color: DS.Palette.warning)
                }
            }

            Spacer()

            if scrollable {
                // Power BI: nút đóng ở góc thanh tiêu đề; Esc cũng đóng (hỏi khi còn thay đổi chưa áp dụng).
                Button { handleCloseAttempt() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 24, height: 20)
                }
                .buttonStyle(.plain).biHover()
                .keyboardShortcut(.cancelAction)
                .help(bi("Đóng (Esc)", "Close (Esc)"))
                .accessibilityLabel(bi("Đóng", "Close"))
                .axID(AXID.dialog("queryEditor", "close"))
            } else {
                Color.clear.frame(width: 48, height: 12)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(DS.Palette.chrome)
    }

    // MARK: - Status Bar

    private var statusBar: some View {
        let lang = AppPreferences.shared.effectiveLanguage
        return VStack(spacing: 0) {
            if let applyMsg = state.applyMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.Palette.danger)
                    Text(applyMsg)
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.danger)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        state.applyMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                    }
                    .buttonStyle(.plain).biHover()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 3)
                .background(DS.Palette.danger.opacity(0.08))
                .hairline(.bottom)
            }

            // Hai đầu như Power BI: số cột/dòng và phạm vi lập hồ sơ; giờ tải bản xem trước.
            HStack(spacing: 14) {
                let cols = state.preview?.columns.count ?? 0
                let rows = state.preview?.rowCount ?? 0
                Text(QueryEditorFormat.statusLeft(columns: cols, rows: rows, language: lang))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.label)
                    .lineLimit(1)
                    .axID(AXID.pqStatusLeft)

                Text(bi("Phân tích cột dựa trên 1000 dòng đầu", "Column profiling based on top 1000 rows"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if state.isApplying {
                    ProgressView()
                        .controlSize(.small)
                    Text(bi("Đang áp dụng…", "Applying…"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                }

                if let date = state.previewDate, state.preview != nil {
                    Text(QueryEditorFormat.previewStamp(date, language: lang))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .lineLimit(1)
                        .axID(AXID.pqStatusRight)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(DS.Palette.chrome)
        }
    }

    // MARK: - Dialogs

    private func insertStepDialog(command: StepCommand) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(DS.Palette.warning)

                Text(bi("Chèn bước", "Insert Step"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
            }

            Text(bi("Bạn có chắc muốn chèn một bước không? Chèn bước ở giữa có thể ảnh hưởng đến các bước sau và làm truy vấn bị lỗi.",
                    "Are you sure you want to insert a step? Inserting an intermediate step may affect subsequent steps and break the query."))
                .font(DS.Typeface.body)
                .foregroundStyle(DS.Palette.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()

                Button(bi("Huỷ", "Cancel")) {
                    pendingInsertConfirmation = nil
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)

                Button(bi("Chèn", "Insert")) {
                    pendingInsertConfirmation = nil
                    executeCommand(command, confirmInsert: true)
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(width: 440)
        .background(DS.Palette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.tile))
        .popoverElevation()
    }

    private var unappliedChangesDialog: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(DS.Palette.warning)

                Text(bi("Thay đổi chưa áp dụng", "Unapplied Changes"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
            }

            Text(bi("Có thay đổi trong truy vấn chưa được áp dụng vào mô hình.", "There are pending changes in your queries that have not been applied to the model."))
                .font(DS.Typeface.body)
                .foregroundStyle(DS.Palette.secondaryLabel)

            HStack(spacing: 8) {
                Spacer()

                Button(bi("Huỷ", "Cancel")) {
                    showUnappliedChangesDialog = false
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier(AXID.pqPending("cancel"))

                Button(bi("Chưa áp dụng", "Not Now")) {
                    showUnappliedChangesDialog = false
                    onClose()
                }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier(AXID.pqPending("later"))

                Button(bi("Áp dụng", "Apply")) {
                    showUnappliedChangesDialog = false
                    onApply(true)
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(width: 440)
        .background(DS.Palette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.tile))
        .popoverElevation()
    }

    // MARK: - Context & Helpers

    private var ribbonContext: QueryRibbonContext {
        let cols = state.preview?.columns ?? []
        var types: [String: DAXType] = [:]
        for c in cols {
            types[c.name] = c.data.type
        }
        var context = QueryRibbonContext(
            selectedColumns: selectedColumns,
            columnTypes: types,
            allColumns: cols.map(\.name)
        )
        context.dateColumns = Set(cols.filter { $0.sourceType == .date }.map(\.name))
        return context
    }

    private var singleSelectedColumnProfile: ColumnProfile? {
        guard selectedColumns.count == 1,
              let name = selectedColumns.first else { return nil }
        return state.profiles.first { $0.columnName == name }
    }

    private func initDefaultColumnSelection() {
        if selectedColumns.isEmpty, let firstCol = state.preview?.columns.first?.name {
            selectedColumns = [firstCol]
        }
    }

    private func handleRibbonCommand(_ command: QueryRibbonCommand) {
        ribbonErrorMessage = nil

        if command.needsParameters {
            switch command {
            case .keepTopRows, .keepBottomRows, .removeTopRows, .removeBottomRows:
                activePopover = PopoverInfo(command: command, type: .rowCount)
            case .keepRowRange:
                activePopover = PopoverInfo(command: command, type: .rowRange)
            case .removeAlternateRows:
                activePopover = PopoverInfo(command: command, type: .alternateRows)
            case .replaceValue:
                activePopover = PopoverInfo(command: command, type: .replaceValue)
            case .replaceErrors:
                activePopover = PopoverInfo(command: command, type: .replaceErrors)
            case .chooseColumns:
                activePopover = PopoverInfo(command: command, type: .chooseColumns)
            case .changeTypeUsingLocale:
                activePopover = PopoverInfo(command: command, type: .changeTypeUsingLocale)
            case .pivot:
                activePopover = PopoverInfo(command: command, type: .pivot)
            case .splitByDelimiter:
                activePopover = PopoverInfo(command: command, type: .splitByDelimiter)
            case .splitByNumberOfChars:
                activePopover = PopoverInfo(command: command, type: .splitByNumberOfChars)
            case .splitByPositions:
                activePopover = PopoverInfo(command: command, type: .splitByPositions)
            case .extractFirstChars, .extractLastChars, .addExtractFirstChars, .addExtractLastChars:
                activePopover = PopoverInfo(command: command, type: .charCount)
            case .extractBeforeDelimiter, .extractAfterDelimiter, .addExtractBeforeDelimiter, .addExtractAfterDelimiter:
                activePopover = PopoverInfo(command: command, type: .singleDelimiter)
            case .extractBetweenDelimiters, .addExtractBetweenDelimiters:
                activePopover = PopoverInfo(command: command, type: .betweenDelimiters)
            case .addCustomColumn:
                activeSheet = .customColumn
            case .groupByCount:
                activeSheet = .groupBy
            case .filterEquals:
                if let name = selectedColumns.first { openFilterPopover(for: name) }
            default:
                break
            }
        } else {
            if let cmd = command.stepCommand(context: ribbonContext) {
                executeCommand(cmd)
            }
        }
    }

    private func openFilterPopover(for columnName: String) {
        guard let table = state.preview, let column = table.columns.firstIndex(where: { $0.name == columnName }),
              table.structured[column] == nil, table.nested[column] == nil else { return }
        selectedColumns = [columnName]
        var counts: [StoredValue: Int] = [:]
        var values: [StoredValue] = []
        for row in 0..<table.rowCount where table.error(row: row, column: column) == nil {
            let value = table.value(row: row, column: column)
            if counts[value] == nil { values.append(value) }
            counts[value, default: 0] += 1
        }
        let dateOnly = table.columns[column].sourceType == .date
        let options = values.compactMap { value -> QueryFilterValue? in
            guard let literal = MLiteral(value, dateOnly: dateOnly), let count = counts[value] else { return nil }
            let label = switch value {
            case .blank: "(null)"
            case .string(""): biN("(chuỗi rỗng)", "(empty string)")
            default: NavigatorFormat.cell(value)
            }
            return QueryFilterValue(label: label, literal: literal, count: count)
        }
        activePopover = PopoverInfo(command: .filterEquals, type: .filterEquals(options))
    }

    @discardableResult
    private func executeCommand(_ command: StepCommand, confirmInsert: Bool = false) -> StepCommandOutcome {
        let outcome = state.perform(command, confirmInsert: confirmInsert)
        switch outcome {
        case .applied:
            ribbonErrorMessage = nil
        case .needsInsertConfirmation:
            pendingInsertConfirmation = command
        case .needsNavigationConfirmation:
            break
        case .rejected(let reason):
            ribbonErrorMessage = reason
        }
        return outcome
    }

    private func handleRibbonAction(_ action: PQAction) {
        switch action {
        case .closeAndApply: onApply(true)
        case .apply: onApply(false)
        case .close: handleCloseAttempt()
        case .merge: activeSheet = .merge
        case .append: activeSheet = .append
        case .dependencies: activeSheet = .dependencies
        case .advancedEditor: isAdvancedEditorPresented = true
        case .refreshPreview: handleRefreshSource()
        }
    }

    /// "Làm mới nguồn": đọc lại tệp nguồn của truy vấn đang chọn; không đọc được thì hiện lý do ở dải lỗi, dữ liệu đã lưu giữ nguyên.
    private func handleRefreshSource() {
        guard let id = state.selectedQueryID else { return }
        Task { @MainActor in ribbonErrorMessage = await state.refreshSource(of: id) }
    }

    private func handleCloseAttempt() {
        guard !state.isApplying else { return }
        if state.hasPendingChanges || state.hasUnappliedQueries {
            showUnappliedChangesDialog = true
        } else {
            onClose()
        }
    }
}

/// 1280 × 800 pt khi xuất ảnh; ngược lại lấp đầy khung được cấp.
private struct FixedImageFrame: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.frame(width: 1280, height: 800) } else { content.frame(maxWidth: .infinity, maxHeight: .infinity) }
    }
}
