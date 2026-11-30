// Phase K Đợt 2 (K3 + K4): Các hộp thoại và model kiểm thử độc lập cho Merge Columns, Split by Delimiter đủ tuỳ chọn,
// Add Prefix/Suffix, Custom Index và phép toán Số/Khoảng thời gian (Desktop 2.160, REA + W0).

import ColumnStore
import Foundation
import MEngine
import SwiftUI

// MARK: - Dấu phân cách dùng chung cho Merge Columns và Split by Delimiter

public enum DelimiterPreset: String, CaseIterable, Sendable, Hashable, Identifiable {
    case none, colon, comma, equalsSign, semicolon, space, tab, custom

    public var id: String { rawValue }

    /// Thứ tự trong hộp Merge Columns của Desktop (W0: None, Colon, Comma, Equals Sign, Semicolon, Space, Tab, Custom).
    public static let mergeOrder: [DelimiterPreset] = [
        .none, .colon, .comma, .equalsSign, .semicolon, .space, .tab, .custom,
    ]

    /// Thứ tự trong hộp Split Column by Delimiter của Desktop (W0: Colon, Comma, Equals Sign, Semicolon, Space, Tab, Custom).
    public static let splitOrder: [DelimiterPreset] = [
        .colon, .comma, .equalsSign, .semicolon, .space, .tab, .custom,
    ]

    var title: Bilingual {
        switch self {
        case .none: Bilingual(vi: "--Không có--", en: "--None--")
        case .colon: Bilingual(vi: "Hai chấm (:)", en: "Colon")
        case .comma: Bilingual(vi: "Dấu phẩy (,)", en: "Comma")
        case .equalsSign: Bilingual(vi: "Dấu bằng (=)", en: "Equals Sign")
        case .semicolon: Bilingual(vi: "Chấm phẩy (;)", en: "Semicolon")
        case .space: Bilingual(vi: "Khoảng trắng", en: "Space")
        case .tab: Bilingual(vi: "Tab", en: "Tab")
        case .custom: Bilingual(vi: "Tuỳ chỉnh", en: "Custom")
        }
    }

    public var literal: String? {
        switch self {
        case .none: ""
        case .colon: ":"
        case .comma: ","
        case .equalsSign: "="
        case .semicolon: ";"
        case .space: " "
        case .tab: "\t"
        case .custom: nil
        }
    }

    public static func preset(for delimiter: String, allowNone: Bool) -> DelimiterPreset {
        switch delimiter {
        case "" where allowNone: .none
        case ":": .colon
        case ",": .comma
        case "=": .equalsSign
        case ";": .semicolon
        case " ": .space
        case "\t": .tab
        default: .custom
        }
    }
}

/// Ký tự đặc biệt của Power Query (`#(tab)`, `#(cr)`, `#(lf)`, `#(cr)#(lf)`, `#(00A0)`).
public enum PQSpecialCharacter: String, CaseIterable, Sendable, Identifiable {
    case tab = "#(tab)"
    case cr = "#(cr)"
    case lf = "#(lf)"
    case crlf = "#(cr)#(lf)"
    case nbsp = "#(00A0)"

    public var id: String { rawValue }

    var title: Bilingual {
        switch self {
        case .tab: Bilingual(vi: "Tab", en: "Tab")
        case .cr: Bilingual(vi: "Về đầu dòng (CR)", en: "Carriage Return")
        case .lf: Bilingual(vi: "Xuống dòng (LF)", en: "Line Feed")
        case .crlf: Bilingual(vi: "Xuống dòng Windows (CRLF)", en: "Carriage Return and Line Feed")
        case .nbsp: Bilingual(vi: "Khoảng trắng không ngắt", en: "Non-breaking Space")
        }
    }

    /// Giải mã các ký tự đặc biệt `#(tab)`… sang chuỗi ký tự thực để đưa vào `StepFactory.quote`.
    public static func decode(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "#(cr)#(lf)", with: "\r\n")
            .replacingOccurrences(of: "#(tab)", with: "\t")
            .replacingOccurrences(of: "#(cr)", with: "\r")
            .replacingOccurrences(of: "#(lf)", with: "\n")
            .replacingOccurrences(of: "#(00A0)", with: "\u{00A0}")
    }
}

