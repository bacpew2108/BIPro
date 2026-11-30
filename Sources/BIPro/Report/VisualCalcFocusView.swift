// Phase L Đợt 5 (L5-02): Chế độ chỉnh sửa Visual Calculations chia đôi (visual + thanh công thức + bảng kiểm tra).
import PBIXKit
import SwiftUI

struct VisualCalcFocusView: View {
    @Bindable var state: DocumentState
    let visual: ReportVisual
    let onDismiss: () -> Void

    @State private var calcName: String = "Running sum"
    @State private var formulaText: String = ""
    @State private var previewValues: [Double?] = []
    @State private var previewColumns: [String] = []
    @State private var errorMessage: String?

    private var existingCalcs: [VisualCalculationSpec] {
        VisualCalculationSpec.loadAll(from: visual)
    }

    private var availableFields: [String] {
        visual.fields.map { $0.displayName ?? $0.property }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(bi("Phép tính trên visual (Visual calculations)", "Visual calculations"))
                        .font(DS.Typeface.headlineMedium)
                        .foregroundStyle(DS.Palette.label)
                    Text(bi("Tính trực tiếp trên ma trận kết quả của visual mà không sửa mô hình.", "Evaluates directly on the visual's data matrix without altering the semantic model."))
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                }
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

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    TextField(bi("Tên phép tính", "Calculation name"), text: $calcName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 190)

                    Menu(bi("Mẫu hàm cửa sổ ▾", "Templates ▾")) {
                        let sample = availableFields.first ?? "Value"
                        Button("Running sum") {
                            calcName = "Running sum"
                            formulaText = "RUNNINGSUM([\(sample)])"
                        }
                        Button("Moving average (3)") {
                            calcName = "Moving avg"
                            formulaText = "MOVINGAVERAGE([\(sample)], 3)"
                        }
                        Button("Change vs previous") {
                            calcName = "Vs previous"
                            formulaText = "[\(sample)] - PREVIOUS([\(sample)])"
                        }
                        Button("Percent of parent (COLLAPSE)") {
                            calcName = "% of parent"
                            formulaText = "DIVIDE([\(sample)], COLLAPSE([\(sample)]))"
                        }
                        Button("Range sum (3)") {
                            calcName = "Range sum"
                            formulaText = "RANGE([\(sample)], 2)"
                        }
                    }
                    .menuStyle(.borderlessButton).biHover()
                    .fixedSize()

                    Spacer()

                    Button(bi("Kiểm thử công thức", "Evaluate preview")) {
                        evaluatePreview()
                    }
                    .controlSize(.small)

                    Button(bi("Lưu phép tính", "Commit")) {
                        commitCalculation()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(calcName.trimmingCharacters(in: .whitespaces).isEmpty || formulaText.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("bipro.visualCalc.commit")
                }

                TextField(bi("Ví dụ: RUNNINGSUM([Total Sales])", "e.g. RUNNINGSUM([Total Sales])"), text: $formulaText)
                    .font(.system(size: 12.5, design: .monospaced))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("bipro.visualCalc.formula")

                if let errorMessage {
                    Text(errorMessage)
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.danger)
                }

