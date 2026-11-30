import AppKit
import SwiftUI
import ColumnStore
import MEngine

struct PreviewGridView: View {
    let state: QueryEditorState
    @Binding var columnSelection: ColumnSelectionModel
    var showColumnQuality: Bool = true
    var showColumnDistribution: Bool = true
    /// Ô "Monospaced" ở tab View: chữ đều nét cho mọi ô.
    var monospaced: Bool = false
    /// Ô "Show whitespace": bật thì giữ nguyên khoảng trắng và hiện xuống dòng bằng `⏎`; tắt thì gộp khoảng trắng. [SUY ĐOÁN]
    var showWhitespace: Bool = true
    var scrollable: Bool = true
    var hasMergeCandidates: Bool = false
    var scrollToColumnRequest: ColumnScrollRequest? = nil
    var renameColumnRequest: ColumnScrollRequest? = nil
    var onFilterColumn: ((String) -> Void)? = nil
    var onExpandColumn: ((String) -> Void)? = nil
    var onGridMenuAction: ((GridMenuAction) -> Void)? = nil
    /// `false` khi có hộp phủ lên lưới: cú nhấn trong hộp không được chọn cột phía sau.
    var acceptsHeaderPress: Bool = true
    /// Bấm tiêu đề cột (hoặc menu của nó), kèm các cột đang chọn sau cú bấm.
    var onGridInteract: (([String]) -> Void)? = nil
    /// Bấm ô dữ liệu hoặc nền lưới.
    var onCellInteract: (() -> Void)? = nil

    @State private var renamingColumn: String? = nil
    @State private var renameText: String = ""
    @State private var selectedCell: CellValuePreview.Coordinates? = nil
    @State private var copiedCellToast: Bool = false
    @State private var columnLayout = ColumnLayoutModel()
    @State private var resizeStartWidths: [String: CGFloat] = [:]
    @State private var dropTargetColumn: String? = nil

    private var previewTable: TableData? {
        state.preview
    }

    private var selectedColumns: [String] {
        columnSelection.selectedColumns
    }

    private var activeCellPreview: CellValuePreview? {
        guard let selectedCell, let table = previewTable else { return nil }
        return CellValuePreview.make(from: table, row: selectedCell.row, column: selectedCell.column)
    }

    var body: some View {
        VStack(spacing: 0) {
            gridContainer
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let cellPreview = activeCellPreview {
                cellValueDetailsPane(cellPreview)
                    .hairline(.top)
            }
        }
        .background(
            DS.Palette.canvas
                .onTapGesture {   // biHover-exempt: vùng nền lưới xem trước, bỏ tiêu điểm cột và ô
                    selectedCell = nil
                    onCellInteract?()
                }
        )
        .onChange(of: state.selectedQueryID) { _, _ in
            selectedCell = nil
        }
        .onChange(of: state.selectedStepIndex) { _, _ in
            selectedCell = nil
        }
        .onChange(of: renameColumnRequest) { _, req in
            guard let col = req?.column else { return }
            renameText = col
            renamingColumn = col
        }
    }

    // MARK: - Top Context Bar

    /// Cột mở rộng được: bảng lồng (Merge chưa mở) hoặc bản ghi/danh sách (JSON, T088): tra thẳng `TableData.nested`/`structured`.
    private func isNestedColumn(_ name: String) -> Bool {
        guard let table = previewTable, let index = table.index(ofColumn: name) else { return false }
        return table.nested[index] != nil || table.structured[index] != nil
    }

    /// Chữ của ô có cấu trúc (cột giữ chỗ ghi "Record"/"List"/"Table"); ô null trả `nil`.
    private func nestedLabel(_ table: TableData, row: Int, column: Int) -> String? {
        if table.nested[column] != nil { return bi("Bảng", "Table") }
        guard table.structured[column] != nil else { return nil }
        switch table.value(row: row, column: column) {
        case .string("Record"): return bi("Bản ghi", "Record")
        case .string("List"): return bi("Danh sách", "List")
        case .string("Table"): return bi("Bảng", "Table")
        case .blank: return nil
        case let other: return NavigatorFormat.cell(other)
        }
    }

    // MARK: - Main Grid Content

