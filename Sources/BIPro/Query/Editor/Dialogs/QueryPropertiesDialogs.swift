import MEngine
import SwiftUI

// MARK: - Query Properties Dialog (K1-02, REA: querypropertiesdialog.js)

struct QueryPropertiesDialog: View {
    let queryID: UUID
    let isLoadedTable: Bool
    let isFunctionQuery: Bool
    @State private var name: String
    @State private var descriptionText: String
    @State private var enableLoad: Bool
    @State private var includeInRefresh: Bool
    @State private var savedIncludeInRefresh: Bool
    @State private var errorMessage: String? = nil

    let onCommit: (_ name: String, _ properties: QueryProperties) -> String?
    let onCancel: () -> Void

    init(
        query: QueryModel,
        isFunctionQuery: Bool,
        onCommit: @escaping (_ name: String, _ properties: QueryProperties) -> String?,
        onCancel: @escaping () -> Void
    ) {
        self.queryID = query.id
        self.isLoadedTable = query.loadedTableName != nil
        self.isFunctionQuery = isFunctionQuery
        self._name = State(initialValue: query.name)
        self._descriptionText = State(initialValue: query.queryDescription)
        self._enableLoad = State(initialValue: isFunctionQuery ? false : query.enableLoad)
        self._includeInRefresh = State(initialValue: (query.enableLoad && !isFunctionQuery) ? query.includeInRefresh : false)
        self._savedIncludeInRefresh = State(initialValue: query.includeInRefresh)
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(bi("Thuộc tính truy vấn", "Query Properties"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Tên", "Name"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
                    .accessibilityIdentifier("bipro.pq.queryProps.name")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Mô tả", "Description"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextEditor(text: $descriptionText)
                    .font(DS.Typeface.body)
                    .frame(height: 68)
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
                    .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))
                    .accessibilityIdentifier("bipro.pq.queryProps.description")
            }

            VStack(alignment: .leading, spacing: 8) {
                Toggle(bi("Bật tải vào báo cáo", "Enable load to report"), isOn: Binding(
                    get: { enableLoad },
                    set: { newValue in
                        enableLoad = newValue
                        if newValue {
                            includeInRefresh = savedIncludeInRefresh
                        } else {
                            savedIncludeInRefresh = includeInRefresh
                            includeInRefresh = false
                        }
                    }
                ))
                .disabled(isFunctionQuery)
                .font(DS.Typeface.body)
                .accessibilityIdentifier("bipro.pq.queryProps.enableLoad")

                if isLoadedTable && !enableLoad {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(DS.Palette.warning)
                        Text(bi("Tắt tải vào báo cáo sẽ gỡ bảng này khỏi mô hình khi áp dụng.", "Disabling load removes this table from the model on Apply."))
                            .font(DS.Typeface.labelSmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                    }
                }

                Toggle(bi("Bao gồm khi làm mới báo cáo", "Include in report refresh"), isOn: Binding(
                    get: { includeInRefresh },
                    set: { newValue in
                        includeInRefresh = newValue
                        savedIncludeInRefresh = newValue
                    }
                ))
                .disabled(!enableLoad || isFunctionQuery)
                .font(DS.Typeface.body)
                .accessibilityIdentifier("bipro.pq.queryProps.includeRefresh")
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
                    .accessibilityIdentifier("bipro.pq.queryProps.cancel")

                Button(bi("OK", "OK")) {
                    let props = QueryProperties(
                        description: descriptionText.trimmingCharacters(in: .whitespacesAndNewlines),
                        enableLoad: enableLoad,
                        includeInRefresh: enableLoad ? includeInRefresh : false
                    )
                    if let err = onCommit(name.trimmingCharacters(in: .whitespacesAndNewlines), props) {
                        errorMessage = err
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.queryProps.ok")
            }
        }
        .padding(18)
        .frame(width: 420)
        .background(DS.Palette.chrome)
    }
}

// MARK: - Query Group Properties Dialog (K1-02, REA: querygrouppropertiesdialog.js)