                HStack(alignment: .top, spacing: 12) {
                    // Danh sách Visual Calculations đã gắn vào visual
                    VStack(alignment: .leading, spacing: 6) {
                        Text(bi("Phép tính đã tạo (\(existingCalcs.count))", "Saved calculations (\(existingCalcs.count))"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 4) {
                                if existingCalcs.isEmpty {
                                    Text(bi("Chưa có phép tính nào trên visual này.", "No visual calculations yet."))
                                        .font(DS.Typeface.bodySmall)
                                        .foregroundStyle(DS.Palette.secondaryLabel)
                                        .padding(8)
                                } else {
                                    ForEach(existingCalcs) { item in
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.name).font(.system(size: 12, weight: .semibold))
                                                Text(item.expression)
                                                    .font(.system(size: 11, design: .monospaced))
                                                    .foregroundStyle(DS.Palette.secondaryLabel)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Button {
                                                calcName = item.name
                                                formulaText = item.expression
                                                evaluatePreview()
                                            } label: {
                                                Image(systemName: "pencil").font(.system(size: 11))
                                            }
                                            .buttonStyle(.plain).biHover()
                                            Button {
                                                removeCalculation(id: item.id)
                                            } label: {
                                                Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(DS.Palette.danger)
                                            }
                                            .buttonStyle(.plain).biHover()
                                        }
                                        .padding(6)
                                        .background(RoundedRectangle(cornerRadius: 5).fill(DS.Palette.chrome))
                                    }
                                }
                            }
                            .padding(4)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator, lineWidth: 0.7))
                    }
                    .frame(width: 250)

                    // Bảng kết quả kiểm tra
                    VStack(alignment: .leading, spacing: 6) {
                        Text(bi("Xem trước kết quả (\(previewValues.count) dòng)", "Result preview (\(previewValues.count) rows)"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                if previewValues.isEmpty {
                                    Text(bi("Bấm \"Kiểm thử công thức\" để xem kết quả theo từng dòng ma trận.", "Click \"Evaluate preview\" to inspect row-by-row results."))
                                        .font(DS.Typeface.bodySmall)
                                        .foregroundStyle(DS.Palette.secondaryLabel)
                                        .padding(8)
                                } else {
                                    ForEach(Array(previewValues.enumerated()), id: \.offset) { idx, val in
                                        HStack {
                                            Text("#\(idx + 1)")
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(DS.Palette.secondaryLabel)
                                                .frame(width: 36, alignment: .leading)
                                            Text(val.map { String(format: "%.4g", $0) } ?? "BLANK")
                                                .font(.system(size: 11.5, design: .monospaced))
                                                .foregroundStyle(DS.Palette.label)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                    }
                                }
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.separator, lineWidth: 0.7))
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(height: 220)
            }
            .padding(16)
        }
        .frame(width: 660, height: 420)
        .background(DS.Palette.canvas)
        .onAppear {
            if formulaText.isEmpty, let first = availableFields.first {
                formulaText = "RUNNINGSUM([\(first)])"
            }
        }
    }

    private func buildSampleMatrix() -> VisualCalculationMatrix {
        let cols = availableFields.isEmpty ? ["Value"] : availableFields
        let sampleRows: [[Double?]] = [
            Array(repeating: 100, count: cols.count),
            Array(repeating: 150, count: cols.count),
            Array(repeating: 200, count: cols.count),
            Array(repeating: 120, count: cols.count),
        ]
        return VisualCalculationMatrix(columns: cols, rows: sampleRows)
    }

    private func evaluatePreview() {
        errorMessage = nil
        let spec = VisualCalculationSpec(name: calcName, expression: formulaText)
        do {
            let matrix = buildSampleMatrix()
            previewColumns = matrix.columns
            previewValues = try VisualCalculationEvaluator.evaluate(spec, on: matrix)
        } catch {
            errorMessage = error.localizedDescription
            previewValues = []
        }
    }

    private func commitCalculation() {
        errorMessage = nil
        let spec = VisualCalculationSpec(
            name: calcName.trimmingCharacters(in: .whitespacesAndNewlines),
            expression: formulaText.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        do {
            _ = try VisualCalculationEvaluator.evaluate(spec, on: buildSampleMatrix())
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        var list = existingCalcs
        if let idx = list.firstIndex(where: { $0.name.caseInsensitiveCompare(spec.name) == .orderedSame }) {
            list[idx] = spec
        } else {
            list.append(spec)
        }
        state.layout.setVisualAnnotation(
            name: VisualCalculationSpec.annotationName,
            value: VisualCalculationSpec.encodeAnnotationJSON(list),
            dropLegacyObjectKey: VisualCalculationSpec.pbirObjectName,
            visual: visual.id
        )
        evaluatePreview()
    }

    private func removeCalculation(id: String) {
        let updated = existingCalcs.filter { $0.id != id }
        state.layout.setVisualAnnotation(
            name: VisualCalculationSpec.annotationName,
            value: VisualCalculationSpec.encodeAnnotationJSON(updated),
            dropLegacyObjectKey: VisualCalculationSpec.pbirObjectName,
            visual: visual.id
        )
    }
}
