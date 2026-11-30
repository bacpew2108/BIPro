// Phase L Đợt 4 (L4-01): Hộp thoại tạo Data Groups / Binning (chế độ List và Bin).
import DAXEngine
import PBIXKit
import SwiftUI

struct DataGroupsSheet: View {
    enum ModeKind: String, CaseIterable, Identifiable {
        case list, bin
        var id: String { rawValue }
    }
    enum BinKind: String, CaseIterable, Identifiable {
        case size, count
        var id: String { rawValue }
    }

    @Bindable var state: DocumentState
    let initialTable: String?
    let initialColumn: String?
    let onDismiss: () -> Void

    @State private var selectedTable: String = ""
    @State private var selectedColumn: String = ""
    @State private var groupName: String = ""
    @State private var modeKind: ModeKind = .list
    @State private var binKind: BinKind = .size
    @State private var binSizeText: String = "10"
    @State private var binCountText: String = "5"
    @State private var detectedMin: Double?
    @State private var detectedMax: Double?

    @State private var ungroupedValues: [String] = []
    @State private var selectedUngrouped: Set<String> = []
    @State private var buckets: [DataGroupBucket] = []
    @State private var newBucketName: String = ""
    @State private var includeOther: Bool = true
    @State private var otherLabel: String = "Other"

    @State private var isLoadingValues = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private var userTables: [ModelMetadata.Table] {
        state.workspace.userTables.filter { !$0.isHidden }
    }

    private var columnsForTable: [ModelMetadata.Column] {
        (state.workspace.metadata?.columns ?? []).filter {
            $0.tableName == selectedTable && $0.kind != .rowNumber && !$0.isHidden
        }
    }