/// Tên cột mới duy nhất theo so sánh không phân biệt hoa thường (W0: `q` trùng `Q` → `q.1`, `JSON` → `JSON.1`).
public enum PQColumnNaming {
    public static func unique(_ base: String, existing: [String]) -> String {
        let taken = Set(existing.map { $0.lowercased() })
        if !taken.contains(base.lowercased()) { return base }
        var n = 1
        while taken.contains("\(base).\(n)".lowercased()) { n += 1 }
        return "\(base).\(n)"
    }
}

// MARK: - K3-02: Merge Columns

public struct MergeColumnsDialogModel: Sendable, Equatable {
    public var columns: [String]
    public var allColumns: [String]
    public var columnTypes: [String: DAXType]
    public var columnSourceTypes: [String: MSourceType]
    public var keepSourceColumns: Bool
    public var preset: DelimiterPreset = .none
    public var customSeparator: String = ""
    public var newColumnName: String = "Merged"

    public init(
        columns: [String],
        allColumns: [String],
        columnTypes: [String: DAXType] = [:],
        columnSourceTypes: [String: MSourceType] = [:],
        keepSourceColumns: Bool = false
    ) {
        self.columns = columns
        self.allColumns = allColumns
        self.columnTypes = columnTypes
        self.columnSourceTypes = columnSourceTypes
        self.keepSourceColumns = keepSourceColumns
    }

    public var resolvedSeparator: String {
        preset.literal ?? customSeparator
    }

    public var isValid: Bool {
        columns.count >= 2
    }

    public func command() -> StepCommand? {
        guard isValid else { return nil }
        let rawName = newColumnName.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = rawName.isEmpty ? "Merged" : rawName
        let occupied = keepSourceColumns
            ? allColumns
            : allColumns.filter { !columns.contains($0) }
        let finalName = PQColumnNaming.unique(baseName, existing: occupied)
        let nonText = columns.filter { col in
            let dax = columnTypes[col] ?? .string
            if dax != .string { return true }
            if let src = columnSourceTypes[col], src == .dateTimeZone || src == .binary { return true }
            return false
        }
        return .mergeColumns(
            columns: columns,
            separator: resolvedSeparator,
            outputName: finalName,
            nonTextColumns: nonText,
            keepSourceColumns: keepSourceColumns
        )
    }
}

struct MergeColumnsDialog: View {
    @State var model: MergeColumnsDialogModel
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Gộp cột", "Merge Columns"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            Text(bi("Chọn cách ghép các cột đã chọn thành một cột.", "Choose how to merge the selected columns into one column."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Dấu phân cách", "Separator"))
                    .font(DS.Typeface.bodySmall)
                Picker("", selection: $model.preset) {
                    ForEach(DelimiterPreset.mergeOrder) { preset in
                        Text(preset.title.localized).tag(preset)
                    }
                }
                .labelsHidden()
                .accessibilityIdentifier("bipro.pq.merge.separator")
            }

            if model.preset == .custom {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Dấu phân cách tuỳ chỉnh", "Custom separator"))
                        .font(DS.Typeface.bodySmall)
                    TextField(bi("Nhập dấu phân cách", "Enter custom separator"), text: $model.customSeparator)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("bipro.pq.merge.customSeparator")
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Tên cột mới (tuỳ chọn)", "New column name (optional)"))
                    .font(DS.Typeface.bodySmall)
                TextField("Merged", text: $model.newColumnName)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("bipro.pq.merge.newName")
            }

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("bipro.pq.merge.cancel")
                Button("OK") {
                    if let cmd = model.command() { onCommit(cmd) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.isValid)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.merge.ok")
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 340)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bipro.pq.dialog.mergeColumns")
    }
}

// MARK: - K3-05: Split Column by Delimiter (đủ tuỳ chọn Desktop 2.160 + REA)

public struct SplitByDelimiterDialogModel: Sendable, Equatable {
    public var column: String
    public var allColumns: [String]
    public var preset: DelimiterPreset
    public var customDelimiter: String
    public var position: SplitDelimiterPosition = .everyOccurrence
    public var target: SplitTarget = .columns
    public var columnCountText: String = ""
    public var quoteStyle: SplitQuoteStyle = .csv
    public var useSpecialCharacters: Bool = false
    /// Số cột tự động dò từ dữ liệu xem trước (REA `SplitColumnByDelimiterFormula`: mặc định 2 khi có ô lỗi hoặc < 2 phần).
    public var inferredColumnCount: Int

