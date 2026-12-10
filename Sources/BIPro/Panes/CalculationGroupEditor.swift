// Phase L Đợt 4 (L4-03): Trình soạn thảo Calculation Group (Model Home ▸ Calculation group).
import DAXEngine
import PBIXKit
import SwiftUI

struct CalculationGroupEditor: View {
    struct EditableItem: Identifiable, Hashable {
        let id: UUID
        var name: String
        var expression: String
        var formatStringExpression: String

        init(id: UUID = UUID(), name: String, expression: String, formatStringExpression: String = "") {
            self.id = id
            self.name = name
            self.expression = expression
            self.formatStringExpression = formatStringExpression
        }
    }

    @Bindable var state: DocumentState
    let onDismiss: () -> Void

    @State private var editingPreviousName: String? = nil
    @State private var tableName: String = "Calculation group"
    @State private var columnName: String = "Calculation group column"
    @State private var precedenceText: String = "0"
    @State private var items: [EditableItem] = [
        EditableItem(name: "Calculation item", expression: "SELECTEDMEASURE()")
    ]
    @State private var selectedItemID: UUID?
    @State private var errorMessage: String?

    private var existingGroups: [ModelMetadata.CalculationGroupDefinition] {
        state.workspace.metadata?.calculationGroupDefinitions ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(bi("Nhóm tính toán (Calculation groups)", "Calculation groups"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
                Button(bi("+ Nhóm mới", "+ New group")) {
                    startNewGroup()
                }
                .controlSize(.small)
                .accessibilityIdentifier("bipro.model.calcGroup.add")
                Button { onDismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain).biHover()
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel(bi("Đóng", "Close"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .hairline(.bottom)

            HStack(spacing: 0) {
                // Cột trái: danh sách Calculation Groups có sẵn
                VStack(alignment: .leading, spacing: 6) {
                    Text(bi("Nhóm hiện có (\(existingGroups.count))", "Existing groups (\(existingGroups.count))"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .padding(.horizontal, 10)
                        .padding(.top, 10)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            if existingGroups.isEmpty {
                                Text(bi("Chưa có Calculation Group nào.", "No calculation groups yet."))
                                    .font(DS.Typeface.bodySmall)
                                    .foregroundStyle(DS.Palette.secondaryLabel)
                                    .padding(10)
                            } else {
                                ForEach(existingGroups, id: \.tableName) { grp in
                                    let active = editingPreviousName?.caseInsensitiveCompare(grp.tableName) == .orderedSame
                                    Button {
                                        loadGroup(grp)
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(grp.tableName)
                                                    .font(.system(size: 12, weight: active ? .semibold : .regular))
                                                    .foregroundStyle(DS.Palette.label)
                                                Text(bi("Ưu tiên \(grp.precedence) · \(grp.items.count) mục", "Precedence \(grp.precedence) · \(grp.items.count) items"))
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(DS.Palette.secondaryLabel)
                                            }
                                            Spacer()
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 6)
                                        .background(RoundedRectangle(cornerRadius: 5).fill(active ? DS.Palette.accentBrand.opacity(0.14) : .clear))
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain).biHover()
                                }
                            }
                        }
                        .padding(.horizontal, 6)
                    }
                }
                .frame(width: 185)
                .hairline(.trailing)

                // Cột phải: thuộc tính nhóm + danh sách Calculation Items
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(bi("Tên nhóm", "Group name")).font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                            TextField("Time Intelligence", text: $tableName).textFieldStyle(.roundedBorder)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(bi("Tên cột", "Column name")).font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                            TextField("Time Calculation", text: $columnName).textFieldStyle(.roundedBorder)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(bi("Độ ưu tiên", "Precedence")).font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                            TextField("0", text: $precedenceText).textFieldStyle(.roundedBorder).frame(width: 72)
                        }
                    }

                    HStack {
                        Text(bi("Các mục tính toán (Calculation items)", "Calculation items"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                        Spacer()
                        Menu(bi("Mẫu nhanh ▾", "Templates ▾")) {
                            Button("Current = SELECTEDMEASURE()") {
                                appendItem(name: "Current", expr: "SELECTEDMEASURE()")
                            }
                            Button("Double = SELECTEDMEASURE() * 2") {
                                appendItem(name: "Double", expr: "SELECTEDMEASURE() * 2")
                            }
                            Button("Thousands = DIVIDE(SELECTEDMEASURE(), 1000)") {
                                appendItem(name: "Thousands", expr: "DIVIDE(SELECTEDMEASURE(), 1000)", fmt: "\"#,##0.0 K\"")
                            }
                            Button("Percent = SELECTEDMEASURE()") {
                                appendItem(name: "Percent", expr: "SELECTEDMEASURE()", fmt: "\"0.0%\"")
                            }
                        }
                        .menuStyle(.borderlessButton).biHover()
                        .fixedSize()
                        Button(bi("+ Thêm mục", "+ Add item")) {
                            appendItem(name: DocumentState.nextCalculationItemName(in: items.map(\.name)), expr: "SELECTEDMEASURE()")
                        }
                        .controlSize(.small)
                        .accessibilityIdentifier("bipro.model.calcItem.add")
                    }

                    HStack(alignment: .top, spacing: 10) {
                        // Danh sách mục theo Ordinal
                        ScrollView {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                                    let isSel = selectedItemID == item.id
                                    HStack(spacing: 4) {
                                        Button {
                                            selectedItemID = item.id
                                        } label: {
                                            HStack {
                                                Text("\(idx).")
                                                    .font(.system(size: 10.5, design: .monospaced))
                                                    .foregroundStyle(DS.Palette.secondaryLabel)
                                                Text(item.name.isEmpty ? bi("(Trống)", "(Untitled)") : item.name)
                                                    .font(.system(size: 12, weight: isSel ? .semibold : .regular))
                                                    .foregroundStyle(DS.Palette.label)
                                                    .lineLimit(1)
                                                Spacer()
                                            }
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 5)
                                            .background(RoundedRectangle(cornerRadius: 4).fill(isSel ? DS.Palette.accentBrand.opacity(0.14) : .clear))
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain).biHover()
                                        Button {
                                            if idx > 0 { items.swapAt(idx, idx - 1) }
                                        } label: {
                                            Image(systemName: "chevron.up").font(.system(size: 9.5))
                                        }
                                        .buttonStyle(.plain).biHover()
                                        .disabled(idx == 0)
                                        Button {
                                            if idx + 1 < items.count { items.swapAt(idx, idx + 1) }
                                        } label: {
                                            Image(systemName: "chevron.down").font(.system(size: 9.5))
                                        }
                                        .buttonStyle(.plain).biHover()
                                        .disabled(idx + 1 >= items.count)
                                        Button {
                                            let removingID = item.id
                                            items.remove(at: idx)
                                            if selectedItemID == removingID { selectedItemID = items.first?.id }
                                        } label: {
                                            Image(systemName: "trash").font(.system(size: 10))
                                        }
                                        .buttonStyle(.plain).biHover()
                                        .disabled(items.count <= 1)
                                    }
                                }
                            }
                            .padding(4)
                        }
                        .frame(width: 190)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator, lineWidth: 0.7))