    @ViewBuilder
    private var gridContainer: some View {
        if let error = state.errorMessage {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(DS.Palette.danger)

                Text(error)
                    .font(DS.Typeface.bodyLarge)
                    .fontWeight(.semibold)
                    .foregroundStyle(DS.Palette.danger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                Text(bi("Chọn bước trước đó trong Các bước đã áp dụng hoặc sửa biểu thức",
                        "Select an earlier step in Applied Steps or edit the formula"))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)

                if scrollable && (state.canUndo || (state.selectedStepIndex ?? 0) > 0) {
                    HStack(spacing: 8) {
                        if state.canUndo {
                            Button(bi("Hoàn tác", "Undo")) {
                                state.undo()
                            }
                            .buttonStyle(PrimaryButtonStyle())
                            .accessibilityIdentifier("bipro.pq.error.undo")
                        }
                        if let idx = state.selectedStepIndex, idx > 0 {
                            Button(bi("Quay lại bước trước", "Go to previous step")) {
                                state.selectStep(idx - 1)
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            .accessibilityIdentifier("bipro.pq.error.prevStep")
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
            DS.Palette.canvas
                .onTapGesture {   // biHover-exempt: vùng nền lưới xem trước, bỏ tiêu điểm cột
                    onCellInteract?()
                }
        )
        } else if let table = previewTable {
            if scrollable {
                ScrollViewReader { proxy in
                    ScrollView([.horizontal, .vertical]) {
                        gridContent(table: table, rowLimit: table.rowCount)
                    }
                    // Không để bề rộng của 11+ cột (dựng lười) đẩy rộng cả cửa sổ: lưới cuộn trong phần được cấp.
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .clipped()
                    // Đổi truy vấn hoặc bước thì lưới về góc trên trái (như Desktop), không giữ vị trí cuộn của bảng khác.
                    .id("\(state.selectedQueryID?.uuidString ?? "")#\(state.selectedStepIndex ?? -1)")
                    .onChange(of: scrollToColumnRequest) { _, req in
                        guard let req else { return }
                        withAnimation(.easeInOut(duration: 0.2)) {
                            proxy.scrollTo("pq-col-\(req.column)", anchor: .center)
                        }
                    }
                }
            } else {
                gridContent(table: table, rowLimit: min(table.rowCount, 16))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
            }
        } else {
            VStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(bi("Đang tính xem trước…", "Computing preview…"))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.tertiaryLabel)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Grid Content

    /// Hàng dựng lười khi cuộn được (1000 dòng × nhiều cột dựng hết một lần làm đứng cửa sổ hơn 10 s). `ImageRenderer` không vẽ được
    /// `LazyVStack` nên ảnh PNG (không cuộn, 16 dòng) dùng `VStack`.
    @ViewBuilder
    private func gridContent(table: TableData, rowLimit: Int) -> some View {
        if scrollable {
            LazyVStack(alignment: .leading, spacing: 0) { gridRows(table: table, rowLimit: rowLimit) }
        } else {
            VStack(alignment: .leading, spacing: 0) { gridRows(table: table, rowLimit: rowLimit) }
        }
    }

    @ViewBuilder
    private func gridRows(table: TableData, rowLimit: Int) -> some View {
        let selectedSet = Set(selectedColumns)
        let profilesByColumn = Dictionary(state.profiles.map { ($0.columnName, $0) }, uniquingKeysWith: { first, _ in first })
        let gridContext = makeGridRibbonContext(for: table)
        let colNames = table.columns.map(\.name)
        let colWidths = columnLayout.widthsArray(for: colNames)
        Group {
            // Header Row
            HStack(spacing: 0) {
                // # Column header (K2-B03: nút góc bảng)
                cornerHeaderButton(context: gridContext)
                    .frame(width: 40, height: headerHeight)
                    .background(DS.Palette.chrome)
                    .hairline(.trailing)

                ForEach(0..<table.columns.count, id: \.self) { (colIdx: Int) in
                    let col = table.columns[colIdx]
                    let isSelected = selectedSet.contains(col.name)
                    let profile = profilesByColumn[col.name]
                    let colWidth = colWidths[colIdx]

                    columnHeader(name: col.name, type: col.data.type, source: col.sourceType, profile: profile, isSelected: isSelected)
                        .frame(width: colWidth, height: headerHeight)
                        .background(isSelected ? DS.Palette.selectionSoft : DS.Palette.chrome)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle().fill(DS.Palette.accent).frame(height: 2)
                            }
                        }
                        .overlay(alignment: .leading) {
                            if dropTargetColumn == col.name {
                                Rectangle().fill(DS.Palette.accent).frame(width: 3)
                            }
                        }
                        .overlay(alignment: .trailing) {
                            if scrollable {
                                columnResizeHandle(column: col.name, table: table)
                            }
                        }
                        .hairline(.trailing)
                        .contentShape(Rectangle())
                        .biHover(.fill(radius: 0))
                        // Chừa biểu tượng kiểu ở trái và nút mở rộng/mũi tên lọc ở phải: chúng là nút độc lập như Desktop.
                        .background {
                            if scrollable {   // ảnh chụp tĩnh không vẽ được view AppKit
                                ColumnHeaderPress(column: col.name, isEnabled: acceptsHeaderPress && renamingColumn != col.name) { modifiers in
                                    handleColumnTap(col.name, modifiers: modifiers)
                                }
                                .padding(.leading, 26)
                                .padding(.trailing, 30)
                            }
                        }
                        .modifier(ColumnHeaderDropModifier(
                            enabled: scrollable,
                            columnName: col.name,
                            onDropColumn: { dragged in
                                dropTargetColumn = nil
                                if let cmd = ColumnLayoutModel.reorderCommand(columns: colNames, moving: dragged, to: col.name) {
                                    onCellInteract?()
                                    dispatchGridMenuAction(.step(cmd))
                                }
                            },
                            onTargetChange: { targeted in
                                if targeted {
                                    dropTargetColumn = col.name
                                } else if dropTargetColumn == col.name {
                                    dropTargetColumn = nil
                                }
                            }
                        ))
                        .contextMenu {
                            GridMenuContentView(
                                items: GridContextMenuCatalog.headerMenu(clickedColumn: col.name, context: gridContext),
                                onSelect: { action in
                                    handleHeaderMenuAction(action, clickedColumn: col.name, table: table)
                                }
                            )
                        }
                        .id("pq-col-\(col.name)")
                }
            }
            .hairline(.bottom)

            // Data Rows
            ForEach(0..<rowLimit, id: \.self) { rowIdx in
                let isOdd = rowIdx % 2 == 1
                HStack(spacing: 0) {
                    // Row number
                    Text("\(rowIdx + 1)")
                        .font(DS.Typeface.mono)
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                        .frame(width: 40, height: 26)
                        .background(isOdd ? DS.Palette.chrome.opacity(0.3) : DS.Palette.canvas)
                        .hairline(.trailing)

                    // Columns
                    ForEach(0..<table.columns.count, id: \.self) { colIdx in
                        let col = table.columns[colIdx]
                        let val = table.value(row: rowIdx, column: colIdx)
                        let error = table.error(row: rowIdx, column: colIdx)
                        let isSelected = selectedSet.contains(col.name)
                        let isCellSelected = selectedCell == CellValuePreview.Coordinates(row: rowIdx, column: colIdx)
                        let isNumeric = isNumericType(col.data.type)
                        let nestedText = error == nil ? nestedLabel(table, row: rowIdx, column: colIdx) : nil
                        let label = nestedText ?? (error == nil ? NavigatorFormat.sourceCell(val, col.sourceType) : nil)

                        dataCell(
                            value: val,
                            error: error,
                            isNumeric: isNumeric,
                            isColumnSelected: isSelected,
                            isCellSelected: isCellSelected,
                            isOdd: isOdd,
                            nestedText: label,
                            isStructuredLink: nestedText != nil,
                            rowIndex: rowIdx,
                            columnIndex: colIdx,
                            onSelectCell: {
                                onCellInteract?()
                                selectedCell = CellValuePreview.Coordinates(row: rowIdx, column: colIdx)
                            },
                            onDrillDownLink: {
                                onCellInteract?()
                                selectedCell = nil
                                dispatchGridMenuAction(.step(.drillDown(column: col.name, row: rowIdx)))
                            }
                        )
                        .frame(width: colWidths[colIdx], height: 26)
                        .hairline(.trailing)
                        .contextMenu {
                            GridMenuContentView(
                                items: GridContextMenuCatalog.cellMenu(
                                    column: col.name,
                                    row: rowIdx,
                                    value: val,
                                    hasError: error != nil,
                                    daxType: col.data.type,
                                    sourceType: col.sourceType
                                ),
                                onSelect: { action in
                                    onCellInteract?()
                                    columnSelection.selectSingle(col.name, availableColumns: table.columns.map(\.name))
                                    dispatchGridMenuAction(action)
                                }
                            )
                        }
                    }
                }
                .hairline(.bottom)
            }
        }
    }

    private var headerHeight: CGFloat {
        if showColumnQuality && showColumnDistribution {
            return 56
        } else if showColumnQuality || showColumnDistribution {
            return 44
        } else {
            return 28
        }
    }

    // MARK: - Column Header View

    private func columnHeader(name: String, type: DAXType, source: MSourceType?, profile: ColumnProfile?, isSelected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            // Top: Type badge, Name (draggable), Filter / Expand button (khớp TableResultColumnDropMenuHandler Desktop)
            HStack(spacing: 4) {
                columnTypeMenuButton(name: name, type: type, source: source, isSelected: isSelected)

                Group {
                    if renamingColumn == name {
                        TextField("", text: $renameText, onCommit: {
                            commitRename(oldName: name)
                        })
                        .textFieldStyle(.plain)
                        .font(DS.Typeface.label)
                        .frame(maxWidth: .infinity)
                    } else {
                        HStack(spacing: 0) {
                            Text(name)
                                .font(DS.Typeface.label)
                                .bold()
                                .foregroundStyle(isSelected ? DS.Palette.accent : DS.Palette.label)
                                .lineLimit(1)
                                // Chọn cột qua trợ năng. Hành động có tên giữ vai trò chữ; hành động mặc định biến chữ thành nút.
                                .accessibilityAction(named: Text(bi("Chọn cột", "Select column"))) { handleColumnTap(name, modifiers: []) }
                                .onTapGesture(count: 2) {   // biHover-exempt: bấm đúp tên cột nằm trong tiêu đề đã có hover
                                    renamingColumn = name
                                    renameText = name
                                }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                        .modifier(ColumnTitleDragModifier(enabled: scrollable, columnName: name))
                    }
                }

                if isNestedColumn(name) {
                    Button {
                        onExpandColumn?(name)
                    } label: {
                        Image(systemName: "arrow.left.and.right.square")
                            .font(.system(size: 11))
                            .foregroundStyle(DS.Palette.accent)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).biHover(.fill(radius: 3))
                    .help(bi("Mở rộng cột", "Expand column"))
                    .accessibilityLabel(bi("Mở rộng cột \(name)", "Expand column \(name)"))
                } else {
                    Button {
                        onFilterColumn?(name)
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).biHover(.fill(radius: 3))
                    .help(bi("Sắp xếp và lọc cột", "Sort and filter column"))
                    .accessibilityLabel(bi("Lọc cột \(name)", "Filter column \(name)"))
                    .axID(AXID.pqColumnFilterButton(name))
                }
            }

            // Quality bar
            if showColumnQuality, let profile {
                let total = QueryEditorFormat.countLine(profile)
                qualityBar(profile: profile, total: total)

                HStack(spacing: 0) {
                    Text(QueryEditorFormat.percent(profile.valid, of: total))
                        .foregroundStyle(DS.Palette.success)
                    Spacer()
                    Text(QueryEditorFormat.percent(profile.error, of: total))
                        .foregroundStyle(profile.error > 0 ? DS.Palette.danger : DS.Palette.tertiaryLabel)
                    Spacer()
                    Text(QueryEditorFormat.percent(profile.empty, of: total))
                        .foregroundStyle(profile.empty > 0 ? DS.Palette.warning : DS.Palette.tertiaryLabel)
                }
                .font(.system(size: 8, weight: .medium, design: .monospaced))
            }

            // Distribution summary
            if showColumnDistribution, let profile {
                HStack(spacing: 3) {
                    miniHistogram(distribution: profile.distribution)
                    Text(bi("\(profile.distinct) giá trị khác nhau", "\(profile.distinct) distinct"))
                        .font(.system(size: 8))
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                        .lineLimit(1)
                }
            }
        }
        .padding(.leading, 5)
        .padding(.trailing, 8)
        .padding(.vertical, 3)
    }

    /// Biểu tượng kiểu như Power BI; cột có kiểu Power Query riêng (Time, Duration, Binary) giữ nhãn chữ.
    @ViewBuilder
    private func typeIcon(type: DAXType, source: MSourceType?) -> some View {
        switch source {
        case .time, .duration, .binary, .dateTimeZone:
            Text(QueryEditorFormat.typeBadge(type, source: source)).font(DS.Typeface.labelSmall)
        default:
            switch QueryEditorFormat.typeGlyph(type) {
            case .text(let text): Text(text).font(.system(size: 10, weight: .medium, design: .rounded))
            case .symbol(let name): Image(systemName: name).font(.system(size: 10))
            }
        }
    }

    @ViewBuilder
    private func cornerHeaderButton(context: QueryRibbonContext) -> some View {
        if scrollable {
            Menu {
                GridMenuContentView(
                    items: GridContextMenuCatalog.tableCornerMenu(context: context, hasMergeCandidates: hasMergeCandidates),
                    onSelect: { action in
                        onCellInteract?()
                        dispatchGridMenuAction(action)
                    }
                )
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: "tablecells")
                        .font(.system(size: 9))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7, weight: .semibold))
                }
                .foregroundStyle(DS.Palette.secondaryLabel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .menuStyle(.button)
            .buttonStyle(.plain).biHover(.fill(radius: 0))
            .menuIndicator(.hidden)
            .help(bi("Tuỳ chọn bảng", "Table options"))
            .accessibilityLabel(bi("Tuỳ chọn bảng", "Table options"))
            .axID(AXID.pqGridCorner)
        } else {
            Text("#")
                .font(DS.Typeface.mono)
                .foregroundStyle(DS.Palette.tertiaryLabel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func columnTypeMenuButton(name: String, type: DAXType, source: MSourceType?, isSelected: Bool) -> some View {
        let icon = typeIcon(type: type, source: source)
            .foregroundStyle(isSelected ? DS.Palette.accent : DS.Palette.secondaryLabel)
            .frame(minWidth: 18, minHeight: 16)
        if scrollable {
            Menu {
                GridMenuContentView(
                    items: GridContextMenuCatalog.typeIconMenu(for: name),
                    onSelect: { action in
                        let available = previewTable?.columns.map(\.name) ?? []
                        columnSelection.selectSingle(name, availableColumns: available)
                        onGridInteract?(columnSelection.selectedColumns)
                        dispatchGridMenuAction(action)
                    }
                )
            } label: {
                icon
            }
            .menuStyle(.button)
            .buttonStyle(.plain).biHover(.fill(radius: 3))
            .menuIndicator(.hidden)
            .help(bi("Đổi kiểu dữ liệu (\(QueryEditorFormat.typeBadge(type, source: source)))",
                     "Change data type (\(QueryEditorFormat.typeBadge(type, source: source)))"))
            .accessibilityLabel(bi("Kiểu dữ liệu cột \(name)", "Data type for column \(name)"))
            .axID(AXID.pqColumnTypeMenu(name))
        } else {
            icon
        }
    }

    private func makeGridRibbonContext(for table: TableData) -> QueryRibbonContext {
        var types: [String: DAXType] = [:]
        var sources: [String: MSourceType] = [:]
        for c in table.columns {
            types[c.name] = c.data.type
            if let src = c.sourceType { sources[c.name] = src }
        }
        var ctx = QueryRibbonContext(
            selectedColumns: selectedColumns,
            columnTypes: types,
            allColumns: table.columns.map(\.name)
        )
        ctx.dateColumns = Set(table.columns.filter { $0.sourceType == .date }.map(\.name))
        ctx.columnSourceTypes = sources
        return ctx
    }

    private func handleHeaderMenuAction(_ action: GridMenuAction, clickedColumn: String, table: TableData) {
        columnSelection.prepareForContextMenu(on: clickedColumn, availableColumns: table.columns.map(\.name))
        onGridInteract?(columnSelection.selectedColumns)
        dispatchGridMenuAction(action)
    }

    private func dispatchGridMenuAction(_ action: GridMenuAction) {
        if case .renameColumn(let col) = action {
            renamingColumn = col
            renameText = col
            return
        }
        onGridMenuAction?(action)
    }

    private func displayed(_ text: String) -> String {
        if showWhitespace { return text.replacingOccurrences(of: "\n", with: "⏎") }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func qualityBar(profile: ColumnProfile, total: Int) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let validW = total > 0 ? w * CGFloat(profile.valid) / CGFloat(total) : 0
            let errorW = total > 0 ? w * CGFloat(profile.error) / CGFloat(total) : 0
            let emptyW = total > 0 ? w * CGFloat(profile.empty) / CGFloat(total) : w

            HStack(spacing: 0) {
                if validW > 0 {
                    Rectangle().fill(DS.Palette.success).frame(width: validW)
                }
                if errorW > 0 {
                    Rectangle().fill(DS.Palette.danger).frame(width: errorW)
                }
                if emptyW > 0 {
                    Rectangle().fill(Color.gray.opacity(0.3)).frame(width: emptyW)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 3)
    }

    private func miniHistogram(distribution: [ProfileBucket]) -> some View {
        let maxCount = distribution.map(\.count).max() ?? 1
        return HStack(alignment: .bottom, spacing: 1) {
            ForEach(distribution.prefix(5).indices, id: \.self) { i in
                let fraction = maxCount > 0 ? CGFloat(distribution[i].count) / CGFloat(maxCount) : 0
                RoundedRectangle(cornerRadius: 0.5)
                    .fill(DS.Palette.accent.opacity(0.7))
                    .frame(width: 2, height: max(2, 8 * fraction))
            }
        }
        .frame(height: 8)
    }

    // MARK: - Data Cell

    @ViewBuilder
    private func dataCell(
        value: StoredValue,
        error: String?,
        isNumeric: Bool,
        isColumnSelected: Bool,
        isCellSelected: Bool,
        isOdd: Bool,
        nestedText: String? = nil,
        isStructuredLink: Bool = false,
        rowIndex: Int,
        columnIndex: Int,
        onSelectCell: @escaping () -> Void,
        onDrillDownLink: @escaping () -> Void
    ) -> some View {
        let bg: Color = {
            if error != nil {
                return DS.Palette.danger.opacity(isCellSelected ? 0.2 : 0.12)
            } else if isCellSelected {
                return DS.Palette.selectionSoft.opacity(0.65)
            } else if isColumnSelected {
                return DS.Palette.selectionSoft.opacity(0.4)
            } else if isOdd {
                return DS.Palette.chrome.opacity(0.3)
            } else {
                return DS.Palette.canvas
            }
        }()

        let cellBody = HStack(spacing: 0) {
            if error != nil {
                Text(bi("Lỗi", "Error"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(DS.Palette.danger))
                Spacer(minLength: 0)
            } else if isStructuredLink, let nestedText {
                // Khớp Power BI Desktop (GridResultEventHandler): bấm chữ liên kết để Drill Down, bấm khoảng trống ô để xem trước ở khung đáy.
                Button(action: onDrillDownLink) {
                    Text(nestedText)
                        .font(DS.Typeface.bodySmall)
                        .italic()
                        .underline()
                        .foregroundStyle(DS.Palette.accent)
                        .padding(.horizontal, 2)
                }
                .buttonStyle(.plain).biHover(.fill(radius: 2))
                .help(bi("Bấm để đi sâu (Drill Down); bấm vùng trống ô để xem trước",
                         "Click to Drill Down; click cell whitespace to preview"))
                .accessibilityIdentifier("bipro.pq.cell.link.\(rowIndex).\(columnIndex)")

                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {   // biHover-exempt: khoảng trống ô cấu trúc, bấm để xem trước nội dung ô
                        onSelectCell()
                    }
                    .accessibilityIdentifier("bipro.pq.cell.\(rowIndex).\(columnIndex)")
            } else if let nestedText {
                Text(nestedText)
                    .font(DS.Typeface.bodySmall)
                    .italic()
                    .foregroundStyle(DS.Palette.accent)
                Spacer(minLength: 0)
            } else if case .blank = value {
                Text("null")
                    .font(DS.Typeface.bodySmall)
                    .italic()
                    .foregroundStyle(DS.Palette.tertiaryLabel)
                Spacer(minLength: 0)
            } else {
                let text = displayed(NavigatorFormat.cell(value))
                if isNumeric {
                    Spacer(minLength: 0)
                    Text(text)
                        .font(DS.Typeface.mono)
                        .foregroundStyle(DS.Palette.label)
                        .lineLimit(1)
                } else {
                    Text(text)
                        .font(monospaced ? DS.Typeface.mono : DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.label)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 6)
        // Phase J: nền (dòng lẻ, cột đang chọn, ô đang chọn, lỗi) phủ cả ô, không chỉ cao bằng chữ.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(bg)
        .overlay {
            if isCellSelected {
                Rectangle()
                    .strokeBorder(error != nil ? DS.Palette.danger : DS.Palette.accent, lineWidth: 1.5)
            }
        }

        if isStructuredLink {
            cellBody
        } else {
            cellBody
                .contentShape(Rectangle())
                .onTapGesture {   // biHover-exempt: ô dữ liệu, bấm để chọn và xem giá trị đầy đủ ở khung đáy
                    onSelectCell()
                }
                .accessibilityIdentifier("bipro.pq.cell.\(rowIndex).\(columnIndex)")
        }
    }

    // MARK: - Cell Value Details Pane (QueryResultDetailsPaneControl)

    private func cellValueDetailsPane(_ item: CellValuePreview) -> some View {
        let isError: Bool = {
            if case .error = item.content { return true }
            return false
        }()

        return VStack(alignment: .leading, spacing: 0) {
            // Header bar
            HStack(spacing: 8) {
                if isError {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(DS.Palette.danger)
                }

                Text(bi("Dòng \(item.coordinates.row + 1) · \(item.columnName)",
                        "Row \(item.coordinates.row + 1) · \(item.columnName)"))
                    .font(DS.Typeface.labelSmall)
                    .fontWeight(.semibold)
                    .foregroundStyle(isError ? DS.Palette.danger : DS.Palette.label)
                    .lineLimit(1)

                Text(item.typeLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isError ? DS.Palette.danger : DS.Palette.secondaryLabel)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(isError ? DS.Palette.danger.opacity(0.14) : DS.Palette.separator.opacity(0.35)))

                Spacer()

                if item.canDrillDown {
                    Button {
                        let col = item.columnName
                        let row = item.coordinates.row
                        selectedCell = nil
                        dispatchGridMenuAction(.step(.drillDown(column: col, row: row)))
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.down.right.square")
                                .font(.system(size: 10))
                            Text(bi("Đi sâu", "Drill Down"))
                                .font(DS.Typeface.labelSmall)
                        }
                        .foregroundStyle(DS.Palette.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain).biHover(.fill(radius: 3))
                    .accessibilityIdentifier("bipro.pq.cellpane.drilldown")
                }

                Button {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    pb.setString(item.copyText, forType: .string)
                    copiedCellToast = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        copiedCellToast = false
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: copiedCellToast ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10))
                        Text(copiedCellToast ? bi("Đã chép", "Copied") : bi("Chép", "Copy"))
                            .font(DS.Typeface.labelSmall)
                    }
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain).biHover(.fill(radius: 3))
                .accessibilityIdentifier("bipro.pq.cellpane.copy")

                Button {
                    selectedCell = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain).biHover(.fill(radius: 3))
                .help(bi("Đóng khung xem giá trị ô", "Close cell value preview"))
                .accessibilityIdentifier("bipro.pq.cellpane.close")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(isError ? DS.Palette.danger.opacity(0.1) : DS.Palette.chrome)
            .hairline(.bottom)

            // Scrollable value body
            ScrollView([.vertical, .horizontal]) {
                cellValueBody(item.content)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 48, maxHeight: 136)
            .background(isError ? DS.Palette.danger.opacity(0.05) : DS.Palette.canvas)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bipro.pq.cellpane")
    }

    @ViewBuilder
    private func cellValueBody(_ content: CellValuePreview.Content) -> some View {
        switch content {
        case .scalar(let text, let isNull):
            Text(text)
                .font(monospaced ? DS.Typeface.mono : DS.Typeface.bodySmall)
                .italic(isNull)
                .foregroundStyle(isNull ? DS.Palette.tertiaryLabel : DS.Palette.label)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("bipro.pq.cellpane.value")

        case .error(let message):
            Text(message)
                .font(DS.Typeface.mono)
                .foregroundStyle(DS.Palette.danger)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("bipro.pq.cellpane.value")

        case .record(let fields, let totalCount):
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(fields.enumerated()), id: \.offset) { _, field in
                    HStack(alignment: .top, spacing: 10) {
                        Text(field.name)
                            .font(DS.Typeface.labelSmall)
                            .fontWeight(.semibold)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                            .frame(minWidth: 110, alignment: .leading)
                        Text(field.value)
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.label)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 1)
                }
                if totalCount > fields.count {
                    Text(bi("… và \(totalCount - fields.count) trường khác", "… and \(totalCount - fields.count) more fields"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                }
            }
            .accessibilityIdentifier("bipro.pq.cellpane.value")

        case .list(let items, let totalCount):
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, entry in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(idx + 1)")
                            .font(DS.Typeface.mono)
                            .foregroundStyle(DS.Palette.tertiaryLabel)
                            .frame(minWidth: 24, alignment: .trailing)
                        Text(entry)
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.label)
                            .textSelection(.enabled)
                    }
                }
                if totalCount > items.count {
                    Text(bi("… và \(totalCount - items.count) mục khác", "… and \(totalCount - items.count) more items"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                }
            }
            .accessibilityIdentifier("bipro.pq.cellpane.value")

        case .table(let columns, let rows, let totalRowCount):
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(Array(columns.enumerated()), id: \.offset) { _, name in
                        Text(name)
                            .font(DS.Typeface.labelSmall)
                            .fontWeight(.semibold)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                            .lineLimit(1)
                            .frame(width: 110, alignment: .leading)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(DS.Palette.chrome)
                            .hairline(.trailing)
                    }
                }
                .hairline(.bottom)

                ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                    HStack(spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            Text(cell)
                                .font(DS.Typeface.bodySmall)
                                .foregroundStyle(DS.Palette.label)
                                .lineLimit(1)
                                .frame(width: 110, alignment: .leading)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(rIdx % 2 == 1 ? DS.Palette.chrome.opacity(0.3) : DS.Palette.canvas)
                                .hairline(.trailing)
                        }
                    }
                    .hairline(.bottom)
                }

                if totalRowCount > rows.count {
                    Text(bi("Hiển thị \(rows.count) / \(totalRowCount) dòng", "Showing \(rows.count) of \(totalRowCount) rows"))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                        .padding(.top, 4)
                }
            }
            .accessibilityIdentifier("bipro.pq.cellpane.value")

