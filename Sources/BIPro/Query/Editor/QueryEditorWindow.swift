import AppKit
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
    @State private var columnSelection: ColumnSelectionModel
    @State private var focusModel = QueryEditorFocusModel()
    @State private var textFocus: QueryEditorTextFocus

    private var selectedColumns: [String] { columnSelection.selectedColumns }

    // View toggles
    @State private var options = PQViewOptions()
    @State private var queriesCollapsed: Bool = false

    // Popover / Sheet / Modal states
    @State private var activePopover: PopoverInfo? = nil
    @State private var activeColumnFilter: ColumnFilterModel? = nil
    @State private var activeFilterRows: FilterRowsDialogModel? = nil
    @State private var activeSheet: ActiveSheet? = nil
    @State private var activeExpandColumn: String? = nil
    @State private var isAdvancedEditorPresented: Bool = false
    @State private var showGoToColumn: Bool = false
    @State private var scrollToColumnRequest: ColumnScrollRequest? = nil
    @State private var pendingInsertConfirmation: StepCommand? = nil
    @State private var pendingNavigationConfirmation: StepCommand? = nil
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
        var initialReplaceOld: String? = nil
    }

    public init(
        state: QueryEditorState,
        existingTableNames: Set<String>,
        onApply: @escaping (_ closeAfterApplying: Bool) -> Void,
        onClose: @escaping () -> Void,
        scrollable: Bool = true,
        initialTab: QueryRibbonTab = .home,
        initialSelectedColumns: [String] = [],
        textFocus: QueryEditorTextFocus = QueryEditorTextFocus()
    ) {
        self.state = state
        self.existingTableNames = existingTableNames
        self.onApply = onApply
        self.onClose = onClose
        self.scrollable = scrollable
        self._activeTab = State(initialValue: initialTab)
        self._columnSelection = State(initialValue: ColumnSelectionModel(selectedColumns: initialSelectedColumns))
        self._textFocus = State(initialValue: textFocus)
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
                        collapsed: $queriesCollapsed,
                        onInteract: {
                            textFocus.endEditing()
                            focusModel.focusQueriesPane()
                        }
                    )
                    .hairline(.trailing)

                    // Center Column: Formula Bar + Grid + Column Profile
                    VStack(spacing: 0) {
                        if options.formulaBar {
                            FormulaBarView(state: state, scrollable: scrollable)
                        }

                        PreviewGridView(
                            state: state,
                            columnSelection: $columnSelection,
                            showColumnQuality: options.columnQuality,
                            showColumnDistribution: options.columnDistribution,
                            monospaced: options.monospaced,
                            showWhitespace: options.showWhitespace,
                            scrollable: scrollable,
                            hasMergeCandidates: !state.mergeCandidates.isEmpty,
                            scrollToColumnRequest: scrollToColumnRequest,
                            onFilterColumn: { col in
                                textFocus.endEditing()
                                openFilterPopover(for: col)
                            },
                            onExpandColumn: { col in
                                textFocus.endEditing()
                                // Cột danh sách: mở thành dòng mới ngay (Desktop: "Expand to New Rows"); bảng/bản ghi: hộp chọn cột.
                                if state.expandableKind(of: col) == .list {
                                    executeCommand(.expandList(column: col))
                                } else {
                                    activeExpandColumn = col
                                }
                            },
                            onGridMenuAction: handleGridMenuAction,
                            acceptsHeaderPress: !hasModalOverlay,
                            onGridInteract: {
                                textFocus.endEditing()
                                focusModel.focusColumns($0, in: state)
                            },
                            onCellInteract: {
                                textFocus.endEditing()
                                focusModel.focusCells()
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
                            onClose: { options.querySettings = false },
                            onInteract: {
                                textFocus.endEditing()
                                focusModel.focusStepsPane()
                            }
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
                    columnSourceTypes: ribbonContext.columnSourceTypes,
                    allColumns: ribbonContext.allColumns,
                    initialReplaceOld: popover.initialReplaceOld,
                    onCommit: { cmd in
                        activePopover = nil
                        executeCommand(cmd)
                    },
                    onCancel: {
                        activePopover = nil
                    }
                )
            }

            if let colFilter = activeColumnFilter {
                Color.black.opacity(0.2)
                    .ignoresSafeArea()
                    .onTapGesture {   // biHover-exempt: nền mờ, bấm để đóng hộp
                        activeColumnFilter = nil
                    }

                ColumnFilterPopover(
                    model: colFilter,
                    scrollable: scrollable,
                    onSort: { descending in
                        let col = colFilter.columnName
                        activeColumnFilter = nil
                        executeCommand(.sortRows([SortKey(column: col, descending: descending)]))
                    },
                    onClearStep: {
                        activeColumnFilter = nil
                        if let idx = state.selectedStepIndex, let reason = state.deleteStep(at: idx) {
                            ribbonErrorMessage = reason
                        }
                    },
                    onRemoveEmpty: {
                        let col = colFilter.columnName
                        activeColumnFilter = nil
                        executeCommand(.removeEmpty(column: col))
                    },
                    onOpenFilterRows: { firstOp, secondOp in
                        let col = colFilter.columnName
                        activeColumnFilter = nil
                        openFilterRowsDialog(for: col, initialOperator: firstOp, secondOperator: secondOp)
                    },
                    onCommit: { cmd in
                        activeColumnFilter = nil
                        executeCommand(cmd)
                    },
                    onCancel: {
                        activeColumnFilter = nil
                    }
                )
            }

            if let filterRows = activeFilterRows {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture {   // biHover-exempt: nền mờ, bấm để đóng hộp
                        activeFilterRows = nil
                    }

                FilterRowsDialog(
                    model: filterRows,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        activeFilterRows = nil
                        executeCommand(cmd)
                    },
                    onCancel: {
                        activeFilterRows = nil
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

            if let pendingNav = pendingNavigationConfirmation {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()

                navigationStepDialog(command: pendingNav)
            }

            if showUnappliedChangesDialog {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()

                unappliedChangesDialog
            }

            if showGoToColumn {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture {   // biHover-exempt: nền mờ, bấm để đóng hộp
                        showGoToColumn = false
                    }

                GoToColumnDialog(
                    columns: ribbonContext.allColumns,
                    initialSelection: selectedColumns.first,
                    scrollable: scrollable,
                    onCommit: { col in
                        showGoToColumn = false
                        columnSelection.selectSingle(col, availableColumns: ribbonContext.allColumns)
                        focusModel.focusColumns([col], in: state)
                        scrollToColumnRequest = ColumnScrollRequest(column: col)
                    },
                    onCancel: {
                        showGoToColumn = false
                    }
                )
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
        .background {
            if scrollable {
                QueryEditorShortcutMonitor(
                    textFocus: textFocus,
                    hasModalOverlay: hasModalOverlay,
                    canUndo: state.canUndo,
                    canRedo: state.canRedo,
                    hasSelectedColumns: !selectedColumns.isEmpty,
                    isGridFocused: focusModel.isGridFocused,
                    canDeleteColumns: focusModel.canDeleteColumns(selectedColumns, in: state),
                    onMouseDown: { focusModel.focusOther() },
                    onAction: handleShortcutAction
                )
                .frame(width: 0, height: 0)
            }
        }
        .onAppear {
            reconcileColumnSelection()
        }
        .onChange(of: state.selectedQueryID) { _, _ in
            reconcileColumnSelection()
        }
        .onChange(of: state.selectedStepIndex) { _, _ in
            reconcileColumnSelection()
        }
        .onChange(of: state.preview?.columns.map(\.name)) { _, _ in
            reconcileColumnSelection()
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

    private func navigationStepDialog(command: StepCommand) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(DS.Palette.warning)

                Text(bi("Bước điều hướng", "Navigation Step"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
            }

            Text(bi("Bạn sắp tạo một bước điều hướng sẽ thay thế các bước tiếp theo. Bạn có muốn tiếp tục không?",
                    "You are about to create a navigation step that replaces the subsequent steps. Do you want to continue?"))
                .font(DS.Typeface.body)
                .foregroundStyle(DS.Palette.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()

                Button(bi("Huỷ", "Cancel")) {
                    pendingNavigationConfirmation = nil
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .axID(AXID.pqNavigation("cancel"))

                Button(bi("Tiếp tục", "Continue")) {
                    pendingNavigationConfirmation = nil
                    executeCommand(command, confirmNavigation: true)
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .axID(AXID.pqNavigation("continue"))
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
        var sourceTypes: [String: MSourceType] = [:]
        for c in cols {
            types[c.name] = c.data.type
            if let src = c.sourceType { sourceTypes[c.name] = src }
        }
        var context = QueryRibbonContext(
            selectedColumns: selectedColumns,
            columnTypes: types,
            allColumns: cols.map(\.name)
        )
        context.dateColumns = Set(cols.filter { $0.sourceType == .date }.map(\.name))
        context.columnSourceTypes = sourceTypes
        return context
    }

    private var singleSelectedColumnProfile: ColumnProfile? {
        guard selectedColumns.count == 1,
              let name = selectedColumns.first else { return nil }
        return state.profiles.first { $0.columnName == name }
    }

    private var hasModalOverlay: Bool {
        activePopover != nil
            || activeColumnFilter != nil
            || activeFilterRows != nil
            || activeSheet != nil
            || activeExpandColumn != nil
            || isAdvancedEditorPresented
            || showGoToColumn
            || pendingInsertConfirmation != nil
            || pendingNavigationConfirmation != nil
            || showUnappliedChangesDialog
    }

    private func handleShortcutAction(_ action: QueryEditorKeyAction) {
        switch action {
        case .undo:
            state.undo()
        case .redo:
            state.redo()
        case .deleteSelectedColumns:
            let cols = columnSelection.orderedSelected(in: ribbonContext.allColumns)
            guard !cols.isEmpty else { return }
            executeCommand(.removeColumns(cols))
        case .copySelectedColumns:
            let cols = columnSelection.orderedSelected(in: ribbonContext.allColumns)
            guard let table = state.preview, !cols.isEmpty else { return }
            copyToPasteboard(PreviewGridClipboard.tsv(table: table, columns: cols))
        case .consumeNoOp, .passThrough:
            break
        }
    }

    private func copyToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    private func handleGridMenuAction(_ action: GridMenuAction) {
        ribbonErrorMessage = nil
        switch action {
        case .step(let command):
            executeCommand(command)
        case .popover(let command, let initialReplaceOld):
            openCommandPopover(command, initialReplaceOld: initialReplaceOld)
        case .sheet(let sheet):
            switch sheet {
            case .groupBy: activeSheet = .groupBy
            case .customColumn: activeSheet = .customColumn
            case .merge: activeSheet = .merge
            case .append: activeSheet = .append
            }
        case .copyColumns(let columns):
            guard let table = state.preview else { return }
            copyToPasteboard(PreviewGridClipboard.tsv(table: table, columns: columns))
        case .copyCell(let row, let column):
            guard let table = state.preview, let colIdx = table.index(ofColumn: column) else { return }
            copyToPasteboard(PreviewGridClipboard.cellText(table: table, row: row, column: colIdx))
        case .copyTable:
            guard let table = state.preview else { return }
            copyToPasteboard(PreviewGridClipboard.tsvEntireTable(table))
        case .addQueryFromDrillDown(let column, let row):
            if let reason = state.addQueryFromDrillDown(column: column, row: row) {
                ribbonErrorMessage = reason
            }
        case .openFilterRows(let column, let op, let secondOp):
            openFilterRowsDialog(for: column, initialOperator: op, secondOperator: secondOp)
        case .renameColumn, .submenu:
            break
        }
    }

    private func openCommandPopover(_ command: QueryRibbonCommand, initialReplaceOld: String? = nil) {
        switch command {
        case .keepTopRows, .keepBottomRows, .removeTopRows, .removeBottomRows:
            activePopover = PopoverInfo(command: command, type: .rowCount)
        case .keepRowRange:
            activePopover = PopoverInfo(command: command, type: .rowRange)
        case .removeAlternateRows:
            activePopover = PopoverInfo(command: command, type: .alternateRows)
        case .replaceValue:
            activePopover = PopoverInfo(command: command, type: .replaceValue, initialReplaceOld: initialReplaceOld)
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
        default:
            break
        }
    }

    private func reconcileColumnSelection() {
        columnSelection.reconcile(availableColumns: state.preview?.columns.map(\.name) ?? [])
    }

    private func handleRibbonCommand(_ command: QueryRibbonCommand) {
        textFocus.endEditing()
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
        guard let table = state.preview, let colIdx = table.columns.firstIndex(where: { $0.name == columnName }),
              table.structured[colIdx] == nil, table.nested[colIdx] == nil else { return }
        columnSelection.selectSingle(columnName, availableColumns: table.columns.map(\.name))

        let (options, hasErrors) = ColumnFilterModel.previewOptions(from: table, columnIndex: colIdx)
        let currentStepExpr: String? = {
            guard let query = state.selectedQuery,
                  let idx = state.selectedStepIndex,
                  query.steps.indices.contains(idx) else { return nil }
            return query.steps[idx].expression
        }()
        let stepFlags = ColumnFilterModel.detectStepState(stepExpression: currentStepExpr, columnName: columnName)
        let canClear: Bool = {
            guard let idx = state.selectedStepIndex else { return false }
            return !StepEditabilityDisplay.isLocked(state.stepEditability(at: idx))
        }()

        let editorState = state
        activeColumnFilter = ColumnFilterModel(
            columnName: columnName,
            daxType: table.columns[colIdx].data.type,
            sourceType: table.columns[colIdx].sourceType,
            previewOptions: options,
            previewRowCount: table.rowCount,
            hasColumnErrors: hasErrors,
            hasActiveSort: stepFlags.hasSort,
            hasActiveFilter: stepFlags.hasFilter,
            canClearCurrentStep: canClear,
            loadMoreHandler: { col, limit in
                await editorState.distinctValues(column: col, limit: limit)
            }
        )
    }

    private func openFilterRowsDialog(for columnName: String, initialOperator: FilterOperator, secondOperator: FilterOperator? = nil) {
        guard let table = state.preview else { return }
        let metas: [FilterRowsColumnMeta] = table.columns.enumerated().map { idx, col in
            var seen = Set<String>()
            var suggestions: [String] = []
            let limit = min(table.rowCount, 100)
            for row in 0..<limit where table.error(row: row, column: idx) == nil {
                let val = table.value(row: row, column: idx)
                let text: String
                if case .blank = val {
                    text = "(null)"
                } else if let special = NavigatorFormat.sourceCell(val, col.sourceType) {
                    text = special
                } else if case .string(let s) = val {
                    text = s
                } else {
                    text = NavigatorFormat.cell(val)
                }
                if seen.insert(text).inserted {
                    suggestions.append(text)
                    if suggestions.count >= 30 { break }
                }
            }
            return FilterRowsColumnMeta(
                name: col.name,
                daxType: col.data.type,
                sourceType: col.sourceType,
                suggestions: suggestions
            )
        }
        activeFilterRows = FilterRowsDialogModel(
            primaryColumn: columnName,
            columns: metas,
            initialOperator: initialOperator,
            secondOperator: secondOperator,
            initialMode: .basic
        )
    }

    @discardableResult
    private func executeCommand(_ command: StepCommand, confirmInsert: Bool = false, confirmNavigation: Bool = false) -> StepCommandOutcome {
        let outcome = state.perform(command, confirmInsert: confirmInsert, confirmNavigation: confirmNavigation)
        switch outcome {
        case .applied:
            ribbonErrorMessage = nil
        case .needsInsertConfirmation:
            pendingInsertConfirmation = command
        case .needsNavigationConfirmation:
            pendingNavigationConfirmation = command
        case .rejected(let reason):
            ribbonErrorMessage = reason
        }
        return outcome
    }

    private func handleRibbonAction(_ action: PQAction) {
        textFocus.endEditing()
        switch action {
        case .closeAndApply: onApply(true)
        case .apply: onApply(false)
        case .close: handleCloseAttempt()
        case .merge: activeSheet = .merge
        case .append: activeSheet = .append
        case .dependencies: activeSheet = .dependencies
        case .advancedEditor: isAdvancedEditorPresented = true
        case .refreshPreview: handleRefreshSource()
        case .goToColumn: showGoToColumn = true
        }
    }

    /// "Làm mới nguồn": đọc lại tệp nguồn của truy vấn đang chọn; không đọc được thì hiện lý do ở dải lỗi, dữ liệu đã lưu giữ nguyên.
    private func handleRefreshSource() {
        guard let id = state.selectedQueryID else { return }
        Task { @MainActor in ribbonErrorMessage = await state.refreshSource(of: id) }
    }

    private func handleCloseAttempt() {
        guard !state.isApplying else { return }
        textFocus.endEditing()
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
