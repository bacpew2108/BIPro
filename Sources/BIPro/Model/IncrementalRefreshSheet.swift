// Phase P Hướng A (P1-02): Hộp thoại cấu hình Làm mới Gia tăng (Incremental Refresh — RangeStart / RangeEnd).
import PBIXKit
import SwiftUI

struct IncrementalRefreshSheet: View {
    let tableName: String
    let dateColumns: [String]
    let availableParameters: Set<String>
    let initialPolicy: IncrementalRefreshPolicy?
    let onSave: (IncrementalRefreshPolicy) -> Void
    let onRemove: () -> Void
    let onClose: () -> Void

    @State private var dateColumn: String
    @State private var archivePeriods: Int
    @State private var archiveUnit: IncrementalPeriodUnit
    @State private var refreshPeriods: Int
    @State private var refreshUnit: IncrementalPeriodUnit
    @State private var onlyCompletePeriods: Bool
    @State private var detectChangesColumn: String

    init(
        tableName: String,
        dateColumns: [String],
        availableParameters: Set<String>,
        initialPolicy: IncrementalRefreshPolicy? = nil,
        onSave: @escaping (IncrementalRefreshPolicy) -> Void,
        onRemove: @escaping () -> Void = {},
        onClose: @escaping () -> Void
    ) {
        self.tableName = tableName
        self.dateColumns = dateColumns
        self.availableParameters = availableParameters
        self.initialPolicy = initialPolicy
        self.onSave = onSave
        self.onRemove = onRemove
        self.onClose = onClose
        _dateColumn = State(initialValue: initialPolicy?.dateColumn ?? dateColumns.first ?? "")
        _archivePeriods = State(initialValue: initialPolicy?.archivePeriods ?? 5)
        _archiveUnit = State(initialValue: initialPolicy?.archiveUnit ?? .year)
        _refreshPeriods = State(initialValue: initialPolicy?.refreshPeriods ?? 10)
        _refreshUnit = State(initialValue: initialPolicy?.refreshUnit ?? .day)
        _onlyCompletePeriods = State(initialValue: initialPolicy?.onlyRefreshCompletePeriods ?? false)
        _detectChangesColumn = State(initialValue: initialPolicy?.detectDataChangesColumn ?? "")
    }

    private var draftPolicy: IncrementalRefreshPolicy {
        IncrementalRefreshPolicy(
            tableName: tableName,
            dateColumn: dateColumn,
            archivePeriods: archivePeriods,
            archiveUnit: archiveUnit,
            refreshPeriods: refreshPeriods,
            refreshUnit: refreshUnit,
            onlyRefreshCompletePeriods: onlyCompletePeriods,
            detectDataChangesColumn: detectChangesColumn.isEmpty ? nil : detectChangesColumn
        )
    }

    private var validationError: String? {
        draftPolicy.validate(availableParameters: availableParameters)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(bi("Làm mới gia tăng — \(tableName)", "Incremental Refresh — \(tableName)"))
                .font(DS.Typeface.headlineMedium)
                .foregroundStyle(DS.Palette.label)

            if let err = validationError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(DS.Palette.warning)
                    Text(err)
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.label)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.warning.opacity(0.12)))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Cột ngày/giờ phân vùng", "Partition Date/Time column"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                Picker("", selection: $dateColumn) {
                    ForEach(dateColumns, id: \.self) { col in
                        Text(col).tag(col)
                    }
                }
                .labelsHidden()
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Lưu trữ dữ liệu trong", "Archive data starting"))
                        .font(DS.Typeface.labelSmall).foregroundStyle(DS.Palette.secondaryLabel)
                    HStack(spacing: 6) {
                        Stepper(value: $archivePeriods, in: 1...50) {
                            Text("\(archivePeriods)").monospacedDigit()
                        }
                        Picker("", selection: $archiveUnit) {
                            ForEach(IncrementalPeriodUnit.allCases, id: \.self) { u in
                                Text(bi(u.localizedLabel.vi, u.localizedLabel.en)).tag(u)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 100)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Làm mới gia tăng trong", "Incrementally refresh"))
                        .font(DS.Typeface.labelSmall).foregroundStyle(DS.Palette.secondaryLabel)
                    HStack(spacing: 6) {
                        Stepper(value: $refreshPeriods, in: 1...365) {
                            Text("\(refreshPeriods)").monospacedDigit()
                        }
                        Picker("", selection: $refreshUnit) {
                            ForEach(IncrementalPeriodUnit.allCases, id: \.self) { u in
                                Text(bi(u.localizedLabel.vi, u.localizedLabel.en)).tag(u)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 100)
                    }
                }
            }

            Toggle(bi("Chỉ làm mới các chu kỳ đã hoàn tất", "Only refresh complete periods"), isOn: $onlyCompletePeriods)
                .font(DS.Typeface.body)

            HStack {
                if initialPolicy != nil {
                    Button(bi("Tắt làm mới gia tăng", "Turn off"), role: .destructive) {
                        onRemove()
                        onClose()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                Spacer()
                Button(bi("Huỷ", "Cancel")) { onClose() }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(bi("Áp dụng", "Apply")) {
                    onSave(draftPolicy)
                    onClose()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(validationError != nil)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(DS.Palette.canvas)
    }
}