    public init(
        column: String,
        allColumns: [String],
        sampleValues: [String?] = [],
        sampleHasErrors: Bool = false
    ) {
        self.column = column
        self.allColumns = allColumns
        let suggested = Self.inferDelimiter(from: sampleValues)
        let p = DelimiterPreset.preset(for: suggested, allowNone: false)
        self.preset = p
        self.customDelimiter = p == .custom ? suggested : ""
        self.inferredColumnCount = Self.inferColumnCount(
            sampleValues: sampleValues,
            sampleHasErrors: sampleHasErrors,
            delimiter: suggested,
            quoteStyle: .csv
        )
    }

    public var resolvedDelimiter: String {
        let raw = preset.literal ?? customDelimiter
        return useSpecialCharacters ? PQSpecialCharacter.decode(raw) : raw
    }

    public mutating func insertSpecialCharacter(_ ch: PQSpecialCharacter) {
        if preset != .custom {
            customDelimiter = preset.literal ?? ""
            preset = .custom
        }
        useSpecialCharacters = true
        customDelimiter += ch.rawValue
    }

    /// Ước lượng dấu phân cách từ dữ liệu mẫu (khớp `DelimiterDetector` của Desktop).
    public static func inferDelimiter(from sampleValues: [String?]) -> String {
        let nonEmpty = sampleValues.compactMap { $0 }.filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else { return "," }
        let candidates = [",", ";", "\t", ":", "=", " ", "{"]
        for cand in candidates {
            if nonEmpty.contains(where: { $0.contains(cand) }) {
                return cand
            }
        }
        return ","
    }

    /// REA (`ev_a8019ff233f67b2b`): `List.Max({List.Max(List.Transform(List.FirstN(col, N), ...)), 2})`;
    /// nếu mẫu có lỗi ô, phép tính thất bại và rơi về mặc định `2`.
    public static func inferColumnCount(
        sampleValues: [String?],
        sampleHasErrors: Bool,
        delimiter: String,
        quoteStyle: SplitQuoteStyle
    ) -> Int {
        guard !sampleHasErrors, !delimiter.isEmpty else { return 2 }
        var maxParts = 2
        for item in sampleValues.prefix(50) {
            guard let text = item, !text.isEmpty else { continue }
            let count: Int
            if quoteStyle == .csv {
                count = csvPartCount(text, delimiter: delimiter)
            } else {
                count = text.components(separatedBy: delimiter).count
            }
            if count > maxParts { maxParts = count }
        }
        return max(2, maxParts)
    }

    private static func csvPartCount(_ input: String, delimiter: String) -> Int {
        guard !delimiter.isEmpty else { return 1 }
        let chars = Array(input)
        let delimChars = Array(delimiter)
        var inQuotes = false
        var parts = 1
        var i = 0
        while i < chars.count {
            if chars[i] == "\"" {
                if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                    i += 2; continue
                }
                inQuotes.toggle(); i += 1
            } else if !inQuotes && chars[i...].starts(with: delimChars) {
                parts += 1
                i += delimChars.count
            } else {
                i += 1
            }
        }
        return parts
    }

    public var isValid: Bool {
        guard !column.isEmpty, !resolvedDelimiter.isEmpty else { return false }
        if target == .columns && position == .everyOccurrence {
            let trimmed = columnCountText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                guard let n = Int(trimmed), n >= 1 else { return false }
            }
        }
        return true
    }

    public func command() -> StepCommand? {
        guard isValid else { return nil }
        let delim = resolvedDelimiter
        switch target {
        case .rows:
            return .splitByDelimiter(
                column: column,
                delimiter: delim,
                into: [],
                position: position,
                quoteStyle: quoteStyle,
                target: .rows
            )
        case .columns:
            let count: Int
            if position == .leftmost || position == .rightmost {
                count = 2
            } else {
                let trimmed = columnCountText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let explicit = Int(trimmed), explicit >= 1 {
                    count = explicit
                } else {
                    count = max(2, inferredColumnCount)
                }
            }
            let into = StepFactory.splitColumnNames(for: column, count: count, existing: allColumns)
            return .splitByDelimiter(
                column: column,
                delimiter: delim,
                into: into,
                position: position,
                quoteStyle: quoteStyle,
                target: .columns
            )
        }
    }
}