        case .binary(let byteCount, let preview):
            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Dữ liệu nhị phân (\(byteCount) byte)", "Binary data (\(byteCount) bytes)"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                if !preview.isEmpty {
                    Text(preview)
                        .font(DS.Typeface.mono)
                        .foregroundStyle(DS.Palette.label)
                        .textSelection(.enabled)
                        .lineLimit(4)
                }
            }
            .accessibilityIdentifier("bipro.pq.cellpane.value")
        }
    }

    // MARK: - Actions

    private func handleColumnTap(_ columnName: String, modifiers: NSEvent.ModifierFlags) {
        selectedCell = nil
        let available = previewTable?.columns.map(\.name) ?? []
        if modifiers.contains(.shift) {
            columnSelection.selectRange(to: columnName, availableColumns: available)
        } else if modifiers.contains(.command) {
            columnSelection.toggle(columnName, availableColumns: available)
        } else {
            columnSelection.selectSingle(columnName, availableColumns: available)
        }
        onGridInteract?(columnSelection.selectedColumns)
    }

    private func commitRename(oldName: String) {
        // Ô chữ ghi thêm lần nữa sau khi nhả bàn phím.
        guard renamingColumn == oldName else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && trimmed != oldName {
            state.perform(.renameColumns([ColumnRename(old: oldName, new: trimmed)]))
        }
        renamingColumn = nil
    }

    private func columnResizeHandle(column: String, table: TableData) -> some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: 5)
            .offset(x: 2)
            .contentShape(Rectangle())
            .onHover { hovering in
                if hovering {
                    NSCursor.resizeLeftRight.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onTapGesture(count: 2) {   // biHover-exempt: mép kéo đổi rộng cột dùng con trỏ resizeLeftRight
                columnLayout.autoFit(column: column, in: table)
            }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let start = resizeStartWidths[column] ?? columnLayout.width(for: column)
                        if resizeStartWidths[column] == nil {
                            resizeStartWidths[column] = start
                        }
                        columnLayout.resize(column: column, startWidth: start, delta: value.translation.width)
                    }
                    .onEnded { _ in
                        resizeStartWidths[column] = nil
                    }
            )
    }

    private func isNumericType(_ type: DAXType) -> Bool {
        switch type {
        case .integer, .double, .currency: return true
        default: return false
        }
    }
}

