// Phase L Đợt 5 (L5-01): Hộp thoại Insert ▸ Add a sparkline cho Table/Matrix.
import PBIXKit
import SwiftUI

struct AddSparklineSheet: View {
    @Bindable var state: DocumentState
    let visual: ReportVisual
    let onDismiss: () -> Void

    @State private var selectedYKey: String = ""
    @State private var aggregation: String = "sum"
    @State private var selectedXKey: String = ""
    @State private var chartType: SparklineChartType = .line
    @State private var colorHex: String = "#118DFF"
    @State private var highlightMin: Bool = true
    @State private var highlightMax: Bool = true
    @State private var highlightFirst: Bool = false
    @State private var highlightLast: Bool = false
    @State private var errorMessage: String?

    private struct FieldOption: Identifiable, Hashable {
        var id: String { "\(table)\u{0}\(field)\u{0}\(isMeasure)" }
        let table: String
        let field: String
        let isMeasure: Bool
        var label: String { "\(table)[\(field)]" }
    }

    private var existing: [SparklineSpec] {
        SparklineSpec.loadAll(from: visual)
    }

    private var yOptions: [FieldOption] {
        guard let meta = state.workspace.metadata else { return [] }
        var out: [FieldOption] = []
        for t in meta.userTables where !t.isHidden {
            for m in meta.measures where m.tableName == t.name && !m.isHidden {
                out.append(FieldOption(table: t.name, field: m.name, isMeasure: true))
            }
            for c in meta.columns where c.tableName == t.name && c.kind != .rowNumber && !c.isHidden && c.dataType.isNumeric {
                out.append(FieldOption(table: t.name, field: c.name, isMeasure: false))
            }
        }
        return out
    }

    private var xOptions: [FieldOption] {
        guard let meta = state.workspace.metadata else { return [] }
        var out: [FieldOption] = []
        for t in meta.userTables where !t.isHidden {
            for c in meta.columns where c.tableName == t.name && c.kind != .rowNumber && !c.isHidden {
                out.append(FieldOption(table: t.name, field: c.name, isMeasure: false))
            }
        }
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(bi("Thêm biểu đồ thu nhỏ (Add a sparkline)", "Add a sparkline"))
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
                HStack {
                    Text(bi("Trục Y (giá trị)", "Y-axis"))
                        .font(.system(size: 12))
                        .frame(width: 120, alignment: .leading)
                    Picker("", selection: $selectedYKey) {
                        ForEach(yOptions) { opt in
                            Text(opt.label).tag(opt.id)
                        }
                    }
                    .labelsHidden()
                }

                HStack {
                    Text(bi("Phép gộp", "Summarization"))
                        .font(.system(size: 12))
                        .frame(width: 120, alignment: .leading)
                    Picker("", selection: $aggregation) {
                        Text(bi("Tổng (Sum)", "Sum")).tag("sum")
                        Text(bi("Trung bình (Avg)", "Average")).tag("average")
                        Text(bi("Đếm (Count)", "Count")).tag("count")
                        Text(bi("Nhỏ nhất (Min)", "Min")).tag("min")
                        Text(bi("Lớn nhất (Max)", "Max")).tag("max")
                    }
                    .labelsHidden()
                    .frame(width: 180)
                }

                HStack {
                    Text(bi("Trục X (chuỗi)", "X-axis"))
                        .font(.system(size: 12))
                        .frame(width: 120, alignment: .leading)
                    Picker("", selection: $selectedXKey) {
                        ForEach(xOptions) { opt in
                            Text(opt.label).tag(opt.id)
                        }
                    }
                    .labelsHidden()
                }

                HStack {
                    Text(bi("Kiểu biểu đồ", "Chart type"))
                        .font(.system(size: 12))
                        .frame(width: 120, alignment: .leading)
                    Picker("", selection: $chartType) {
                        Text(bi("Đường (Line)", "Line")).tag(SparklineChartType.line)
                        Text(bi("Cột (Column)", "Column")).tag(SparklineChartType.column)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 220)
                }

                HStack(spacing: 12) {
                    Text(bi("Đánh dấu điểm", "Markers"))
                        .font(.system(size: 12))
                        .frame(width: 120, alignment: .leading)
                    Toggle("Min", isOn: $highlightMin).toggleStyle(.checkbox)
                    Toggle("Max", isOn: $highlightMax).toggleStyle(.checkbox)
                    Toggle("First", isOn: $highlightFirst).toggleStyle(.checkbox)
                    Toggle("Last", isOn: $highlightLast).toggleStyle(.checkbox)
                }

                if !existing.isEmpty {
                    Divider()
                    Text(bi("Sparkline hiện có (\(existing.count)/\(SparklineSpec.maxPerVisual))", "Existing sparklines (\(existing.count)/\(SparklineSpec.maxPerVisual))"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    ForEach(existing) { sp in
                        HStack {
                            SparklineMiniChartView(values: [12, 18, 10, 24, 19, 28], spec: sp)
                            Text(sp.displayTitle).font(.system(size: 12))
                            Spacer()
                            Button {
                                removeSparkline(id: sp.id)
                            } label: {
                                Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(DS.Palette.danger)
                            }
                            .buttonStyle(.plain).biHover()
                        }
                    }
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
                Button(bi("Tạo sparkline", "Create")) {
                    createSparkline()
                }
                .buttonStyle(.borderedProminent)
                .disabled(existing.count >= SparklineSpec.maxPerVisual || selectedYKey.isEmpty || selectedXKey.isEmpty)
                .accessibilityIdentifier("bipro.dialog.sparkline.ok")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(width: 500)
        .background(DS.Palette.canvas)
        .onAppear {
            selectedYKey = yOptions.first?.id ?? ""
            selectedXKey = xOptions.first?.id ?? ""
        }
    }

    private func createSparkline() {
        errorMessage = nil
        var list = existing
        guard list.count < SparklineSpec.maxPerVisual else {
            errorMessage = bi("Mỗi visual chỉ hỗ trợ tối đa \(SparklineSpec.maxPerVisual) sparkline.", "Each visual supports at most \(SparklineSpec.maxPerVisual) sparklines.")
            return
        }
        guard let yOpt = yOptions.first(where: { $0.id == selectedYKey }),
              let xOpt = xOptions.first(where: { $0.id == selectedXKey }) else {
            errorMessage = bi("Hãy chọn đầy đủ trường trục Y và trục X.", "Choose both Y-axis and X-axis fields.")
            return
        }
        var markers: [SparklineMarker] = []
        if highlightMin { markers.append(.min) }
        if highlightMax { markers.append(.max) }
        if highlightFirst { markers.append(.first) }
        if highlightLast { markers.append(.last) }

        let spec = SparklineSpec(
            yTable: yOpt.table,
            yField: yOpt.field,
            yIsMeasure: yOpt.isMeasure,
            aggregation: aggregation,
            xTable: xOpt.table,
            xField: xOpt.field,
            chartType: chartType,
            colorHex: colorHex,
            highlightPoints: markers
        )
        list.append(spec)
        state.layout.setVisualAnnotation(
            name: SparklineSpec.annotationName,
            value: SparklineSpec.encodeAnnotationJSON(list),
            dropLegacyObjectKey: SparklineSpec.pbirObjectName,
            visual: visual.id
        )
        onDismiss()
    }

    private func removeSparkline(id: String) {
        let updated = existing.filter { $0.id != id }
        state.layout.setVisualAnnotation(
            name: SparklineSpec.annotationName,
            value: SparklineSpec.encodeAnnotationJSON(updated),
            dropLegacyObjectKey: SparklineSpec.pbirObjectName,
            visual: visual.id
        )
    }
}
