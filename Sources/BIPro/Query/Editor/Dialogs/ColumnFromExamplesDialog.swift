// Phase K5-04: Column From Examples dialog (From All Columns / From Selection).

import ColumnStore
import Foundation
import MEngine
import SwiftUI

struct ColumnFromExamplesDialog: View {
    let state: QueryEditorState
    let sourceColumns: [String]
    let fromSelectionOnly: Bool
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void

    @State private var columnName: String = "Merged"
    @State private var exampleTexts: [Int: String] = [:]
    @State private var suggestedFormula: String? = nil
    @State private var statusMessage: String? = nil
    @State private var isSynthesizing: Bool = false
    @State private var synthesisTask: Task<Void, Never>? = nil

    private var previewRows: [Int] {
        guard let table = state.preview else { return [] }
        return Array(0..<min(table.rowCount, 12))
    }

    private var displayedSourceColumns: [String] {
        guard let table = state.preview else { return [] }
        if fromSelectionOnly && !sourceColumns.isEmpty {
            return sourceColumns.filter { table.index(ofColumn: $0) != nil }
        }
        return Array(table.columns.prefix(5).map(\.name))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(fromSelectionOnly
                     ? bi("Cột từ ví dụ (Cột đã chọn)", "Column From Examples (From Selection)")
                     : bi("Cột từ ví dụ (Mọi cột)", "Column From Examples (From All Columns)"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            HStack(spacing: 8) {
                Text(bi("Tên cột mới", "New column name"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                TextField("Merged", text: $columnName)
                    .textFieldStyle(.roundedBorder)
                    .font(DS.Typeface.body)
                    .frame(width: 220)
                    .accessibilityIdentifier("bipro.pq.fromExamples.name")
                Spacer()
            }

            // Formula preview bar
            HStack(spacing: 6) {
                Text("fx")
                    .font(DS.Typeface.mono)
                    .foregroundStyle(DS.Palette.accent)
                if isSynthesizing {
                    ProgressView().controlSize(.small)
                    Text(bi("Đang tìm công thức M…", "Inferring M formula…"))
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                } else if let formula = suggestedFormula {
                    Text(formula)
                        .font(DS.Typeface.mono)
                        .foregroundStyle(DS.Palette.label)
                        .lineLimit(2)
                        .accessibilityIdentifier("bipro.pq.fromExamples.formula")
                } else {
                    Text(statusMessage ?? bi("Nhập ít nhất một ví dụ ở cột bên phải để gợi ý công thức M.", "Type at least one example in the right column to infer an M formula."))
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(statusMessage == nil ? DS.Palette.tertiaryLabel : DS.Palette.warning)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))

            // Preview rows + Example input column
            ScrollView([.vertical, .horizontal]) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("#").frame(width: 26, alignment: .trailing).foregroundStyle(DS.Palette.tertiaryLabel)
                        ForEach(displayedSourceColumns, id: \.self) { col in
                            Text(col)
                                .font(DS.Typeface.headlineSmall)
                                .frame(width: 115, alignment: .leading)
                                .lineLimit(1)
                        }
                        Text(columnName.isEmpty ? bi("Ví dụ", "Example") : columnName)
                            .font(DS.Typeface.headlineSmall)
                            .foregroundStyle(DS.Palette.accent)
                            .frame(width: 170, alignment: .leading)
                    }
                    .padding(.vertical, 4)

                    Divider()

                    ForEach(previewRows, id: \.self) { row in
                        HStack(spacing: 4) {
                            Text("\(row + 1)")
                                .font(DS.Typeface.mono)
                                .foregroundStyle(DS.Palette.tertiaryLabel)
                                .frame(width: 26, alignment: .trailing)

                            ForEach(displayedSourceColumns, id: \.self) { col in
                                Text(cellDisplay(row: row, column: col))
                                    .font(DS.Typeface.bodySmall)
                                    .foregroundStyle(DS.Palette.label)
                                    .frame(width: 115, alignment: .leading)
                                    .lineLimit(1)
                            }

                            TextField(bi("Nhập ví dụ…", "Type example…"), text: Binding(
                                get: { exampleTexts[row] ?? "" },
                                set: { newVal in
                                    exampleTexts[row] = newVal
                                    scheduleSynthesis()
                                }
                            ))
                            .textFieldStyle(.roundedBorder)
                            .font(DS.Typeface.bodySmall)
                            .frame(width: 170)
                            .accessibilityIdentifier("bipro.pq.fromExamples.row.\(row)")
                        }
                    }
                }
                .padding(6)
            }
            .frame(minHeight: 180, maxHeight: 280)
            .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel")) {
                    synthesisTask?.cancel()
                    onCancel()
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)

                Button(bi("OK", "OK")) {
                    guard let formula = suggestedFormula else { return }
                    let name = columnName.trimmingCharacters(in: .whitespacesAndNewlines)
                    onCommit(.addCustomColumn(name: name.isEmpty ? "Custom" : name, formula: formula))
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(suggestedFormula == nil || columnName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("bipro.pq.fromExamples.ok")
            }
        }
        .padding(18)
        .frame(width: 680)
        .background(DS.Palette.chrome)
        .onDisappear { synthesisTask?.cancel() }
    }

    private func cellDisplay(row: Int, column: String) -> String {
        guard let table = state.preview, let idx = table.index(ofColumn: column) else { return "" }
        return NavigatorFormat.cell(table.value(row: row, column: idx))
    }

    private func scheduleSynthesis() {
        synthesisTask?.cancel()
        let pairs: [ColumnExample] = exampleTexts
            .sorted { $0.key < $1.key }
            .compactMap { row, text in
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }
                return ColumnExample(row: row, result: .text(text))
            }
        guard !pairs.isEmpty else {
            suggestedFormula = nil
            statusMessage = nil
            isSynthesizing = false
            return
        }
        let targetCols = fromSelectionOnly ? sourceColumns : []
        isSynthesizing = true
        synthesisTask = Task { @MainActor in
            let result = await state.suggestFromExamples(columns: targetCols, examples: pairs)
            guard !Task.isCancelled else { return }
            isSynthesizing = false
            suggestedFormula = result
            if result == nil {
                statusMessage = bi("Không suy ra được công thức M duy nhất từ các ví dụ đã nhập.", "Could not infer a unique M formula from these examples.")
            } else {
                statusMessage = nil
            }
        }
    }
}
