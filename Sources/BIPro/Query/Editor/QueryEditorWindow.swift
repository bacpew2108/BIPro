import AppKit
import SwiftUI
import ColumnStore
import Connectors
import MEngine
import UniformTypeIdentifiers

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
    /// Yêu cầu mở hộp lọc mới nhất; hộp dựng xong muộn của yêu cầu cũ bị bỏ.
    @State private var filterRequest: UUID? = nil
    @State private var activeFilterRows: FilterRowsDialogModel? = nil
    @State private var activeSheet: ActiveSheet? = nil
    @State private var activeExpandColumn: String? = nil
    @State private var isAdvancedEditorPresented: Bool = false
    @State private var showGoToColumn: Bool = false
    @State private var scrollToColumnRequest: ColumnScrollRequest? = nil
    @State private var renameColumnRequest: ColumnScrollRequest? = nil
    @State private var pendingInsertConfirmation: StepCommand? = nil
    /// Hộp đang chờ người dùng đồng ý "Insert Step" (V-11).
    @State private var pendingDialog: PendingDialog? = nil
    /// Cột đang chờ người dùng quyết có đọc lại nguồn để sửa bước lọc đã lưu không.
    @State private var pendingSourceFilter: String? = nil
    @State private var isEditingFormula = false
    /// Lệnh đang chờ bản xem trước; chỉ giữ một lệnh.
    @State private var queuedCommand: QueryRibbonCommand? = nil
    /// Hộp đang mở đã được đồng ý chèn bước, nên OK không hỏi lại.
    @State private var dialogInsertConfirmed = false
    @State private var pendingNavigationConfirmation: StepCommand? = nil
    @State private var showUnappliedChangesDialog: Bool = false
    @State private var ribbonErrorMessage: String? = nil
    /// Phase K1-04: chỉ số bước đang sửa qua bánh răng (nil khi đang thêm bước mới).
    @State private var editingStepIndex: Int? = nil

    private enum ActiveSheet: Identifiable {
        case merge
        case mergeAsNew
        case append
        case appendAsNew
        case groupBy
        case customColumn
        case dependencies
        case queryProperties(UUID)
        case conditionalColumn(editingIndex: Int?, initial: StepCommand?)
        case createFunction(UUID)
        case invokeFunction(editingIndex: Int?, initial: StepCommand?)
        case columnFromExamples(selectionOnly: Bool)
        case editMerge(index: Int, command: StepCommand)
        case editAppend(index: Int, command: StepCommand)
        case mergeColumns(keepSourceColumns: Bool)
        case splitByDelimiter
        case affix(isSuffix: Bool, isAddColumn: Bool)
        case indexCustom
        case numericOperand(kind: NumericDialogKind, isAddColumn: Bool)
        case manageParameters(startWithNew: Bool)
        case dataSourceSettings
        case recentSources
        case combineFiles
        case diagnosticOptions
        case enterData
        case newSource(NavigatorState)
        case runScript(MScriptLanguage)

        var id: String {
            switch self {
            case .merge: return "merge"
            case .mergeAsNew: return "mergeAsNew"
            case .append: return "append"
            case .appendAsNew: return "appendAsNew"
            case .groupBy: return "groupBy"
            case .customColumn: return "customColumn"
            case .dependencies: return "dependencies"
            case .queryProperties(let qid): return "queryProperties-\(qid.uuidString)"
            case .conditionalColumn(let idx, _): return "conditional-\(idx ?? -1)"
            case .createFunction(let qid): return "createFunction-\(qid.uuidString)"
            case .invokeFunction(let idx, _): return "invokeFunction-\(idx ?? -1)"
            case .columnFromExamples(let sel): return "fromExamples-\(sel)"
            case .editMerge(let idx, _): return "editMerge-\(idx)"
            case .editAppend(let idx, _): return "editAppend-\(idx)"
            case .mergeColumns(let keep): return "mergeColumns-\(keep)"
            case .splitByDelimiter: return "splitByDelimiter"
            case .affix(let isSuffix, let isAdd): return "affix-\(isSuffix)-\(isAdd)"
            case .indexCustom: return "indexCustom"
            case .numericOperand(let kind, let isAdd): return "numeric-\(kind.title.en)-\(isAdd)"
            case .manageParameters(let isNew): return "manageParameters-\(isNew)"
            case .dataSourceSettings: return "dataSourceSettings"
            case .recentSources: return "recentSources"
            case .combineFiles: return "combineFiles"
            case .diagnosticOptions: return "diagnosticOptions"
            case .enterData: return "enterData"
            case .newSource: return "newSource"
            case .runScript(let lang): return "runScript-\(lang.rawValue)"
            }
        }
    }

    private struct PopoverInfo: Identifiable {
        let id = UUID()
        let command: QueryRibbonCommand
        let type: PopoverCommandType
        var initialReplaceOld: String? = nil
    }

    private struct PendingDialog {
        let open: () -> Void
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
                    hasBinaryColumn: state.preview?.columns.contains(where: { $0.sourceType == .binary }) ?? false,
                    isRecordingDiagnostics: state.isRecordingDiagnostics,
                    hasSelectedStep: state.selectedStepIndex != nil,
                    scrollable: scrollable,
                    isEditingFormula: isEditingFormula,
                    onCommand: handleRibbonCommand,
                    onAction: handleRibbonAction
                )
                .onChange(of: options.alwaysAllow) { _, newValue in
                    _ = state.setAllowsParameterization(newValue)
                }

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
                        },
                        onOpenProperties: { qid in
                            activeSheet = .queryProperties(qid)
                        },
                        onCreateFunction: { qid in
                            activeSheet = .createFunction(qid)
                        }
                    )
                    .hairline(.trailing)

                    // Center Column: Formula Bar + Grid + Column Profile
                    VStack(spacing: 0) {
                        if options.formulaBar {
                            FormulaBarView(state: state, scrollable: scrollable, onEditingChange: { isEditingFormula = $0 })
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
                            renameColumnRequest: renameColumnRequest,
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
                            },
                            onOpenQueryProperties: {
                                if let qid = state.selectedQueryID {
                                    activeSheet = .queryProperties(qid)
                                }
                            },
                            onEditStep: { index, command in
                                openGearEditor(forStepAt: index, command: command)
                            },
                            onFocusFormulaBar: {
                                options.formulaBar = true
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
                    parameterNames: state.parameters.map(\.name),
                    alwaysAllowParameters: options.alwaysAllow,
                    onCommit: { cmd in
                        activePopover = nil
                        _ = commitDialogCommand(cmd)
                    },
                    onCancel: {
                        editingStepIndex = nil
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
                        present { openFilterRowsDialog(for: col, initialOperator: firstOp, secondOperator: secondOp) }
                    },
                    onCommit: { cmd in
                        activeColumnFilter = nil
                        handle(state.applyColumnFilter(cmd, from: colFilter), of: cmd)
                    },
                    onCancel: {
                        activeColumnFilter = nil
                    },
                    onClearFilter: {
                        activeColumnFilter = nil
                        if let reason = state.clearColumnFilter(colFilter) { ribbonErrorMessage = reason }
                    },
                    onRun: { cmd in
                        activeColumnFilter = nil
                        executeCommand(cmd)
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
                        _ = commitDialogCommand(cmd)
                    },
                    onCancel: {
                        editingStepIndex = nil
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

                insertStepDialog(onInsert: {
                    pendingInsertConfirmation = nil
                    executeCommand(pending, confirmInsert: true)
                }, onCancel: { pendingInsertConfirmation = nil })
            }

            if let column = pendingSourceFilter {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()

                savedFilterDialog(column: column)
            }

            if let dialog = pendingDialog {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()

                insertStepDialog(onInsert: {
                    pendingDialog = nil
                    dialogInsertConfirmed = true
                    dialog.open()
                }, onCancel: { pendingDialog = nil })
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
                        let outcome = commitDialogCommand(cmd)
                        if case .applied = outcome { activeSheet = nil }
                        if case .needsInsertConfirmation = outcome { activeSheet = nil }
                        return outcome
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
            case .mergeAsNew:
                MergeDialog(
                    state: state,
                    asNewQuery: true,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        guard case .merge(let other, let lKeys, let rKeys, let kind, let newCol, let fuzzy) = cmd,
                              let leftID = state.selectedQueryID,
                              let rightID = state.queries.first(where: { $0.name == other })?.id else {
                            return .rejected(biN("Không tìm thấy truy vấn cần gộp.", "Query to merge was not found."))
                        }
                        switch state.mergeAsNew(leftQuery: leftID, rightQuery: rightID, leftKeys: lKeys, rightKeys: rKeys, kind: kind, newColumn: newCol, fuzzy: fuzzy) {
                        case .success:
                            activeSheet = nil
                            return .applied
                        case .failure(.rejected(let msg)):
                            return .rejected(msg)
                        case .failure(.hasDependents(let deps)):
                            return .rejected(deps.joined(separator: ", "))
                        }
                    },
                    onCancel: { activeSheet = nil }
                )
            case .editMerge(let idx, let initialCmd):
                MergeDialog(
                    state: state,
                    initialCommand: initialCmd,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        if let err = state.replaceStep(at: idx, with: cmd) { return .rejected(err) }
                        editingStepIndex = nil
                        activeSheet = nil
                        return .applied
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
            case .append:
                AppendDialog(
                    state: state,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        let outcome = commitDialogCommand(cmd)
                        if case .applied = outcome { activeSheet = nil }
                        if case .needsInsertConfirmation = outcome { activeSheet = nil }
                        return outcome
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
            case .appendAsNew:
                AppendDialog(
                    state: state,
                    asNewQuery: true,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        guard case .append(let others) = cmd, let primaryID = state.selectedQueryID else {
                            return .rejected(biN("Cần chọn ít nhất hai truy vấn.", "Select at least two queries."))
                        }
                        var ids: [UUID] = [primaryID]
                        for name in others {
                            if let q = state.queries.first(where: { $0.name == name }) {
                                ids.append(q.id)
                            }
                        }
                        switch state.appendAsNew(queries: ids) {
                        case .success:
                            activeSheet = nil
                            return .applied
                        case .failure(.rejected(let msg)):
                            return .rejected(msg)
                        case .failure(.hasDependents(let deps)):
                            return .rejected(deps.joined(separator: ", "))
                        }
                    },
                    onCancel: { activeSheet = nil }
                )
            case .editAppend(let idx, let initialCmd):
                AppendDialog(
                    state: state,
                    initialCommand: initialCmd,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        if let err = state.replaceStep(at: idx, with: cmd) { return .rejected(err) }
                        editingStepIndex = nil
                        activeSheet = nil
                        return .applied
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
            case .groupBy:
                GroupByDialog(
                    state: state,
                    initialSelectedColumns: selectedColumns,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        let outcome = commitDialogCommand(cmd)
                        if case .applied = outcome { activeSheet = nil }
                        if case .needsInsertConfirmation = outcome { activeSheet = nil }
                        return outcome
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
            case .customColumn:
                CustomColumnDialog(
                    state: state,
                    scrollable: scrollable,
                    onCommit: { cmd in
                        let outcome = commitDialogCommand(cmd)
                        if case .applied = outcome { activeSheet = nil }
                        if case .needsInsertConfirmation = outcome { activeSheet = nil }
                        return outcome
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
            case .dependencies:
                QueryDependenciesView(
                    state: state,
                    scrollable: scrollable,
                    onClose: { activeSheet = nil }
                )
            case .queryProperties(let qid):
                if let query = state.queries.first(where: { $0.id == qid }) {
                    QueryPropertiesDialog(
                        query: query,
                        isFunctionQuery: state.functionParameterNames(of: qid) != nil,
                        onCommit: { newName, props in
                            if newName != query.name, let err = state.renameQuery(qid, to: newName, existingTableNames: existingTableNames) {
                                return err
                            }
                            switch state.setQueryProperties(props, for: qid) {
                            case .success:
                                activeSheet = nil
                                return nil
                            case .failure(.rejected(let msg)):
                                return msg
                            case .failure(.hasDependents(let deps)):
                                return deps.joined(separator: ", ")
                            }
                        },
                        onCancel: { activeSheet = nil }
                    )
                    .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
                }
            case .conditionalColumn(let editIdx, let initialCmd):
                let model = initialCmd.flatMap {
                    ConditionalColumnDialogModel(from: $0, availableColumns: ribbonContext.allColumns, columnTypes: ribbonContext.columnTypes)
                } ?? ConditionalColumnDialogModel(availableColumns: ribbonContext.allColumns, columnTypes: ribbonContext.columnTypes)
                ConditionalColumnDialog(
                    model: model,
                    isEditing: editIdx != nil,
                    onCommit: { cmd in
                        if let editIdx {
                            if let err = state.replaceStep(at: editIdx, with: cmd) { ribbonErrorMessage = err }
                        } else {
                            _ = executeCommand(cmd, confirmInsert: dialogInsertConfirmed)
                        }
                        editingStepIndex = nil
                        activeSheet = nil
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .createFunction(let qid):
                if let query = state.queries.first(where: { $0.id == qid }) {
                    let otherNames = state.queries.filter { $0.id != qid }.map(\.name) + state.parameterNames.sorted()
                    CreateFunctionDialog(
                        sourceQueryName: query.name,
                        candidateSourceQueries: otherNames,
                        suggestedName: "fx\(query.name)",
                        onCommit: { fnName, params in
                            switch state.createFunction(from: qid, name: fnName, parameters: params) {
                            case .success:
                                activeSheet = nil
                                return nil
                            case .failure(.rejected(let msg)):
                                return msg
                            case .failure(.hasDependents(let deps)):
                                return deps.joined(separator: ", ")
                            }
                        },
                        onCancel: { activeSheet = nil }
                    )
                    .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
                }
            case .invokeFunction(let editIdx, let initialCmd):
                let fnOptions: [InvokeFunctionDialogModel.FunctionOption] = state.queries.compactMap { q in
                    guard let params = state.functionParameterNames(of: q.id) else { return nil }
                    return InvokeFunctionDialogModel.FunctionOption(name: q.name, parameters: params)
                }
                let otherQueries = state.queries.filter { $0.id != state.selectedQueryID && state.functionParameterNames(of: $0.id) == nil }.map(\.name)
                    + state.parameterNames.sorted()
                let model = initialCmd.flatMap {
                    InvokeFunctionDialogModel(from: $0, availableFunctions: fnOptions, availableColumns: ribbonContext.allColumns, availableQueries: otherQueries)
                } ?? InvokeFunctionDialogModel(availableFunctions: fnOptions, availableColumns: ribbonContext.allColumns, availableQueries: otherQueries)
                InvokeFunctionDialog(
                    model: model,
                    onCommit: { cmd in
                        if let editIdx {
                            if let err = state.replaceStep(at: editIdx, with: cmd) { ribbonErrorMessage = err }
                        } else if case .invokeFunction(let name, let fn, let args) = cmd {
                            let outcome = state.invokeFunction(name: name, function: fn, arguments: args, confirmInsert: dialogInsertConfirmed)
                            handle(outcome, of: cmd)
                        }
                        editingStepIndex = nil
                        activeSheet = nil
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .columnFromExamples(let selectionOnly):
                ColumnFromExamplesDialog(
                    state: state,
                    sourceColumns: selectionOnly ? selectedColumns : ribbonContext.allColumns,
                    fromSelectionOnly: selectionOnly,
                    onCommit: { cmd in
                        _ = executeCommand(cmd, confirmInsert: dialogInsertConfirmed)
                        activeSheet = nil
                    },
                    onCancel: { activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .mergeColumns(let keepSource):
                let orderedCols = selectedColumns
                MergeColumnsDialog(
                    model: MergeColumnsDialogModel(
                        columns: orderedCols,
                        allColumns: ribbonContext.allColumns,
                        columnTypes: ribbonContext.columnTypes,
                        columnSourceTypes: ribbonContext.columnSourceTypes,
                        keepSourceColumns: keepSource
                    ),
                    onCommit: { cmd in
                        _ = commitDialogCommand(cmd)
                        activeSheet = nil
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .splitByDelimiter:
                let col = selectedColumns.first ?? ""
                let sampleInfo: ([String?], Bool) = {
                    guard let table = state.preview, let idx = table.index(ofColumn: col) else { return ([], false) }
                    let hasErrors = !(table.errorMask[idx]?.isEmpty ?? true)
                    let limit = min(table.rowCount, 50)
                    let vals: [String?] = (0..<limit).map { row in
                        if case .string(let s) = table.value(row: row, column: idx) { return s }
                        return nil
                    }
                    return (vals, hasErrors)
                }()
                SplitByDelimiterDialog(
                    model: SplitByDelimiterDialogModel(
                        column: col,
                        allColumns: ribbonContext.allColumns,
                        sampleValues: sampleInfo.0,
                        sampleHasErrors: sampleInfo.1
                    ),
                    onCommit: { cmd in
                        _ = commitDialogCommand(cmd)
                        activeSheet = nil
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .affix(let isSuffix, let isAddColumn):
                AffixDialog(
                    model: AffixDialogModel(
                        column: selectedColumns.first ?? "",
                        allColumns: ribbonContext.allColumns,
                        isSuffix: isSuffix,
                        isAddColumn: isAddColumn,
                        parameterNames: state.parameters.map(\.name),
                        alwaysAllowParameters: options.alwaysAllow
                    ),
                    onCommit: { cmd in
                        _ = commitDialogCommand(cmd)
                        activeSheet = nil
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .indexCustom:
                IndexCustomDialog(
                    model: IndexCustomDialogModel(),
                    onCommit: { cmd in
                        _ = commitDialogCommand(cmd)
                        activeSheet = nil
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .numericOperand(let kind, let isAddColumn):
                let numericCols = ribbonContext.allColumns.filter { ribbonContext.allNumbers([$0]) }
                NumericOperandDialog(
                    model: NumericOperandDialogModel(
                        kind: kind,
                        column: selectedColumns.first ?? "",
                        columns: selectedColumns,
                        allColumns: ribbonContext.allColumns,
                        numericColumns: numericCols,
                        isAddColumn: isAddColumn,
                        parameterNames: state.parameters.map(\.name),
                        alwaysAllowParameters: options.alwaysAllow
                    ),
                    onCommit: { cmd in
                        _ = commitDialogCommand(cmd)
                        activeSheet = nil
                    },
                    onCancel: { editingStepIndex = nil; activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .manageParameters(let startWithNew):
                ManageParametersDialog(
                    state: state,
                    startWithNew: startWithNew,
                    onClose: { activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .dataSourceSettings:
                DataSourceSettingsDialog(
                    state: state,
                    onClose: { activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .recentSources:
                RecentSourcesDialog(
                    state: state,
                    onClose: { activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .combineFiles:
                let binaryCols = state.preview?.columns.filter { $0.sourceType == .binary }.map(\.name) ?? ["Content"]
                let fileNames: [String] = {
                    guard let tbl = state.preview, let nameCol = tbl.index(ofColumn: "Name") else { return [] }
                    return (0..<min(tbl.rowCount, 50)).compactMap { r in
                        if case .string(let s) = tbl.value(row: r, column: nameCol) { return s }
                        return nil
                    }
                }()
                CombineFilesDialog(
                    availableColumns: binaryCols,
                    sampleFileNames: fileNames,
                    onCommit: { opts in
                        guard let qid = state.selectedQueryID else { activeSheet = nil; return }
                        if case .failure(let err) = state.combineFiles(from: qid, options: opts) {
                            ribbonErrorMessage = err.localizedDescription
                        }
                        activeSheet = nil
                    },
                    onCancel: { activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .diagnosticOptions:
                DiagnosticOptionsDialog(
                    options: state.diagnosticsOptions,
                    onCommit: { opts in
                        _ = state.setDiagnosticsOptions(opts)
                        activeSheet = nil
                    },
                    onCancel: { activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .enterData:
                let taken = existingTableNames.union(state.queries.map(\.name)).union(state.parameterNames)
                EnterDataView(
                    table: EnterDataTable(name: EnterDataTable.defaultName(taken: taken)),
                    mode: .create,
                    scrollable: scrollable,
                    onCommit: { table in
                        let res = state.addEnteredData(name: table.name, columns: table.columns, rows: table.rows)
                        switch res {
                        case .success:
                            activeSheet = nil
                            return nil
                        case .failure(let err):
                            return err.localizedDescription
                        }
                    },
                    onCancel: { activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .newSource(let navState):
                GetDataFlowView(
                    state: navState,
                    existingTableNames: existingTableNames.union(state.queries.map(\.name)),
                    onLoad: { tables in
                        switch state.addQueries(from: tables) {
                        case .success:
                            activeSheet = nil
                            return nil
                        case .failure(let err):
                            return err.localizedDescription
                        }
                    },
                    onTransform: { tables in
                        if case .failure(let err) = state.addQueries(from: tables) {
                            ribbonErrorMessage = err.localizedDescription
                        }
                        activeSheet = nil
                    },
                    onClose: { activeSheet = nil },
                    scrollable: scrollable
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .runScript(let lang):
                RunScriptDialog(
                    language: lang,
                    onCommit: { script in
                        let cmd: StepCommand = lang == .python ? .runPythonScript(script: script) : .runRScript(script: script)
                        _ = executeCommand(cmd, confirmInsert: dialogInsertConfirmed)
                        activeSheet = nil
                    },
                    onCancel: { activeSheet = nil }
                )
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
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

                Menu {
                    Button {
                        state.setColumnProfileScope(.preview)
                    } label: {
                        HStack {
                            if state.columnProfileScope == .preview { Image(systemName: "checkmark") }
                            Text(bi("Phân tích cột dựa trên 1000 dòng đầu", "Column profiling based on top 1000 rows"))
                        }
                    }
                    Button {
                        state.setColumnProfileScope(.allRows)
                    } label: {
                        HStack {
                            if state.columnProfileScope == .allRows { Image(systemName: "checkmark") }
                            Text(bi("Phân tích cột dựa trên toàn bộ dữ liệu", "Column profiling based on entire data set"))
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        if state.isProfilingAllRows {
                            ProgressView().controlSize(.mini)
                        }
                        Text(state.columnProfileScope == .preview
                             ? bi("Phân tích cột dựa trên 1000 dòng đầu", "Column profiling based on top 1000 rows")
                             : bi("Phân tích cột dựa trên toàn bộ dữ liệu", "Column profiling based on entire data set"))
                            .font(DS.Typeface.labelSmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                            .lineLimit(1)
                    }
                }
                .menuStyle(.borderlessButton)
                .biHover()
                .fixedSize()
                .accessibilityIdentifier("bipro.pq.status.profileScope")

                if state.isRecordingDiagnostics {
                    HStack(spacing: 4) {
                        Circle().fill(DS.Palette.danger).frame(width: 6, height: 6)
                        Text(bi("Đang ghi chẩn đoán", "Recording diagnostics"))
                            .font(DS.Typeface.labelSmall)
                            .foregroundStyle(DS.Palette.danger)
                    }
                }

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

    private func insertStepDialog(onInsert: @escaping () -> Void, onCancel: @escaping () -> Void) -> some View {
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
                    "Are you sure you want to insert a step? Inserting an intermediate step may affect subsequent steps, which could cause your query to break."))
                .font(DS.Typeface.body)
                .foregroundStyle(DS.Palette.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)

            if state.insertingRereadsSource {
                Text(bi("Chèn vào giữa các bước đã lưu trong tệp sẽ đọc lại nguồn dữ liệu, và Close & Apply thay bảng đã lưu.",
                        "Inserting between the steps saved in the file reads the data source again, and Close & Apply replaces the saved table."))
                    .font(DS.Typeface.body)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()

                Button(bi("Huỷ", "Cancel")) {
                    onCancel()
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .axID(AXID.pqInsertStep("cancel"))

                Button(bi("Chèn", "Insert")) {
                    onInsert()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .axID(AXID.pqInsertStep("insert"))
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
            || pendingDialog != nil
            || pendingSourceFilter != nil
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
            openCommandDialog(command, initialReplaceOld: initialReplaceOld)
        case .sheet(let sheet):
            switch sheet {
            case .groupBy: present { activeSheet = .groupBy }
            case .customColumn: present { activeSheet = .customColumn }
            case .merge: present { activeSheet = .merge }
            case .append: present { activeSheet = .append }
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
            present { openFilterRowsDialog(for: column, initialOperator: op, secondOperator: secondOp) }
        case .renameColumn, .submenu:
            break
        }
    }

    /// Mở hộp nhập tham số của lệnh (Ribbon và menu lưới dùng chung).
    private func openCommandDialog(_ command: QueryRibbonCommand, initialReplaceOld: String? = nil) {
        let type: PopoverCommandType
        switch command {
        case .keepTopRows, .keepBottomRows, .removeTopRows, .removeBottomRows: type = .rowCount
        case .keepRowRange: type = .rowRange
        case .removeAlternateRows: type = .alternateRows
        case .replaceValue: type = .replaceValue
        case .replaceErrors: type = .replaceErrors
        case .chooseColumns: type = .chooseColumns
        case .changeTypeUsingLocale: type = .changeTypeUsingLocale
        case .pivot: type = .pivot
        case .splitByDelimiter: return present { activeSheet = .splitByDelimiter }
        case .splitByNumberOfChars: type = .splitByNumberOfChars
        case .splitByPositions: type = .splitByPositions
        case .extractFirstChars, .extractLastChars, .addExtractFirstChars, .addExtractLastChars: type = .charCount
        case .extractBeforeDelimiter, .extractAfterDelimiter, .addExtractBeforeDelimiter, .addExtractAfterDelimiter: type = .singleDelimiter
        case .extractBetweenDelimiters, .addExtractBetweenDelimiters: type = .betweenDelimiters
        case .addCustomColumn: return present { activeSheet = .customColumn }
        case .groupByCount: return present { activeSheet = .groupBy }
        case .mergeColumns: return present { activeSheet = .mergeColumns(keepSourceColumns: false) }
        case .addMergeColumns: return present { activeSheet = .mergeColumns(keepSourceColumns: true) }
        case .formatAddPrefix: return present { activeSheet = .affix(isSuffix: false, isAddColumn: false) }
        case .formatAddSuffix: return present { activeSheet = .affix(isSuffix: true, isAddColumn: false) }
        case .addFormatAddPrefix: return present { activeSheet = .affix(isSuffix: false, isAddColumn: true) }
        case .addFormatAddSuffix: return present { activeSheet = .affix(isSuffix: true, isAddColumn: true) }
        case .addIndexColumnCustom: return present { activeSheet = .indexCustom }
        default:
            if let numKind = command.dot2NumericDialogKind {
                return present { activeSheet = .numericOperand(kind: numKind, isAddColumn: command.isDot2AddColumn) }
            }
            return
        }
        present { activePopover = PopoverInfo(command: command, type: type, initialReplaceOld: initialReplaceOld) }
    }

    /// Ở bước giữa, Desktop hỏi "Insert Step" trước khi mở hộp của lệnh (V-11).
    private func present(_ open: @escaping () -> Void) {
        if state.isIntermediateStepSelected {
            pendingDialog = PendingDialog(open: open)
        } else {
            dialogInsertConfirmed = false
            open()
        }
    }

    private func reconcileColumnSelection() {
        columnSelection.reconcile(availableColumns: state.preview?.columns.map(\.name) ?? [])
    }

    private func handleRibbonCommand(_ command: QueryRibbonCommand) {
        textFocus.endEditing()
        ribbonErrorMessage = nil
        // Lệnh bấm khi bản xem trước đang tính thì chờ xong, để không dùng cột và kiểu của bước cũ. Người dùng đã đổi truy vấn,
        // đổi bước hay mở hộp khác trong lúc chờ thì bỏ lệnh.
        if state.isPreviewPending {
            guard queuedCommand == nil else { return }
            queuedCommand = command
            let query = state.selectedQueryID, step = state.selectedStepIndex
            Task { @MainActor in
                await state.previewSettled()
                queuedCommand = nil
                guard state.selectedQueryID == query, state.selectedStepIndex == step, !hasModalOverlay else { return }
                reconcileColumnSelection()
                guard command.isEnabled(context: ribbonContext) else { return }
                handleRibbonCommand(command)
            }
            return
        }

        if command.requiresDialog(context: ribbonContext) {
            if command == .filterEquals {
                if let name = selectedColumns.first { openFilterPopover(for: name) }
            } else {
                openCommandDialog(command)
            }
        } else {
            if let cmd = command.stepCommand(context: ribbonContext) {
                executeCommand(cmd)
            }
        }
    }

    private func openFilterPopover(for columnName: String) {
        if state.isPreviewPending {
            let query = state.selectedQueryID, step = state.selectedStepIndex
            Task { @MainActor in
                await state.previewSettled()
                guard state.selectedQueryID == query, state.selectedStepIndex == step, !hasModalOverlay else { return }
                openFilterPopover(for: columnName)
            }
            return
        }
        guard let table = state.preview, let colIdx = table.columns.firstIndex(where: { $0.name == columnName }),
              table.structured[colIdx] == nil, table.nested[colIdx] == nil else { return }
        columnSelection.selectSingle(columnName, availableColumns: table.columns.map(\.name))
        if state.savedFilterNeedsSource(for: columnName) {
            pendingSourceFilter = columnName
        } else {
            presentColumnFilter(columnName)
        }
    }

    /// Bước lọc đang chọn có thể phải đọc bước liền trước nên dựng hộp bất đồng bộ.
    private func presentColumnFilter(_ columnName: String, readingSource: Bool = false) {
        let request = UUID()
        filterRequest = request
        Task { @MainActor in
            let model = await state.columnFilter(for: columnName, readingSource: readingSource)
            guard filterRequest == request, !hasModalOverlay, let model else { return }
            if readingSource, model.rewrittenStep == nil {
                ribbonErrorMessage = bi("Không đọc được nguồn hoặc điều kiện của bước, nên bộ lọc sẽ thêm bước mới.",
                                        "Couldn't read the source or the step's condition, so the filter will add a new step.")
            }
            activeColumnFilter = model
        }
    }

    private func savedFilterDialog(column: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(bi("Sửa bước lọc đã lưu", "Edit the saved filter step"))
                .font(DS.Typeface.headlineMedium)
                .foregroundStyle(DS.Palette.label)

            Text(bi("BI Pro đang dùng bảng đã lưu trong tệp. Muốn sửa chính bước lọc này thì phải đọc lại nguồn dữ liệu, và Close & Apply sẽ thay bảng bằng dữ liệu mới đọc.",
                    "BI Pro is showing the table saved in the file. Editing this filter step reads the data source again, and Close & Apply replaces the table with what is read."))
                .font(DS.Typeface.body)
                .foregroundStyle(DS.Palette.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()

                Button(bi("Huỷ", "Cancel")) {
                    pendingSourceFilter = nil
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .axID(AXID.pqSavedFilter("cancel"))

                Button(bi("Thêm bước mới", "Add a new step")) {
                    pendingSourceFilter = nil
                    presentColumnFilter(column)
                }
                .buttonStyle(SecondaryButtonStyle())
                .axID(AXID.pqSavedFilter("append"))

                Button(bi("Đọc lại nguồn", "Read the source")) {
                    pendingSourceFilter = nil
                    presentColumnFilter(column, readingSource: true)
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .axID(AXID.pqSavedFilter("read"))
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(width: 440)
        .background(DS.Palette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.tile))
        .popoverElevation()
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
            initialMode: .basic,
            parameterNames: state.parameters.map(\.name),
            alwaysAllowParameters: options.alwaysAllow
        )
    }

    @discardableResult
    private func executeCommand(_ command: StepCommand, confirmInsert: Bool = false, confirmNavigation: Bool = false) -> StepCommandOutcome {
        let outcome = state.perform(command, confirmInsert: confirmInsert, confirmNavigation: confirmNavigation)
        handle(outcome, of: command)
        return outcome
    }

    private func handle(_ outcome: StepCommandOutcome, of command: StepCommand) {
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
    }

    @discardableResult
    private func commitDialogCommand(_ command: StepCommand) -> StepCommandOutcome {
        if let idx = editingStepIndex {
            editingStepIndex = nil
            if let reason = state.replaceStep(at: idx, with: command) {
                ribbonErrorMessage = reason
                return .rejected(reason)
            }
            ribbonErrorMessage = nil
            return .applied
        }
        return executeCommand(command, confirmInsert: dialogInsertConfirmed)
    }

    private func openGearEditor(forStepAt index: Int, command: StepCommand) {
        editingStepIndex = index
        switch command {
        case .conditionalColumn:
            activeSheet = .conditionalColumn(editingIndex: index, initial: command)
        case .invokeFunction:
            activeSheet = .invokeFunction(editingIndex: index, initial: command)
        case .merge:
            activeSheet = .editMerge(index: index, command: command)
        case .append:
            activeSheet = .editAppend(index: index, command: command)
        case .groupBy, .groupByCount:
            activeSheet = .groupBy
        case .addCustomColumn:
            activeSheet = .customColumn
        case .filterRows(let col, let clauses, _):
            openFilterRowsDialog(for: col, initialOperator: clauses.first?.op ?? .equals, secondOperator: clauses.dropFirst().first?.op)
        case .replaceValue:
            activePopover = PopoverInfo(command: .replaceValue, type: .replaceValue)
        case .replaceErrors:
            activePopover = PopoverInfo(command: .replaceErrors, type: .replaceErrors)
        case .splitByDelimiter:
            activePopover = PopoverInfo(command: .splitByDelimiter, type: .splitByDelimiter)
        case .splitByRepeatedLengths:
            activePopover = PopoverInfo(command: .splitByNumberOfChars, type: .splitByNumberOfChars)
        case .splitByPositions:
            activePopover = PopoverInfo(command: .splitByPositions, type: .splitByPositions)
        case .pivot:
            activePopover = PopoverInfo(command: .pivot, type: .pivot)
        case .keepTopRows:
            activePopover = PopoverInfo(command: .keepTopRows, type: .rowCount)
        case .keepBottomRows:
            activePopover = PopoverInfo(command: .keepBottomRows, type: .rowCount)
        case .keepRowRange:
            activePopover = PopoverInfo(command: .keepRowRange, type: .rowRange)
        case .removeTopRows:
            activePopover = PopoverInfo(command: .removeTopRows, type: .rowCount)
        case .removeBottomRows:
            activePopover = PopoverInfo(command: .removeBottomRows, type: .rowCount)
        case .removeAlternateRows:
            activePopover = PopoverInfo(command: .removeAlternateRows, type: .alternateRows)
        default:
            editingStepIndex = nil
            options.formulaBar = true
        }
    }

    private func handleRibbonAction(_ action: PQAction) {
        textFocus.endEditing()
        editingStepIndex = nil
        switch action {
        case .closeAndApply: onApply(true)
        case .apply: onApply(false)
        case .close: handleCloseAttempt()
        case .merge: present { activeSheet = .merge }
        case .mergeAsNew: activeSheet = .mergeAsNew
        case .append: present { activeSheet = .append }
        case .appendAsNew: activeSheet = .appendAsNew
        case .dependencies: activeSheet = .dependencies
        case .advancedEditor: isAdvancedEditorPresented = true
        case .refreshPreview: handleRefreshSource()
        case .goToColumn: showGoToColumn = true
        case .properties:
            if let qid = state.selectedQueryID { activeSheet = .queryProperties(qid) }
        case .deleteQuery:
            guard let qid = state.selectedQueryID else { return }
            switch state.deleteQuery(qid) {
            case .success: ribbonErrorMessage = nil
            case .failure(.rejected(let msg)): ribbonErrorMessage = msg
            case .failure(.hasDependents(let deps)):
                ribbonErrorMessage = biN("Không thể xoá vì đang được dùng bởi: \(deps.joined(separator: ", "))",
                                         "Can't delete because it is referenced by: \(deps.joined(separator: ", "))")
            }
        case .duplicateQuery:
            guard let qid = state.selectedQueryID else { return }
            if case .failure(.rejected(let msg)) = state.duplicateQuery(qid) { ribbonErrorMessage = msg }
        case .referenceQuery:
            guard let qid = state.selectedQueryID else { return }
            if case .failure(.rejected(let msg)) = state.referenceQuery(qid) { ribbonErrorMessage = msg }
        case .newBlankQuery:
            if case .failure(.rejected(let msg)) = state.newBlankQuery() { ribbonErrorMessage = msg }
        case .conditionalColumn:
            present { activeSheet = .conditionalColumn(editingIndex: nil, initial: nil) }
        case .invokeCustomFunction:
            present { activeSheet = .invokeFunction(editingIndex: nil, initial: nil) }
        case .columnFromExamplesAll:
            present { activeSheet = .columnFromExamples(selectionOnly: false) }
        case .columnFromExamplesSelection:
            present { activeSheet = .columnFromExamples(selectionOnly: true) }
        case .detectDataType:
            let cols = selectedColumns
            guard !cols.isEmpty else { return }
            Task { @MainActor in
                guard let changes = await state.detectedColumnTypes(columns: cols), !changes.isEmpty else { return }
                executeCommand(.detectType(changes))
            }
        case .renameSelectedColumn:
            guard selectedColumns.count == 1, let col = selectedColumns.first else { return }
            renameColumnRequest = ColumnScrollRequest(column: col)
        case .newSource:
            present { activeSheet = .newSource(NavigatorState()) }
        case .newFolderSource:
            if let path = GetDataFilePicker.pick(.folder) {
                if case .failure(let err) = state.addFolderQuery(url: URL(fileURLWithPath: path)) {
                    ribbonErrorMessage = err.localizedDescription
                }
            }
        case .recentSources:
            present { activeSheet = .recentSources }
        case .enterData:
            present { activeSheet = .enterData }
        case .dataSourceSettings:
            present { activeSheet = .dataSourceSettings }
        case .manageParameters:
            present { activeSheet = .manageParameters(startWithNew: false) }
        case .newParameter:
            present { activeSheet = .manageParameters(startWithNew: true) }
        case .exportResults:
            guard let qid = state.selectedQueryID, let query = state.selectedQuery else { return }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.commaSeparatedText]
            panel.nameFieldStringValue = "\(query.name).csv"
            if panel.runModal() == .OK, let dest = panel.url {
                Task { @MainActor in
                    do {
                        try await state.exportQueryResults(of: qid, to: dest)
                    } catch {
                        ribbonErrorMessage = error.localizedDescription
                    }
                }
            }
        case .combineFiles:
            present { activeSheet = .combineFiles }
        case .diagnoseStep:
            guard let stepIdx = state.selectedStepIndex else { return }
            Task { @MainActor in
                switch await state.diagnoseStep(at: stepIdx) {
                case .success(let row):
                    state.addDiagnosticsResultQuery(prefix: "Diagnostics_Step", rows: [row])
                case .failure(let err):
                    ribbonErrorMessage = err.localizedDescription
                }
            }
        case .startDiagnostics:
            if case .failure(let err) = state.startDiagnostics() {
                ribbonErrorMessage = err.localizedDescription
            }
        case .stopDiagnostics:
            let rows = state.stopDiagnostics()
            if rows.isEmpty {
                ribbonErrorMessage = bi("Không có sự kiện nào được ghi trong phiên chẩn đoán.", "No evaluations were recorded during the diagnostics session.")
            } else {
                state.addDiagnosticsResultQuery(prefix: "Diagnostics_Session", rows: rows)
            }
        case .diagnosticOptions:
            present { activeSheet = .diagnosticOptions }
        case .runRScript:
            present { activeSheet = .runScript(.r) }
        case .runPythonScript:
            present { activeSheet = .runScript(.python) }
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
