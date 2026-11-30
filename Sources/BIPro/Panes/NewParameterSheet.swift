// Phase L Đợt 4 (L4-02): Hộp thoại Modeling ▸ New parameter (Numeric range & Fields).
import PBIXKit
import SwiftUI

struct NewParameterSheet: View {
    enum ParameterKind: String, CaseIterable, Identifiable {
        case numericRange, fields
        var id: String { rawValue }
    }

    @Bindable var state: DocumentState
    let onDismiss: () -> Void

    @State private var kind: ParameterKind = .numericRange
    @State private var name: String = "Parameter"
    @State private var numericType: ModelMetadata.DataType = .int64
    @State private var minText: String = "0"
    @State private var maxText: String = "20"
    @State private var incrementText: String = "1"
    @State private var defaultText: String = "0"
    @State private var addSlicer: Bool = true

    @State private var fieldSearch: String = ""
    @State private var selectedFields: [FieldParameterItem] = []

    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private struct CandidateField: Identifiable, Hashable {
        var id: String { "\(table)\u{0}\(field)\u{0}\(isMeasure)" }
        let table: String
        let field: String
        let isMeasure: Bool
    }

    private var availableFields: [CandidateField] {
        guard let meta = state.workspace.metadata else { return [] }
        let q = fieldSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var out: [CandidateField] = []
        for t in meta.userTables where !t.isHidden {
            for m in meta.measures where m.tableName == t.name && !m.isHidden {
                if q.isEmpty || m.name.lowercased().contains(q) || t.name.lowercased().contains(q) {
                    out.append(CandidateField(table: t.name, field: m.name, isMeasure: true))
                }
            }
            for c in meta.columns where c.tableName == t.name && c.kind != .rowNumber && !c.isHidden {
                if q.isEmpty || c.name.lowercased().contains(q) || t.name.lowercased().contains(q) {
                    out.append(CandidateField(table: t.name, field: c.name, isMeasure: false))
                }
            }
        }
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(bi("Tham số mới (New parameter)", "New parameter"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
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

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Text(bi("Loại tham số", "Parameter type"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    Picker("", selection: $kind) {
                        Text(bi("Dải số (Numeric range)", "Numeric range")).tag(ParameterKind.numericRange)
                        Text(bi("Trường động (Fields)", "Fields")).tag(ParameterKind.fields)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 310)
                    .accessibilityIdentifier("bipro.dialog.parameter.kind")
                    Spacer()
                }

                HStack {
                    Text(bi("Tên", "Name"))
                        .font(.system(size: 12))
                        .frame(width: 110, alignment: .leading)
                    TextField(bi("Tên tham số", "Parameter name"), text: $name)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("bipro.dialog.parameter.name")
                }

                if kind == .numericRange {
                    numericRangeForm
                } else {
                    fieldsForm
                }

                Toggle(bi("Thêm bộ lọc (Slicer) vào trang hiện tại", "Add slicer to this page"), isOn: $addSlicer)
                    .toggleStyle(.checkbox)

                if let errorMessage {
                    Text(errorMessage)
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.danger)
                }
            }
            .padding(16)

            Divider()

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel")) { onDismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(bi("Tạo tham số", "Create")) {
                    submit()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSubmitting || name.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("bipro.dialog.parameter.ok")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(width: 600, height: 480)
        .background(DS.Palette.canvas)
    }

    private var numericRangeForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(bi("Kiểu dữ liệu", "Data type"))
                    .font(.system(size: 12))
                    .frame(width: 110, alignment: .leading)
                Picker("", selection: $numericType) {
                    Text(bi("Số nguyên (Whole number)", "Whole number")).tag(ModelMetadata.DataType.int64)
                    Text(bi("Số thập phân (Decimal)", "Decimal number")).tag(ModelMetadata.DataType.double)
                }
                .labelsHidden()
                .frame(width: 220)
            }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Tối thiểu (Min)", "Minimum")).font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("0", text: $minText).textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Tối đa (Max)", "Maximum")).font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("20", text: $maxText).textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Bước tăng", "Increment")).font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("1", text: $incrementText).textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Mặc định", "Default")).font(.system(size: 11)).foregroundStyle(DS.Palette.secondaryLabel)
                    TextField("0", text: $defaultText).textFieldStyle(.roundedBorder)
                }
            }
            Text(bi("Sẽ tạo bảng GENERATESERIES và measure SELECTEDVALUE đi kèm để dùng trong công thức What-if.", "Creates a GENERATESERIES table and companion SELECTEDVALUE measure for What-if analysis."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)
            Spacer()
        }
        .frame(height: 230)
    }

    private var fieldsForm: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                TextField(bi("Tìm cột hoặc measure…", "Search columns or measures…"), text: $fieldSearch)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(availableFields) { cand in
                            let added = selectedFields.contains { $0.table == cand.table && $0.field == cand.field && $0.isMeasure == cand.isMeasure }
                            Button {
                                toggleField(cand)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: added ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 11))
                                        .foregroundStyle(added ? DS.Palette.accentBrand : DS.Palette.secondaryLabel)
                                    Image(systemName: cand.isMeasure ? "function" : "tablecells")
                                        .font(.system(size: 10))
                                        .foregroundStyle(DS.Palette.secondaryLabel)
                                    Text("\(cand.table)[\(cand.field)]")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(DS.Palette.label)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).biHover()
                        }
                    }
                    .padding(4)
                }
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator, lineWidth: 0.7))
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 6) {
                Text(bi("Trường đã chọn (\(selectedFields.count))", "Selected fields (\(selectedFields.count))"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(DS.Palette.secondaryLabel)
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        if selectedFields.isEmpty {
                            Text(bi("Chọn các cột hoặc measure bên trái để chuyển đổi động trên visual.", "Pick columns or measures on the left to dynamically switch fields on visuals."))
                                .font(DS.Typeface.bodySmall)
                                .foregroundStyle(DS.Palette.secondaryLabel)
                                .padding(8)
                        } else {
                            ForEach(Array(selectedFields.enumerated()), id: \.element.id) { idx, item in
                                HStack(spacing: 4) {
                                    TextField("", text: Binding(
                                        get: { selectedFields[idx].displayName },
                                        set: { selectedFields[idx].displayName = $0 }
                                    ))
                                    .textFieldStyle(.roundedBorder)
                                    .controlSize(.small)
                                    Button {
                                        if idx > 0 { selectedFields.swapAt(idx, idx - 1) }
                                    } label: {
                                        Image(systemName: "chevron.up").font(.system(size: 10))
                                    }
                                    .buttonStyle(.plain).biHover()
                                    .disabled(idx == 0)
                                    Button {
                                        if idx + 1 < selectedFields.count { selectedFields.swapAt(idx, idx + 1) }
                                    } label: {
                                        Image(systemName: "chevron.down").font(.system(size: 10))
                                    }
                                    .buttonStyle(.plain).biHover()
                                    .disabled(idx + 1 >= selectedFields.count)
                                    Button {
                                        selectedFields.remove(at: idx)
                                    } label: {
                                        Image(systemName: "xmark").font(.system(size: 10))
                                    }
                                    .buttonStyle(.plain).biHover()
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                            }
                        }
                    }
                    .padding(4)
                }
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator, lineWidth: 0.7))
            }
            .frame(maxWidth: .infinity)
        }
        .frame(height: 230)
    }

    private func toggleField(_ cand: CandidateField) {
        if let idx = selectedFields.firstIndex(where: { $0.table == cand.table && $0.field == cand.field && $0.isMeasure == cand.isMeasure }) {
            selectedFields.remove(at: idx)
        } else {
            selectedFields.append(FieldParameterItem(
                displayName: cand.field,
                table: cand.table,
                field: cand.field,
                isMeasure: cand.isMeasure,
                ordinal: selectedFields.count
            ))
        }
    }

    private func submit() {
        errorMessage = nil
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let spec: ModelParameterSpec
        switch kind {
        case .numericRange:
            guard let minV = Double(minText.trimmingCharacters(in: .whitespaces)),
                  let maxV = Double(maxText.trimmingCharacters(in: .whitespaces)),
                  let incV = Double(incrementText.trimmingCharacters(in: .whitespaces)) else {
                errorMessage = bi("Min, Max và Bước tăng phải là số hợp lệ.", "Min, Max, and Increment must be valid numbers.")
                return
            }
            let defV = Double(defaultText.trimmingCharacters(in: .whitespaces))
            spec = .numericRange(name: trimmed, dataType: numericType, min: minV, max: maxV, increment: incV, defaultValue: defV, addSlicer: addSlicer)
        case .fields:
            guard !selectedFields.isEmpty else {
                errorMessage = bi("Hãy chọn ít nhất 1 cột hoặc measure.", "Select at least 1 column or measure.")
                return
            }
            spec = .fields(name: trimmed, items: selectedFields, addSlicer: addSlicer)
        }

        isSubmitting = true
        Task {
            let err = await state.createModelParameter(spec)
            await MainActor.run {
                isSubmitting = false
                if let err {
                    errorMessage = err
                } else {
                    onDismiss()
                }
            }
        }
    }
}