private struct ColumnTitleDragModifier: ViewModifier {
    let enabled: Bool
    let columnName: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.draggable(columnName)
        } else {
            content
        }
    }
}

private struct ColumnHeaderDropModifier: ViewModifier {
    let enabled: Bool
    let columnName: String
    let onDropColumn: (String) -> Void
    let onTargetChange: (Bool) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content
                .dropDestination(for: String.self) { items, _ in
                    guard let dragged = items.first, dragged != columnName else { return false }
                    onDropColumn(dragged)
                    return true
                } isTargeted: { targeted in
                    onTargetChange(targeted)
                }
        } else {
            content
        }
    }
}

/// Vẽ cây `GridMenuItem` thành mục SwiftUI `Button` / `Menu` cho `.contextMenu` và `Menu`.
struct GridMenuContentView: View {
    let items: [GridMenuItem]
    let onSelect: (GridMenuAction) -> Void

    var body: some View {
        ForEach(items) { item in
            if item.separatorBefore { Divider() }
            switch item.action {
            case .submenu(let children):
                if item.isEnabled && !children.isEmpty {
                    Menu(item.title.localized) {
                        ForEach(children) { child in
                            if child.separatorBefore { Divider() }
                            Button(child.title.localized) {
                                onSelect(child.action)
                            }
                            .disabled(!child.isEnabled)
                        }
                    }
                } else {
                    Button(item.title.localized) {}
                        .disabled(true)
                }
            default:
                Button(item.title.localized) {
                    onSelect(item.action)
                }
                .disabled(!item.isEnabled)
            }
        }
    }
}