                        // Soạn biểu thức cho mục đang chọn
                        if let selIdx = items.firstIndex(where: { $0.id == selectedItemID }) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(bi("Tên mục", "Item name")).font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                                TextField("YTD", text: $items[selIdx].name).textFieldStyle(.roundedBorder)

                                Text(bi("Biểu thức DAX (dùng SELECTEDMEASURE())", "DAX expression (use SELECTEDMEASURE())"))
                                    .font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                                TextEditor(text: $items[selIdx].expression)
                                    .font(.system(size: 12, design: .monospaced))
                                    .frame(height: 110)
                                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(DS.Palette.separator, lineWidth: 0.7))

                                Text(bi("Biểu thức định dạng động (tuỳ chọn)", "Dynamic format string expression (optional)"))
                                    .font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                                TextField("\"#,##0\"", text: $items[selIdx].formatStringExpression)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textFieldStyle(.roundedBorder)
                            }
                        } else {
                            Spacer()
                        }
                    }
                    .frame(maxHeight: .infinity)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.danger)
                    }
                }
                .padding(14)
            }

            Divider()

            HStack {
                if let prev = editingPreviousName {
                    Button(bi("Xoá nhóm này", "Delete group"), role: .destructive) {
                        if let err = state.deleteCalculationGroup(tableName: prev) {
                            errorMessage = err
                        } else {
                            startNewGroup()
                        }
                    }
                }
                Spacer()
                Button(bi("Huỷ", "Cancel")) { onDismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(bi("Lưu nhóm tính toán", "Save calculation group")) {
                    saveGroup()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(width: 720, height: 500)
        .background(DS.Palette.canvas)
        .onAppear {
            if let first = existingGroups.first {
                loadGroup(first)
            } else {
                startNewGroup()
            }
        }
    }

    /// Tên mặc định như Desktop (specs/025 FR-010).
    private func startNewGroup() {
        editingPreviousName = nil
        let defaults = state.defaultCalculationGroup()
        tableName = defaults.tableName
        columnName = defaults.columnName
        precedenceText = String(defaults.precedence)
        let starter = EditableItem(name: defaults.items[0].name, expression: defaults.items[0].expression)
        items = [starter]
        selectedItemID = starter.id
        errorMessage = nil
    }

    private func loadGroup(_ grp: ModelMetadata.CalculationGroupDefinition) {
        editingPreviousName = grp.tableName
        tableName = grp.tableName
        columnName = grp.columnName
        precedenceText = String(grp.precedence)
        let mapped = grp.items.sorted { $0.ordinal < $1.ordinal }.map {
            EditableItem(name: $0.name, expression: $0.expression, formatStringExpression: $0.formatStringExpression ?? "")
        }
        items = mapped.isEmpty ? [EditableItem(name: "Calculation item", expression: "SELECTEDMEASURE()")] : mapped
        selectedItemID = items.first?.id
        errorMessage = nil
    }

    private func appendItem(name: String, expr: String, fmt: String = "") {
        let item = EditableItem(name: name, expression: expr, formatStringExpression: fmt)
        items.append(item)
        selectedItemID = item.id
    }

    private func saveGroup() {
        errorMessage = nil
        let prec = Int(precedenceText.trimmingCharacters(in: .whitespaces)) ?? 0
        let defs = items.enumerated().map { idx, item in
            ModelMetadata.CalculationItemDefinition(
                name: item.name.trimmingCharacters(in: .whitespacesAndNewlines),
                expression: item.expression.trimmingCharacters(in: .whitespacesAndNewlines),
                ordinal: idx,
                formatStringExpression: item.formatStringExpression.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? nil
                    : item.formatStringExpression.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        // Kiểm tra cú pháp DAX cơ bản trước khi lưu.
        for item in defs {
            if item.name.isEmpty || item.expression.isEmpty {
                errorMessage = bi("Tên và biểu thức DAX của mỗi Calculation Item không được rỗng.", "Each calculation item requires a name and DAX expression.")
                return
            }
            if let syntaxError = (try? DAXEngine.validateExpressionSyntax(item.expression)) {
                errorMessage = "\(item.name): \(syntaxError)"
                return
            }
        }
        let group = ModelMetadata.CalculationGroupDefinition(
            tableName: tableName.trimmingCharacters(in: .whitespacesAndNewlines),
            columnName: columnName.trimmingCharacters(in: .whitespacesAndNewlines),
            precedence: prec,
            items: defs
        )
        // Đang bị chặn sửa mô hình thì báo ngay, không hỏi implicit measures rồi mới báo lỗi.
        if let blocker = state.modelEditingBlocker {
            errorMessage = blocker
            return
        }
        // Mô hình chưa bỏ implicit measures: hỏi như Desktop (QUAN-SAT §7), Cancel thì không tạo gì.
        var consent = false
        if state.calculationGroupNeedsImplicitMeasuresConsent {
            let choice = Alerts.ask(
                bi("Thay đổi này sẽ hạn chế implicit measures", "This change will discourage implicit measures"),
                bi("Khi thêm nhóm tính toán, mô hình sẽ hạn chế implicit measures. Bạn sẽ cần tạo measure tường minh để gộp dữ liệu của cột.",
                   "When you add a calculation group, implicit measures will be discouraged in this model. This means you'll need to create explicit measures to aggregate data columns."),
                buttons: [bi("Đồng ý", "Yes"), bi("Huỷ", "Cancel")], style: .informational,
                id: AXID.calcGroupImplicitPrompt, buttonIDs: ["yes", "cancel"])
            guard choice == 0 else { return }
            consent = true
        }
        if let err = state.upsertCalculationGroup(previousName: editingPreviousName, group: group, discouragingImplicitMeasures: consent) {
            errorMessage = err
        } else {
            onDismiss()
        }
    }
}

private extension DAXEngine {
    /// Kiểm tra nhanh cú pháp một biểu thức DAX đơn lẻ (trả `nil` nếu hợp lệ).
    static func validateExpressionSyntax(_ expression: String) throws -> String? {
        do {
            _ = try parseExpression(expression)
            return nil
        } catch {
            return error.message
        }
    }
}