struct SplitByDelimiterDialog: View {
    @State var model: SplitByDelimiterDialogModel
    @State private var showAdvanced: Bool = false
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Tách cột theo dấu phân cách", "Split Column by Delimiter"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Chọn hoặc nhập dấu phân cách", "Select or enter delimiter"))
                    .font(DS.Typeface.bodySmall)
                Picker("", selection: $model.preset) {
                    ForEach(DelimiterPreset.splitOrder) { preset in
                        Text(preset.title.localized).tag(preset)
                    }
                }
                .labelsHidden()
                .accessibilityIdentifier("bipro.pq.split.delimiterPreset")

                if model.preset == .custom {
                    TextField(bi("Dấu phân cách tuỳ chỉnh", "Custom delimiter"), text: $model.customDelimiter)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("bipro.pq.split.customDelimiter")
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Tách tại", "Split at"))
                    .font(DS.Typeface.bodySmall)
                Picker("", selection: $model.position) {
                    Text(bi("Dấu phân cách trái nhất", "Left-most delimiter")).tag(SplitDelimiterPosition.leftmost)
                    Text(bi("Dấu phân cách phải nhất", "Right-most delimiter")).tag(SplitDelimiterPosition.rightmost)
                    Text(bi("Mỗi lần xuất hiện của dấu phân cách", "Each occurrence of the delimiter")).tag(SplitDelimiterPosition.everyOccurrence)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .accessibilityIdentifier("bipro.pq.split.position")
            }

            VStack(alignment: .leading, spacing: 8) {
                Button {
                    showAdvanced.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showAdvanced ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                            .frame(width: 12)
                        Text(bi("Tuỳ chọn nâng cao", "Advanced options"))
                            .font(DS.Typeface.bodySmall.weight(.medium))
                            .foregroundStyle(DS.Palette.label)
                        Spacer()
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.biPlain)
                .accessibilityIdentifier("bipro.pq.split.advanced")

                if showAdvanced {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 16) {
                            Text(bi("Tách thành", "Split into"))
                                .font(DS.Typeface.bodySmall)
                            Picker("", selection: $model.target) {
                                Text(bi("Cột", "Columns")).tag(SplitTarget.columns)
                                Text(bi("Dòng", "Rows")).tag(SplitTarget.rows)
                            }
                            .pickerStyle(.radioGroup)
                            .horizontalRadioGroupLayout()
                            .labelsHidden()
                            .accessibilityIdentifier("bipro.pq.split.target")
                        }

                        if model.target == .columns && model.position == .everyOccurrence {
                            HStack {
                                Text(bi("Số cột tách thành", "Number of columns to split into"))
                                    .font(DS.Typeface.bodySmall)
                                Spacer()
                                TextField("\(model.inferredColumnCount)", text: $model.columnCountText)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 72)
                                    .accessibilityIdentifier("bipro.pq.split.columnCount")
                            }
                        }

                        HStack {
                            Text(bi("Ký tự nháy", "Quote Character"))
                                .font(DS.Typeface.bodySmall)
                            Spacer()
                            Picker("", selection: $model.quoteStyle) {
                                Text(bi("Không có", "None")).tag(SplitQuoteStyle.none)
                                Text("\"").tag(SplitQuoteStyle.csv)
                            }
                            .labelsHidden()
                            .frame(width: 110)
                            .accessibilityIdentifier("bipro.pq.split.quoteStyle")
                        }

                        HStack {
                            Toggle(bi("Tách dùng ký tự đặc biệt", "Split using special characters"), isOn: $model.useSpecialCharacters)
                                .toggleStyle(.checkbox)
                                .accessibilityIdentifier("bipro.pq.split.useSpecial")
                            Spacer()
                            if model.useSpecialCharacters {
                                Menu(bi("Chèn ký tự đặc biệt", "Insert special character")) {
                                    ForEach(PQSpecialCharacter.allCases) { ch in
                                        Button(ch.title.localized) { model.insertSpecialCharacter(ch) }
                                    }
                                }
                                .menuStyle(.borderlessButton)
                                .biHover()
                                .fixedSize()
                                .accessibilityIdentifier("bipro.pq.split.insertSpecial")
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("OK") {
                    if let cmd = model.command() { onCommit(cmd) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.isValid)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.split.ok")
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 390)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bipro.pq.dialog.splitByDelimiter")
    }
}

// MARK: - K3-04: Add Prefix / Add Suffix

public struct AffixDialogModel: Sendable, Equatable {
    public var column: String
    public var allColumns: [String]
    public var isSuffix: Bool
    public var isAddColumn: Bool
    public var value: String = ""
    public var parameterNames: [String] = []
    public var alwaysAllowParameters: Bool = false
    public var useParameter: Bool = false
    public var selectedParameter: String = ""

    public init(
        column: String,
        allColumns: [String],
        isSuffix: Bool,
        isAddColumn: Bool,
        parameterNames: [String] = [],
        alwaysAllowParameters: Bool = false
    ) {
        self.column = column
        self.allColumns = allColumns
        self.isSuffix = isSuffix
        self.isAddColumn = isAddColumn
        self.parameterNames = parameterNames
        self.alwaysAllowParameters = alwaysAllowParameters
        self.selectedParameter = parameterNames.first ?? ""
    }

    public var showParameterToggle: Bool {
        alwaysAllowParameters || !parameterNames.isEmpty
    }

    public var isValid: Bool {
        guard !column.isEmpty else { return false }
        if showParameterToggle && useParameter {
            return !selectedParameter.isEmpty
        }
        return true
    }

    public func command() -> StepCommand? {
        guard isValid else { return nil }
        let output: ColumnOutput = isAddColumn
            ? .add(name: PQColumnNaming.unique(isSuffix ? "Suffix" : "Prefix", existing: allColumns))
            : .replace
        let isParam = showParameterToggle && useParameter
        let text = isParam ? selectedParameter : value
        return isSuffix
            ? .addSuffix(column: column, suffix: text, isParameter: isParam, output: output)
            : .addPrefix(column: column, prefix: text, isParameter: isParam, output: output)
    }
}

struct AffixDialog: View {
    @State var model: AffixDialogModel
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.isSuffix ? bi("Thêm hậu tố", "Suffix") : bi("Thêm tiền tố", "Prefix"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            Text(model.isSuffix
                 ? bi("Nhập văn bản cần thêm vào sau mỗi giá trị trong cột.", "Enter text to add after each value in the column.")
                 : bi("Nhập văn bản cần thêm vào trước mỗi giá trị trong cột.", "Enter text to add before each value in the column."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

            if model.showParameterToggle {
                Picker("", selection: $model.useParameter) {
                    Text(bi("Văn bản", "Text")).tag(false)
                    Text(bi("Tham số", "Parameter")).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("bipro.pq.affix.mode")
            }

            if model.showParameterToggle && model.useParameter {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Tham số", "Parameter"))
                        .font(DS.Typeface.bodySmall)
                    if model.parameterNames.isEmpty {
                        Text(bi("Chưa có tham số nào. Tạo trong Quản lý tham số.", "No parameters defined. Create one in Manage Parameters."))
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                    } else {
                        Picker("", selection: $model.selectedParameter) {
                            ForEach(model.parameterNames, id: \.self) { param in
                                Text(param).tag(param)
                            }
                        }
                        .labelsHidden()
                        .accessibilityIdentifier("bipro.pq.affix.parameter")
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Giá trị", "Value"))
                        .font(DS.Typeface.bodySmall)
                    TextField("", text: $model.value)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("bipro.pq.affix.value")
                }
            }

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("OK") {
                    if let cmd = model.command() { onCommit(cmd) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.isValid)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.affix.ok")
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 320)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bipro.pq.dialog.affix")
    }
}

// MARK: - K3-07: Add Index Column (Custom)

public struct IndexCustomDialogModel: Sendable, Equatable {
    public var startingIndexText: String = ""
    public var incrementText: String = ""

    public init(startingIndexText: String = "", incrementText: String = "") {
        self.startingIndexText = startingIndexText
        self.incrementText = incrementText
    }

    public var parsedStart: Int? {
        Int(startingIndexText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public var parsedStep: Int? {
        Int(incrementText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public var isValid: Bool {
        parsedStart != nil && parsedStep != nil
    }

    public func command() -> StepCommand? {
        guard let start = parsedStart, let step = parsedStep else { return nil }
        return .addIndexColumn(start: start, step: step)
    }
}

struct IndexCustomDialog: View {
    @State var model: IndexCustomDialogModel
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(bi("Thêm cột chỉ mục", "Add Index Column"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Chỉ mục bắt đầu", "Starting index"))
                    .font(DS.Typeface.bodySmall)
                TextField("", text: $model.startingIndexText)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("bipro.pq.index.start")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(bi("Bước nhảy", "Increment"))
                    .font(DS.Typeface.bodySmall)
                TextField("", text: $model.incrementText)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("bipro.pq.index.step")
            }

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("OK") {
                    if let cmd = model.command() { onCommit(cmd) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.isValid)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.index.ok")
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 300)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bipro.pq.dialog.indexCustom")
    }
}

// MARK: - K4-02, K4-03, K4-06: Hộp nhập hằng / cột cho Standard, Power, Round, Duration Scale

public enum NumericDialogKind: Sendable, Equatable {
    case arithmetic(NumberArithmetic)
    case power
    case round
    case durationScale(DurationScale)

    var title: Bilingual {
        switch self {
        case .arithmetic(let op):
            switch op {
            case .add: Bilingual(vi: "Cộng", en: "Add")
            case .subtract: Bilingual(vi: "Trừ", en: "Subtract")
            case .multiply: Bilingual(vi: "Nhân", en: "Multiply")
            case .divide: Bilingual(vi: "Chia", en: "Divide")
            case .integerDivide: Bilingual(vi: "Chia lấy nguyên", en: "Integer-Divide")
            case .modulo: Bilingual(vi: "Chia lấy dư", en: "Modulo")
            case .percentage: Bilingual(vi: "Phần trăm", en: "Percentage")
            case .percentOf: Bilingual(vi: "Phần trăm của", en: "Percent Of")
            }
        case .power: Bilingual(vi: "Luỹ thừa", en: "Power")
        case .round: Bilingual(vi: "Làm tròn", en: "Round")
        case .durationScale(let op):
            op == .multiply ? Bilingual(vi: "Nhân khoảng thời gian", en: "Multiply") : Bilingual(vi: "Chia khoảng thời gian", en: "Divide")
        }
    }

    var fieldLabel: Bilingual {
        switch self {
        case .power: Bilingual(vi: "Số mũ", en: "Power")
        case .round: Bilingual(vi: "Số chữ số thập phân", en: "Decimal Places")
        default: Bilingual(vi: "Giá trị", en: "Value")
        }
    }

    public var requiresInteger: Bool {
        if case .round = self { return true }
        return false
    }

    public var supportsColumnOperand: Bool {
        switch self {
        case .arithmetic, .power: return true
        case .round, .durationScale: return false
        }
    }
}

public enum OperandInputMode: String, Sendable, Equatable, CaseIterable {
    case constant
    case column
    case parameter
}

public struct NumericOperandDialogModel: Sendable, Equatable {
    public var kind: NumericDialogKind
    public var column: String
    public var columns: [String]
    public var allColumns: [String]
    public var numericColumns: [String]
    public var isAddColumn: Bool
    public var parameterNames: [String] = []
    public var alwaysAllowParameters: Bool = false
    public var mode: OperandInputMode = .constant
    public var valueText: String = ""
    public var selectedOperandColumn: String
    public var selectedParameter: String

    public init(
        kind: NumericDialogKind,
        column: String,
        columns: [String]? = nil,
        allColumns: [String],
        numericColumns: [String] = [],
        isAddColumn: Bool,
        parameterNames: [String] = [],
        alwaysAllowParameters: Bool = false
    ) {
        self.kind = kind
        self.column = column
        self.columns = columns ?? [column]
        self.allColumns = allColumns
        self.numericColumns = numericColumns
        self.isAddColumn = isAddColumn
        self.parameterNames = parameterNames
        self.alwaysAllowParameters = alwaysAllowParameters
        self.selectedOperandColumn = numericColumns.first { $0 != column } ?? numericColumns.first ?? ""
        self.selectedParameter = parameterNames.first ?? ""
    }

    public var canUseColumnMode: Bool {
        isAddColumn && kind.supportsColumnOperand && !numericColumns.isEmpty
    }

    public var canUseParameterMode: Bool {
        alwaysAllowParameters || !parameterNames.isEmpty
    }

    public var showModePicker: Bool {
        canUseColumnMode || canUseParameterMode
    }

    public var isValid: Bool {
        guard !column.isEmpty else { return false }
        if canUseColumnMode && mode == .column {
            return !selectedOperandColumn.isEmpty
        }
        if canUseParameterMode && mode == .parameter {
            return !selectedParameter.isEmpty
        }
        let trimmed = valueText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if kind.requiresInteger {
            return Int(trimmed) != nil
        }
        guard let d = Double(trimmed), d.isFinite else { return false }
        return true
    }

    public func command() -> StepCommand? {
        guard isValid else { return nil }
        let trimmed = valueText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .arithmetic(let op):
            let operand: NumberOperand
            if canUseColumnMode && mode == .column {
                operand = .column(selectedOperandColumn)
            } else if canUseParameterMode && mode == .parameter {
                operand = .parameter(selectedParameter)
            } else if let d = Double(trimmed), d.isFinite {
                operand = .constant(d)
            } else {
                return nil
            }
            let output: ColumnOutput = isAddColumn
                ? .add(name: PQColumnNaming.unique(op.defaultColumnName, existing: allColumns))
                : .replace
            return .numberArithmetic(column: column, operation: op, operands: [operand], output: output)

        case .power:
            let operand: NumberOperand
            if canUseColumnMode && mode == .column {
                operand = .column(selectedOperandColumn)
            } else if canUseParameterMode && mode == .parameter {
                operand = .parameter(selectedParameter)
            } else if let d = Double(trimmed), d.isFinite {
                operand = .constant(d)
            } else {
                return nil
            }
            let output: ColumnOutput = isAddColumn
                ? .add(name: PQColumnNaming.unique(NumberUnaryOperation.power(operand).defaultColumnName, existing: allColumns))
                : .replace
            return .numberUnary(columns: isAddColumn ? [column] : columns, operation: .power(operand), output: output)

        case .round:
            if canUseParameterMode && mode == .parameter {
                let op = NumberUnaryOperation.roundBy(.parameter(selectedParameter))
                let output: ColumnOutput = isAddColumn
                    ? .add(name: PQColumnNaming.unique(op.defaultColumnName, existing: allColumns))
                    : .replace
                return .numberUnary(columns: isAddColumn ? [column] : columns, operation: op, output: output)
            }
            guard let digits = Int(trimmed) else { return nil }
            let output: ColumnOutput = isAddColumn
                ? .add(name: PQColumnNaming.unique(NumberUnaryOperation.round(digits: digits).defaultColumnName, existing: allColumns))
                : .replace
            return .numberUnary(columns: isAddColumn ? [column] : columns, operation: .round(digits: digits), output: output)

        case .durationScale(let op):
            let output: ColumnOutput = isAddColumn
                ? .add(name: PQColumnNaming.unique(op.defaultColumnName, existing: allColumns))
                : .replace
            if canUseParameterMode && mode == .parameter {
                return .scaleDuration(column: column, operation: op, factor: 1, factorParameter: selectedParameter, output: output)
            }
            guard let factor = Double(trimmed), factor.isFinite else { return nil }
            return .scaleDuration(column: column, operation: op, factor: factor, output: output)
        }
    }
}

struct NumericOperandDialog: View {
    @State var model: NumericOperandDialogModel
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.kind.title.localized)
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)

            if model.showModePicker {
                Picker("", selection: $model.mode) {
                    Text(bi("Giá trị", "Value")).tag(OperandInputMode.constant)
                    if model.canUseColumnMode {
                        Text(bi("Cột", "Column")).tag(OperandInputMode.column)
                    }
                    if model.canUseParameterMode {
                        Text(bi("Tham số", "Parameter")).tag(OperandInputMode.parameter)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("bipro.pq.numeric.mode")
            }

            if model.canUseColumnMode && model.mode == .column {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Cột", "Column"))
                        .font(DS.Typeface.bodySmall)
                    Picker("", selection: $model.selectedOperandColumn) {
                        ForEach(model.numericColumns, id: \.self) { col in
                            Text(col).tag(col)
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("bipro.pq.numeric.column")
                }
            } else if model.canUseParameterMode && model.mode == .parameter {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bi("Tham số", "Parameter"))
                        .font(DS.Typeface.bodySmall)
                    if model.parameterNames.isEmpty {
                        Text(bi("Chưa có tham số nào. Tạo trong Quản lý tham số.", "No parameters defined. Create one in Manage Parameters."))
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                    } else {
                        Picker("", selection: $model.selectedParameter) {
                            ForEach(model.parameterNames, id: \.self) { param in
                                Text(param).tag(param)
                            }
                        }
                        .labelsHidden()
                        .accessibilityIdentifier("bipro.pq.numeric.parameter")
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.kind.fieldLabel.localized)
                        .font(DS.Typeface.bodySmall)
                    TextField("", text: $model.valueText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("bipro.pq.numeric.value")
                }
            }

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel"), action: onCancel)
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("OK") {
                    if let cmd = model.command() { onCommit(cmd) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.isValid)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.numeric.ok")
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 340)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bipro.pq.dialog.numericOperand")
    }
}
