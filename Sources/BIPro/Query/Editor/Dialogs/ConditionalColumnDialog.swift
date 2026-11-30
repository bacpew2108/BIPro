import SwiftUI
import MEngine

/// Hộp thoại Add Conditional Column (K5-01, khớp bố cục Desktop: tên cột, danh sách If / Else If, Else).
struct ConditionalColumnDialog: View {
    @State private var model: ConditionalColumnDialogModel
    let isEditing: Bool
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    init(
        model: ConditionalColumnDialogModel,
        isEditing: Bool = false,
        onCommit: @escaping (StepCommand) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self._model = State(initialValue: model)
        self.isEditing = isEditing
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(bi("Thêm cột điều kiện", "Add Conditional Column"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            HStack(spacing: 8) {
                Text(bi("Tên cột mới", "New column name"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("Custom", text: $model.columnName)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
                    .frame(width: 240)
                    .accessibilityIdentifier("bipro.pq.conditional.name")
                Spacer()
            }

            // Column headers for clauses
            HStack(spacing: 6) {
                Text("").frame(width: 48)
                Text(bi("Tên cột", "Column Name")).frame(width: 125, alignment: .leading)
                Text(bi("Toán tử", "Operator")).frame(width: 145, alignment: .leading)
                Text(bi("Giá trị", "Value")).frame(width: 145, alignment: .leading)
                Text(bi("Kết quả", "Output")).frame(width: 145, alignment: .leading)
                Spacer()
            }
            .font(DS.Typeface.labelSmall)
            .foregroundStyle(DS.Palette.secondaryLabel)

            ScrollView(.vertical) {
                VStack(spacing: 6) {
                    ForEach(Array(model.clauses.indices), id: \.self) { index in
                        clauseRow(index: index)
                    }
                }
            }
            .frame(minHeight: 110, maxHeight: 240)

            HStack {
                Button {
                    model.addClause()
                } label: {
                    Label(bi("Thêm mệnh đề", "Add Clause"), systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("bipro.pq.conditional.addClause")
                Spacer()
            }

            Divider()

            HStack(spacing: 8) {
                Text(bi("Ngược lại (Else)", "Else"))
                    .font(DS.Typeface.headlineSmall)
                    .foregroundStyle(DS.Palette.label)
                    .frame(width: 110, alignment: .leading)

                operandField(
                    mode: $model.otherwiseMode,
                    text: $model.otherwiseText,
                    column: $model.otherwiseColumn,
                    placeholder: bi("null (trống)", "null (empty)"),
                    axSuffix: "else"
                )
                .frame(width: 200)
                Spacer()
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
                .accessibilityIdentifier("bipro.pq.conditional.ok")
            }
        }
        .padding(18)
        .frame(width: 740)
        .background(DS.Palette.chrome)
    }

    private func clauseRow(index: Int) -> some View {
        HStack(spacing: 6) {
            Text(index == 0 ? "If" : "Else If")
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.secondaryLabel)
                .frame(width: 48, alignment: .leading)

            Picker("", selection: $model.clauses[index].column) {
                ForEach(model.availableColumns, id: \.self) { col in
                    Text(col).tag(col)
                }
            }
            .labelsHidden()
            .frame(width: 125)

            Picker("", selection: $model.clauses[index].op) {
                ForEach(ConditionalColumnDialogModel.supportedOperators, id: \.self) { op in
                    Text(ConditionalColumnDialogModel.operatorTitle(op)).tag(op)
                }
            }
            .labelsHidden()
            .frame(width: 145)

            operandField(
                mode: $model.clauses[index].compareMode,
                text: $model.clauses[index].compareText,
                column: $model.clauses[index].compareColumn,
                placeholder: bi("Nhập giá trị", "Enter a value"),
                axSuffix: "cmp-\(index)"
            )
            .frame(width: 145)

            operandField(
                mode: $model.clauses[index].outputMode,
                text: $model.clauses[index].outputText,
                column: $model.clauses[index].outputColumn,
                placeholder: bi("Nhập kết quả", "Enter a value"),
                axSuffix: "out-\(index)"
            )
            .frame(width: 145)

            HStack(spacing: 2) {
                Button { model.moveClauseUp(at: index) } label: {
                    Image(systemName: "chevron.up").font(.system(size: 10)).frame(width: 20, height: 20)
                }
                .buttonStyle(.biPlain)
                .disabled(index == 0)
                .help(bi("Chuyển lên", "Move Up"))

                Button { model.moveClauseDown(at: index) } label: {
                    Image(systemName: "chevron.down").font(.system(size: 10)).frame(width: 20, height: 20)
                }
                .buttonStyle(.biPlain)
                .disabled(index == model.clauses.count - 1)
                .help(bi("Chuyển xuống", "Move Down"))

                Button { model.removeClause(at: index) } label: {
                    Image(systemName: "trash").font(.system(size: 10)).frame(width: 20, height: 20)
                }
                .buttonStyle(.biPlain)
                .disabled(model.clauses.count <= 1)
                .help(bi("Xoá mệnh đề", "Delete"))
            }
        }
    }

    private func operandField(
        mode: Binding<ConditionalColumnDialogModel.OperandMode>,
        text: Binding<String>,
        column: Binding<String>,
        placeholder: String,
        axSuffix: String
    ) -> some View {
        HStack(spacing: 3) {
            Menu {
                Button(bi("Nhập giá trị", "Enter a value")) { mode.wrappedValue = .value }
                Button(bi("Chọn cột", "Select a column")) { mode.wrappedValue = .column }
            } label: {
                Image(systemName: mode.wrappedValue == .value ? "textformat.123" : "tablecells")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .frame(width: 20, height: 22)
                    .background(RoundedRectangle(cornerRadius: 4).fill(DS.Palette.canvas))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(DS.Palette.separator))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .biHover()
            .frame(width: 22)
            .help(mode.wrappedValue == .value ? bi("Đang nhập giá trị", "Entering a value") : bi("Đang chọn cột", "Selecting a column"))

            if mode.wrappedValue == .value {
                TextField(placeholder, text: text)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.bodySmall)
                    .accessibilityIdentifier("bipro.pq.conditional.\(axSuffix)")
            } else {
                Picker("", selection: column) {
                    ForEach(model.availableColumns, id: \.self) { col in
                        Text(col).tag(col)
                    }
                }
                .labelsHidden()
            }
        }
    }
}