    private var currentColumn: ModelMetadata.Column? {
        columnsForTable.first { $0.name == selectedColumn }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(bi("Nhóm dữ liệu (Groups & Binning)", "Groups & Binning"))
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
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bi("Bảng", "Table")).font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.Palette.secondaryLabel)
                        Picker("", selection: $selectedTable) {
                            ForEach(userTables, id: \.name) { t in
                                Text(t.name).tag(t.name)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bi("Cột nguồn", "Source column")).font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.Palette.secondaryLabel)
                        Picker("", selection: $selectedColumn) {
                            ForEach(columnsForTable, id: \.name) { c in
                                Text(c.name).tag(c.name)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bi("Tên cột nhóm", "Group name")).font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.Palette.secondaryLabel)
                        TextField(bi("Tên nhóm", "Group name"), text: $groupName)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                HStack {
                    Text(bi("Loại nhóm", "Group type"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    Picker("", selection: $modeKind) {
                        Text(bi("Danh sách (List)", "List")).tag(ModeKind.list)
                        Text(bi("Khoảng (Bin)", "Bin")).tag(ModeKind.bin)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                    .accessibilityIdentifier("bipro.dialog.groups.mode")
                    Spacer()
                }

                if modeKind == .list {
                    listModeView
                } else {
                    binModeView
                }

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
                Button(bi("Tạo nhóm", "Create group")) {
                    submit()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSubmitting || selectedTable.isEmpty || selectedColumn.isEmpty || groupName.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("bipro.dialog.groups.ok")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(width: 600, height: 470)
        .background(DS.Palette.canvas)
        .onAppear { bootstrapSelection() }
        .onChange(of: selectedTable) { _, _ in
            if let first = columnsForTable.first, !columnsForTable.contains(where: { $0.name == selectedColumn }) {
                selectedColumn = first.name
            }
            refreshColumnPreview()
        }
        .onChange(of: selectedColumn) { _, _ in
            updateDefaultName()
            refreshColumnPreview()
        }
        .onChange(of: modeKind) { _, _ in
            updateDefaultName()
        }
    }

    private var listModeView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(bi("Giá trị chưa nhóm (\(ungroupedValues.count))", "Ungrouped values (\(ungroupedValues.count))"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    if isLoadingValues {
                        ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List(ungroupedValues, id: \.self, selection: $selectedUngrouped) { val in
                            Text(val).font(.system(size: 12))
                        }
                        .listStyle(.bordered)
                    }
                    HStack(spacing: 6) {
                        TextField(bi("Tên nhóm mới…", "New group name…"), text: $newBucketName)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                        Button(bi("Nhóm", "Group")) {
                            createBucketFromSelection()
                        }
                        .controlSize(.small)
                        .disabled(selectedUngrouped.isEmpty)
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 6) {
                    Text(bi("Nhóm và thành viên (\(buckets.count))", "Groups and members (\(buckets.count))"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            if buckets.isEmpty {
                                Text(bi("Chọn giá trị bên trái và bấm \"Nhóm\" để tạo nhóm mới.", "Select values on the left and click \"Group\" to create a group."))
                                    .font(DS.Typeface.bodySmall)
                                    .foregroundStyle(DS.Palette.secondaryLabel)
                                    .padding(8)
                            } else {
                                ForEach(buckets) { bucket in
                                    HStack(alignment: .top) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(bucket.name)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(DS.Palette.label)
                                            Text(bucket.values.joined(separator: ", "))
                                                .font(.system(size: 11))
                                                .foregroundStyle(DS.Palette.secondaryLabel)
                                                .lineLimit(2)
                                        }
                                        Spacer()
                                        Button {
                                            ungroupBucket(bucket)
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 11))
                                                .foregroundStyle(DS.Palette.secondaryLabel)
                                        }
                                        .buttonStyle(.plain).biHover()
                                    }
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(DS.Palette.chrome))
                                }
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator, lineWidth: 0.7))
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 220)

            HStack(spacing: 10) {
                Toggle(bi("Gộp phần còn lại vào nhóm Other", "Include Other group"), isOn: $includeOther)
                    .toggleStyle(.checkbox)
                if includeOther {
                    TextField("Other", text: $otherLabel)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 140)
                        .controlSize(.small)
                }
                Spacer()
            }
        }
    }

    private var binModeView: some View {
        VStack(alignment: .leading, spacing: 12) {
            if currentColumn?.dataType.isNumeric != true {
                Text(bi("Chế độ Bin chỉ hỗ trợ cột số. Hãy chọn cột kiểu số hoặc chuyển sang chế độ List.", "Bin mode requires a numeric column. Choose a numeric column or switch to List mode."))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.warning)
            }
            if let lo = detectedMin, let hi = detectedMax {
                HStack(spacing: 20) {
                    Text(bi("Giá trị nhỏ nhất: \(DataGroupSpec.formatNumber(lo))", "Min value: \(DataGroupSpec.formatNumber(lo))"))
                    Text(bi("Giá trị lớn nhất: \(DataGroupSpec.formatNumber(hi))", "Max value: \(DataGroupSpec.formatNumber(hi))"))
                }
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(DS.Palette.secondaryLabel)
            }

            HStack(spacing: 12) {
                Text(bi("Kiểu chia khoảng", "Bin type"))
                    .font(.system(size: 12))
                Picker("", selection: $binKind) {
                    Text(bi("Kích thước khoảng (Size)", "Size of bins")).tag(BinKind.size)
                    Text(bi("Số lượng khoảng (Count)", "Number of bins")).tag(BinKind.count)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
            }

            if binKind == .size {
                HStack {
                    Text(bi("Kích thước mỗi khoảng", "Bin size"))
                        .font(.system(size: 12))
                        .frame(width: 160, alignment: .leading)
                    TextField("10", text: $binSizeText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 120)
                }
            } else {
                HStack {
                    Text(bi("Số lượng khoảng", "Bin count"))
                        .font(.system(size: 12))
                        .frame(width: 160, alignment: .leading)
                    TextField("5", text: $binCountText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 120)
                }
            }
            Spacer()
        }
        .frame(height: 220)
    }

    private func bootstrapSelection() {
        let preferredTable = initialTable ?? state.table ?? userTables.first?.name ?? ""
        selectedTable = preferredTable
        let cols = (state.workspace.metadata?.columns ?? []).filter { $0.tableName == preferredTable && $0.kind != .rowNumber && !$0.isHidden }
        selectedColumn = initialColumn ?? state.column ?? cols.first?.name ?? ""
        if let col = cols.first(where: { $0.name == selectedColumn }), col.dataType.isNumeric {
            modeKind = .bin
        } else {
            modeKind = .list
        }
        updateDefaultName()
        refreshColumnPreview()
    }

    private func updateDefaultName() {
        guard !selectedColumn.isEmpty else { return }
        let suffix = modeKind == .bin ? "(bins)" : "(groups)"
        groupName = "\(selectedColumn) \(suffix)"
    }

    private func refreshColumnPreview() {
        guard !selectedTable.isEmpty, !selectedColumn.isEmpty else { return }
        isLoadingValues = true
        buckets = []
        selectedUngrouped = []
        let ws = state.workspace
        let t = selectedTable
        let c = selectedColumn
        let isNum = currentColumn?.dataType.isNumeric ?? false
        Task {
            let result: ([String], Double?, Double?) = await Task.detached {
                guard let engine = try? ws.daxEngine() else { return ([], nil, nil) }
                let colRef = QueryColumn(table: t, column: c).dax
                let res = try? await engine.execute("EVALUATE TOPN(200, VALUES(\(colRef)), \(colRef), ASC)\nORDER BY \(colRef) ASC")
                let vals: [String] = (res?.tables.first?.rows ?? []).compactMap { row -> String? in
                    guard let v = row.first, v != .blank else { return nil }
                    switch v {
                    case .string(let s): return s
                    case .integer(let i): return String(i)
                    case .double(let d): return DataGroupSpec.formatNumber(d)
                    case .currency(let c): return DataGroupSpec.formatNumber(Double(c) / 10_000.0)
                    case .boolean(let b): return b ? "True" : "False"
                    case .dateTime(let d): return DataGroupSpec.formatNumber(d)
                    case .blank: return nil
                    }
                }
                var lo: Double?
                var hi: Double?
                if isNum, let mm = try? await engine.execute("EVALUATE ROW(\"Min\", MIN(\(colRef)), \"Max\", MAX(\(colRef)))"),
                   let row = mm.tables.first?.rows.first, row.count >= 2 {
                    lo = Self.extractDouble(row[0])
                    hi = Self.extractDouble(row[1])
                }
                return (vals, lo, hi)
            }.value
            await MainActor.run {
                ungroupedValues = result.0
                detectedMin = result.1
                detectedMax = result.2
                if let lo = result.1, let hi = result.2, hi > lo {
                    let suggested = max(1, ((hi - lo) / 5.0).rounded())
                    binSizeText = DataGroupSpec.formatNumber(suggested)
                }
                isLoadingValues = false
            }
        }
    }

    private nonisolated static func extractDouble(_ val: Value) -> Double? {
        switch val {
        case .integer(let i): Double(i)
        case .double(let d): d
        case .currency(let c): Double(c) / 10_000.0
        default: nil
        }
    }

    private func createBucketFromSelection() {
        let picked = ungroupedValues.filter { selectedUngrouped.contains($0) }
        guard !picked.isEmpty else { return }
        let name = newBucketName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? picked.prefix(2).joined(separator: " & ")
            : newBucketName.trimmingCharacters(in: .whitespacesAndNewlines)
        buckets.append(DataGroupBucket(name: name, values: picked))
        ungroupedValues.removeAll { selectedUngrouped.contains($0) }
        selectedUngrouped.removeAll()
        newBucketName = ""
    }

    private func ungroupBucket(_ bucket: DataGroupBucket) {
        buckets.removeAll { $0.id == bucket.id }
        ungroupedValues.append(contentsOf: bucket.values)
        ungroupedValues.sort()
    }

    private func submit() {
        errorMessage = nil
        let mode: DataGroupSpec.Mode
        if modeKind == .list {
            guard !buckets.isEmpty else {
                errorMessage = bi("Hãy tạo ít nhất 1 nhóm giá trị trước khi xác nhận.", "Create at least 1 value group before confirming.")
                return
            }
            mode = .list(groups: buckets, includeOther: includeOther, otherLabel: otherLabel)
        } else {
            if binKind == .size {
                guard let size = Double(binSizeText.trimmingCharacters(in: .whitespaces)), size > 0 else {
                    errorMessage = bi("Kích thước khoảng phải là số dương.", "Bin size must be a positive number.")
                    return
                }
                mode = .binBySize(size: size, min: detectedMin, max: detectedMax)
            } else {
                guard let count = Int(binCountText.trimmingCharacters(in: .whitespaces)), count >= 1 else {
                    errorMessage = bi("Số lượng khoảng phải lớn hơn hoặc bằng 1.", "Bin count must be at least 1.")
                    return
                }
                mode = .binByCount(count: count, min: detectedMin, max: detectedMax)
            }
        }

        let spec = DataGroupSpec(
            name: groupName.trimmingCharacters(in: .whitespacesAndNewlines),
            sourceTable: selectedTable,
            sourceColumn: selectedColumn,
            mode: mode
        )
        isSubmitting = true
        Task {
            let err = await state.createDataGroup(spec)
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
