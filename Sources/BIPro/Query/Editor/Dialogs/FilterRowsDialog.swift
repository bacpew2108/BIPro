import ColumnStore
import MEngine
import SwiftUI

/// Hộp thoại Filter Rows (K2-B09): hỗ trợ Basic (1–2 điều kiện And/Or) và Advanced (cột + And/Or theo từng dòng).
/// Khớp quan sát W0 (`filter-basic-between.png`, `filter-advanced.png`, `filter-advanced-mixed.png`, `filter-date-after-dialog.png`).
struct FilterRowsDialog: View {
    @State private var model: FilterRowsDialogModel
    var scrollable: Bool = true
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    init(
        model: FilterRowsDialogModel,
        scrollable: Bool = true,
        onCommit: @escaping (StepCommand) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self._model = State(initialValue: model)
        self.scrollable = scrollable
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(bi("Lọc dòng", "Filter Rows"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            // Mode switcher: Basic / Advanced
            HStack(spacing: 16) {
                modeRadio(
                    title: bi("Cơ bản", "Basic"),
                    selected: model.mode == .basic,
                    enabled: model.canSwitchToBasic,
                    disabledReason: bi("Chế độ Cơ bản chỉ hỗ trợ tối đa 2 điều kiện trên cùng một cột",
                                       "Basic mode supports up to 2 clauses on the same column"),
                    axPart: "mode.basic"
                ) {
                    model.setMode(.basic)
                }

                modeRadio(
                    title: bi("Nâng cao", "Advanced"),
                    selected: model.mode == .advanced,
                    enabled: model.canSwitchToAdvanced,
                    disabledReason: bi("Chế độ Nâng cao không có ô số và đơn vị của “trong khoảng tới/trước”",
                                       "Advanced mode has no count and unit for “is in the next/previous”"),
                    axPart: "mode.advanced"
                ) {
                    model.setMode(.advanced)
                }

                Spacer()
            }

            // Body
            if model.mode == .basic {
                basicBody
            } else {
                advancedBody
            }

            // Inline validation strip (chỉ hiện khi có nhập sai định dạng, không báo lỗi ngay lúc ô còn trống ban đầu)
            if let error = visibleValidationError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(DS.Palette.danger)
                    Text(error)
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.danger)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.danger.opacity(0.08)))
            }

            // Footer
            HStack(spacing: 8) {
                Spacer()
                Button(bi("Huỷ", "Cancel")) {
                    onCancel()
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .axID(AXID.pqFilterRows("cancel"))

                let command = model.buildCommand()
                Button("OK") {
                    if let cmd = command {
                        onCommit(cmd)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(command == nil)
                .keyboardShortcut(.defaultAction)
                .axID(AXID.pqFilterRows("ok"))
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(width: model.mode == .basic ? 520 : 696)
        .background(DS.Palette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.tile))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.tile).strokeBorder(DS.Palette.separator))
        .popoverElevation()
    }

    private var visibleValidationError: String? {
        let hasAnyText = model.rows.contains { !$0.valueText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard hasAnyText else { return nil }
        return model.validationError
    }

    // MARK: - Basic Mode

    private var basicBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(bi("Giữ các dòng thoả điều kiện cho cột “\(model.primaryColumn)”",
                    "Keep rows where '\(model.primaryColumn)'"))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

            // Clause 1
            if let firstRow = model.rows.first {
                HStack(spacing: 8) {
                    operatorPicker(row: firstRow, allowNone: false)
                        .frame(width: 210)
                    valueInput(row: firstRow, axIndex: 0)
                }
            }

            // And / Or radio
            HStack(spacing: 16) {
                joinRadio(title: bi("Và", "And"), selected: model.basicJoin == .and, axPart: "basic.and") {
                    model.basicJoin = .and
                }
                joinRadio(title: bi("Hoặc", "Or"), selected: model.basicJoin == .or, axPart: "basic.or") {
                    model.basicJoin = .or
                }
                Spacer()
            }
            .padding(.vertical, 2)

            // Clause 2 (optional)
            if model.rows.count >= 2 {
                let secondRow = model.rows[1]
                HStack(spacing: 8) {
                    operatorPicker(row: secondRow, allowNone: true)
                        .frame(width: 210)
                    valueInput(row: secondRow, axIndex: 1)
                }
            }
        }
    }

    // MARK: - Advanced Mode

    private var advancedBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Table Header
            HStack(spacing: 8) {
                Text(bi("Và/Hoặc", "And/Or"))
                    .frame(width: 76, alignment: .leading)
                Text(bi("Cột", "Column"))
                    .frame(width: 136, alignment: .leading)
                Text(bi("Toán tử", "Operator"))
                    .frame(width: 208, alignment: .leading)
                Text(bi("Giá trị", "Value"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: 26, height: 1)
            }
            .font(DS.Typeface.labelSmall)
            .foregroundStyle(DS.Palette.secondaryLabel)

            // Rows
            Group {
                if scrollable {
                    ScrollView {
                        advancedRowsStack
                    }
                    .frame(maxHeight: 200)
                } else {
                    advancedRowsStack
                }
            }

            // Add Clause button
            Button {
                model.addClause()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .semibold))
                    Text(bi("Thêm điều kiện", "Add Clause"))
                        .font(DS.Typeface.bodySmall)
                }
                .foregroundStyle(DS.Palette.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.chrome))
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))
            }
            .buttonStyle(.plain).biHover()
            .axID(AXID.pqFilterRows("addClause"))
        }
    }

    private var advancedRowsStack: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(model.rows) { row in
                let idx = model.index(of: row.id) ?? 0
                HStack(spacing: 8) {
                    // And/Or (row 0 blank like Desktop)
                    if idx == 0 {
                        Text("")
                            .frame(width: 76, alignment: .leading)
                    } else {
                        joinPicker(row: row)
                            .frame(width: 76)
                    }

                    // Column picker
                    columnPicker(row: row)
                        .frame(width: 136)

                    // Operator picker
                    operatorPicker(row: row, allowNone: false)
                        .frame(width: 208)

                    // Value input
                    valueInput(row: row, axIndex: idx)

                    // Row actions menu (...)
                    rowActionMenu(row: row)
                        .frame(width: 26)
                }
            }
        }
    }

    // MARK: - Controls

    @ViewBuilder
    private func modeRadio(title: String, selected: Bool, enabled: Bool, disabledReason: String?, axPart: String, action: @escaping () -> Void) -> some View {
        let face = HStack(spacing: 6) {
            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                .font(.system(size: 13))
                .foregroundStyle(enabled ? (selected ? DS.Palette.accent : DS.Palette.secondaryLabel) : DS.Palette.tertiaryLabel)
            Text(title)
                .font(DS.Typeface.body)
                .foregroundStyle(enabled ? DS.Palette.label : DS.Palette.tertiaryLabel)
        }

        if enabled {
            Button(action: action) { face }
                .buttonStyle(.plain).biHover()
                .axID(AXID.pqFilterRows(axPart))
        } else {
            Button {} label: { face }
                .buttonStyle(.plain)   // biHover-exempt: nút vô hiệu, không hover
                .disabled(true)
                .help(disabledReason ?? "")
                .axID(AXID.pqFilterRows(axPart))
        }
    }

    private func joinRadio(title: String, selected: Bool, axPart: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 12))
                    .foregroundStyle(selected ? DS.Palette.accent : DS.Palette.secondaryLabel)
                Text(title)
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.label)
            }
        }
        .buttonStyle(.plain).biHover()
        .axID(AXID.pqFilterRows(axPart))
    }

    @ViewBuilder
    private func joinPicker(row: FilterClauseRow) -> some View {
        let currentJoin = model.row(id: row.id)?.join ?? row.join
        if scrollable {
            Picker("", selection: Binding(
                get: { model.row(id: row.id)?.join ?? row.join },
                set: { model.setJoin($0, for: row.id) }
            )) {
                Text(bi("Và", "And")).tag(FilterJoin.and)
                Text(bi("Hoặc", "Or")).tag(FilterJoin.or)
            }
            .labelsHidden()
        } else {
            staticDropdownBox(currentJoin == .and ? bi("Và", "And") : bi("Hoặc", "Or"))
        }
    }

    @ViewBuilder
    private func columnPicker(row: FilterClauseRow) -> some View {
        let current = model.row(id: row.id)?.column ?? row.column
        if scrollable {
            Picker("", selection: Binding(
                get: { model.row(id: row.id)?.column ?? row.column },
                set: { model.setColumn($0, for: row.id) }
            )) {
                ForEach(model.columns) { col in
                    Text(col.name).tag(col.name)
                }
            }
            .labelsHidden()
        } else {
            staticDropdownBox(current)
        }
    }

    @ViewBuilder
    private func operatorPicker(row: FilterClauseRow, allowNone: Bool) -> some View {
        let currentRow = model.row(id: row.id) ?? row
        let colName = currentRow.column
        let ops = model.rowOperators(for: colName)
        let currentOp = currentRow.op
        let currentLabel = currentOp.map { model.operatorTitle($0, for: colName).localized } ?? bi("(Không chọn)", "(None)")

        if scrollable {
            Picker("", selection: Binding(
                get: { model.row(id: row.id)?.op ?? row.op },
                set: { model.setOperator($0, for: row.id) }
            )) {
                if allowNone {
                    Text(bi("(Không chọn)", "(None)")).tag(Optional<FilterOperator>.none)
                }
                ForEach(ops, id: \.self) { op in
                    Text(model.operatorTitle(op, for: colName).localized).tag(Optional(op))
                }
            }
            .labelsHidden()
        } else {
            staticDropdownBox(currentLabel)
        }
    }

    /// Ô bên phải toán tử: số và đơn vị, ô chọn kỳ, trống (sớm nhất, muộn nhất) hay ô giá trị.
    @ViewBuilder
    private func valueInput(row: FilterClauseRow, axIndex: Int) -> some View {
        let currentRow = model.row(id: row.id) ?? row
        if currentRow.op?.takesCount == true {
            HStack(spacing: 8) {
                textInput(row: currentRow, axIndex: axIndex)
                unitPicker(row: currentRow, axIndex: axIndex)
                    .frame(width: 112)
            }
        } else if let unit = currentRow.op?.periodUnit {
            periodPicker(row: currentRow, unit: unit, axIndex: axIndex)
        } else if currentRow.op?.extreme != nil {
            Color.clear.frame(maxWidth: .infinity, minHeight: 26, maxHeight: 26)
        } else {
            textInput(row: currentRow, axIndex: axIndex)
        }
    }

    @ViewBuilder
    private func unitPicker(row: FilterClauseRow, axIndex: Int) -> some View {
        if scrollable {
            Picker("", selection: Binding(
                get: { model.row(id: row.id)?.unit ?? row.unit },
                set: { model.setUnit($0, for: row.id) }
            )) {
                ForEach(DateUnit.allCases, id: \.self) { unit in
                    Text(unit.pluralTitle.localized).tag(unit)
                }
            }
            .labelsHidden()
            .axID(AXID.pqFilterRows("unit.\(axIndex)"))
        } else {
            staticDropdownBox(row.unit.pluralTitle.localized)
        }
    }

    @ViewBuilder
    private func periodPicker(row: FilterClauseRow, unit: DateUnit, axIndex: Int) -> some View {
        if scrollable {
            Picker("", selection: Binding(
                get: { model.row(id: row.id)?.period ?? row.period },
                set: { model.setPeriod($0, for: row.id) }
            )) {
                ForEach(DatePeriod.choices(for: unit), id: \.self) { period in
                    Text(period.title(for: unit).localized).tag(period)
                }
            }
            .labelsHidden()
            .axID(AXID.pqFilterRows("period.\(axIndex)"))
        } else {
            staticDropdownBox(row.period.title(for: unit).localized)
        }
    }

    @ViewBuilder
    private func textInput(row: FilterClauseRow, axIndex: Int) -> some View {
        let currentRow = model.row(id: row.id) ?? row
        let colName = currentRow.column
        let countsPeriods = currentRow.op?.takesCount == true
        let placeholder = countsPeriods ? bi("Ví dụ: 3", "Example: 3") : model.valuePlaceholder(for: colName)
        let suggestions = countsPeriods ? [] : model.meta(for: colName)?.suggestions ?? []
        let usingParameter = !countsPeriods && currentRow.parameterName != nil

        HStack(spacing: 4) {
            if scrollable && model.showParameterPicker && !countsPeriods {
                Menu {
                    Button(bi("Giá trị", "Value")) {
                        model.setParameterName(nil, for: row.id)
                    }
                    Button(bi("Tham số", "Parameter")) {
                        model.setParameterName(model.parameterNames.first ?? "", for: row.id)
                    }
                } label: {
                    Image(systemName: usingParameter ? "slider.horizontal.3" : "textformat.abc")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(usingParameter ? DS.Palette.accent : DS.Palette.secondaryLabel)
                        .frame(width: 20, height: 18)
                }
                .menuStyle(.button)
                .buttonStyle(.plain).biHover()
                .menuIndicator(.hidden)
                .help(bi("Chọn kiểu nhập: Giá trị hoặc Tham số", "Choose input type: Value or Parameter"))
                .axID(AXID.pqFilterRows("valueKind.\(axIndex)"))
            }

            if usingParameter {
                if scrollable {
                    if model.parameterNames.isEmpty {
                        Text(bi("Chưa có tham số", "No parameters"))
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.tertiaryLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Picker("", selection: Binding(
                            get: { model.row(id: row.id)?.parameterName ?? model.parameterNames.first ?? "" },
                            set: { model.setParameterName($0, for: row.id) }
                        )) {
                            ForEach(model.parameterNames, id: \.self) { param in
                                Text(param).tag(param)
                            }
                        }
                        .labelsHidden()
                        .axID(AXID.pqFilterRows("parameter.\(axIndex)"))
                    }
                } else {
                    Text(currentRow.parameterName ?? "")
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.accent)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                if scrollable {
                    TextField(
                        placeholder,
                        text: Binding(
                            get: { model.row(id: row.id)?.valueText ?? row.valueText },
                            set: { model.setValueText($0, for: row.id) }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(DS.Typeface.bodySmall)
                    .axID(AXID.pqFilterRows("value.\(axIndex)"))
                } else {
                    let text = currentRow.valueText
                    Text(text.isEmpty ? placeholder : text)
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(text.isEmpty ? DS.Palette.tertiaryLabel : DS.Palette.label)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if scrollable && !suggestions.isEmpty {
                    Menu {
                        ForEach(suggestions.prefix(30), id: \.self) { sample in
                            Button(sample) {
                                model.setValueText(sample, for: row.id)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(DS.Palette.tertiaryLabel)
                            .frame(width: 16, height: 18)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain).biHover()
                    .menuIndicator(.hidden)
                    .help(bi("Chọn giá trị từ cột", "Choose value from column"))
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))
    }

    @ViewBuilder
    private func rowActionMenu(row: FilterClauseRow) -> some View {
        let idx = model.index(of: row.id)
        let canMoveUp = (idx ?? 0) > 0
        let canMoveDown = idx.map { $0 + 1 < model.rows.count } ?? false
        let canDelete = idx != nil && model.rows.count > 1

        if scrollable {
            Menu {
                Button(bi("Chuyển lên", "Move Up")) { model.moveClauseUp(id: row.id) }
                    .disabled(!canMoveUp)
                Button(bi("Chuyển xuống", "Move Down")) { model.moveClauseDown(id: row.id) }
                    .disabled(!canMoveDown)
                Divider()
                Button(bi("Xoá điều kiện", "Delete")) { model.removeClause(id: row.id) }
                    .disabled(!canDelete)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .frame(width: 24, height: 24)
            }
            .menuStyle(.button)
            .buttonStyle(.plain).biHover()
            .menuIndicator(.hidden)
            .help(bi("Thao tác dòng", "Clause actions"))
        } else {
            Image(systemName: "ellipsis")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DS.Palette.secondaryLabel)
                .frame(width: 24, height: 24)
        }
    }

    private func staticDropdownBox(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.label)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(DS.Palette.tertiaryLabel)
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.chrome))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))
    }
}