struct QueryGroupDialog: View {
    let isNew: Bool
    @State private var name: String
    @State private var descriptionText: String
    @State private var errorMessage: String? = nil

    let onCommit: (_ name: String, _ description: String) -> String?
    let onCancel: () -> Void

    init(
        isNew: Bool,
        initialName: String = "",
        initialDescription: String = "",
        onCommit: @escaping (_ name: String, _ description: String) -> String?,
        onCancel: @escaping () -> Void
    ) {
        self.isNew = isNew
        self._name = State(initialValue: initialName)
        self._descriptionText = State(initialValue: initialDescription)
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(isNew ? bi("Nhóm truy vấn mới", "New Group") : bi("Thuộc tính nhóm", "Group Properties"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Tên nhóm", "Name"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField(bi("Ví dụ: Dữ liệu nguồn", "e.g. Staging"), text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
                    .accessibilityIdentifier("bipro.pq.groupProps.name")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Mô tả", "Description"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextEditor(text: $descriptionText)
                    .font(DS.Typeface.body)
                    .frame(height: 60)
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
                    .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))
                    .accessibilityIdentifier("bipro.pq.groupProps.description")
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
                    if let err = onCommit(name.trimmingCharacters(in: .whitespacesAndNewlines), descriptionText) {
                        errorMessage = err
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.groupProps.ok")
            }
        }
        .padding(18)
        .frame(width: 400)
        .background(DS.Palette.chrome)
    }
}

// MARK: - Step Properties Dialog (K1-03, REA: steppropertiesdialog.js)

struct StepPropertiesDialog: View {
    @State private var name: String
    @State private var descriptionText: String
    @State private var errorMessage: String? = nil

    let onCommit: (_ name: String, _ description: String) -> String?
    let onCancel: () -> Void

    init(
        step: QueryStep,
        onCommit: @escaping (_ name: String, _ description: String) -> String?,
        onCancel: @escaping () -> Void
    ) {
        self._name = State(initialValue: step.name)
        let plain = MStep(name: step.name, expression: step.expression, comment: step.stepDescription).descriptionText
        self._descriptionText = State(initialValue: plain)
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(bi("Thuộc tính bước", "Step Properties"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Tên bước", "Name"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
                    .accessibilityIdentifier("bipro.pq.stepProps.name")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Mô tả", "Description"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextEditor(text: $descriptionText)
                    .font(DS.Typeface.body)
                    .frame(height: 68)
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
                    .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))
                    .accessibilityIdentifier("bipro.pq.stepProps.description")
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
                    if let err = onCommit(name.trimmingCharacters(in: .whitespacesAndNewlines), descriptionText) {
                        errorMessage = err
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.stepProps.ok")
            }
        }
        .padding(18)
        .frame(width: 410)
        .background(DS.Palette.chrome)
    }
}

// MARK: - Extract Previous Dialog (K1-03, REA: extractquerydialog.js)

struct ExtractPreviousDialog: View {
    @State private var name: String
    @State private var errorMessage: String? = nil

    let onCommit: (_ name: String) -> String?
    let onCancel: () -> Void

    init(
        suggestedName: String,
        onCommit: @escaping (_ name: String) -> String?,
        onCancel: @escaping () -> Void
    ) {
        self._name = State(initialValue: suggestedName)
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.right.square")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(bi("Tách các bước trước thành truy vấn", "Extract Previous"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            Text(bi("Nhập tên cho truy vấn mới chứa các bước trước bước đang chọn.", "Enter a name for the new query containing the steps before the selected step."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Tên truy vấn mới", "New query name"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
                    .accessibilityIdentifier("bipro.pq.extractPrev.name")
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
                    if let err = onCommit(name.trimmingCharacters(in: .whitespacesAndNewlines)) {
                        errorMessage = err
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.extractPrev.ok")
            }
        }
        .padding(18)
        .frame(width: 410)
        .background(DS.Palette.chrome)
    }
}
