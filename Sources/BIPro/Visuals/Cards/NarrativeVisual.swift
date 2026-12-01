// Phase L Đợt 5 (L5-04): Visual Narrative ngoại tuyến — tự sinh tóm tắt song ngữ & chèn Dynamic value DAX.
import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

public enum NarrativeBlock: Identifiable, Codable, Hashable, Sendable {
    case text(id: String, content: String)
    case dynamicValue(id: String, name: String, daxExpression: String, formatString: String?)

    public var id: String {
        switch self {
        case .text(let id, _), .dynamicValue(let id, _, _, _): return id
        }
    }
}

public struct NarrativeSpec: Codable, Hashable, Sendable {
    public static let annotationName = "BIPro_Narrative"
    public static let pbirObjectName = "narrative"

    public var blocks: [NarrativeBlock]

    public init(blocks: [NarrativeBlock] = []) {
        self.blocks = blocks
    }

    public func encodedJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func load(from visual: ReportVisual) -> NarrativeSpec {
        if let raw = visual.annotations[annotationName],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(NarrativeSpec.self, from: data) {
            return decoded
        }
        return load(from: visual.objects)
    }

    public static func load(from objects: ObjectProperties) -> NarrativeSpec {
        guard case .array(let entries)? = objects.json[pbirObjectName],
              let raw = entries.first?["properties"]?["spec"]?["expr"]?["Literal"]?["Value"]?.string else {
            return NarrativeSpec()
        }
        var s = raw
        if s.hasPrefix("'"), s.hasSuffix("'"), s.count >= 2 {
            s = String(s.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        guard let data = s.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(NarrativeSpec.self, from: data) else {
            return NarrativeSpec()
        }
        return decoded
    }

    public static func encodePBIRArrayJSON(_ spec: NarrativeSpec) -> String? {
        guard let data = try? JSONEncoder().encode(spec),
              let json = String(data: data, encoding: .utf8) else { return nil }
        let escaped = json.replacingOccurrences(of: "'", with: "''")
        let entries: [[String: Any]] = [[
            "properties": [
                "spec": ["expr": ["Literal": ["Value": "'\(escaped)'"]]],
            ],
        ]]
        guard let out = try? JSONSerialization.data(withJSONObject: entries, options: [.sortedKeys]),
              let text = String(data: out, encoding: .utf8) else { return nil }
        return text
    }

    /// Sinh đoạn tóm tắt thống kê song ngữ tự động từ danh sách chỉ số của báo cáo.
    public static func generateAutoSummary(
        pageTitle: String,
        metrics: [(name: String, value: Double)],
        language: ResolvedLanguage
    ) -> String {
        guard !metrics.isEmpty else {
            return language == .vi
                ? "Trang «\(pageTitle)» hiện chưa có chỉ số đo lường nào để tóm tắt."
                : "Page «\(pageTitle)» currently has no numeric metrics to summarize."
        }
        let sorted = metrics.sorted { abs($0.value) > abs($1.value) }
        let top = sorted[0]
        let topText = NumberDisplay.text(DataCell(.double(top.value)))
        if metrics.count == 1 {
            return language == .vi
                ? "Trên trang «\(pageTitle)», chỉ số \(top.name) đạt \(topText)."
                : "On page «\(pageTitle)», \(top.name) is \(topText)."
        }
        let second = sorted[1]
        let secondText = NumberDisplay.text(DataCell(.double(second.value)))
        return language == .vi
            ? "Tổng quan trang «\(pageTitle)» (\(metrics.count) chỉ số): \(top.name) đạt \(topText), trong khi \(second.name) đạt \(secondText)."
            : "Summary for «\(pageTitle)» (\(metrics.count) metrics): \(top.name) is \(topText), while \(second.name) is \(secondText)."
    }

    /// Đánh giá một Dynamic value (biểu thức DAX đơn trị) theo bộ lọc hiện tại.
    static func evaluateDynamicValue(expression: String, engine: DAXEngine, filters: [QueryFilter] = []) async -> String {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "—" }
        let query: String
        if filters.isEmpty {
            query = "EVALUATE ROW(\"__V\", \(trimmed))"
        } else {
            let names = DAXQueryBuilder.filterNames(count: filters.count)
            let vars = zip(names, filters).map { "\tVAR \($0) = \($1.tableExpression)" }.joined(separator: "\n")
            let args = (names + ["\"__V\", \(trimmed)"]).joined(separator: ", ")
            query = "DEFINE\n\(vars)\nEVALUATE SUMMARIZECOLUMNS(\(args))"
        }
        guard let result = try? await engine.execute(query),
              let val = result.tables.first?.rows.first?.first else {
            return "—"
        }
        switch val {
        case .blank: return "BLANK"
        case .string(let s): return s
        default: return NumberDisplay.text(DataCell(val))
        }
    }
}

/// Visual Narrative hiển thị trên Report canvas với tóm tắt tự động + Dynamic values DAX.
struct NarrativeVisualView: View {
    let workspace: Workspace
    let page: ReportPage
    let visual: ReportVisual
    let interaction: ReportInteraction
    let onSaveSpec: ((NarrativeSpec) -> Void)?

    @State private var evaluatedValues: [String: String] = [:]
    @State private var autoSummary: String = ""
    @State private var showAddDynamic = false
    @State private var dynamicName = "Value"
    @State private var dynamicExpr = ""

    private var spec: NarrativeSpec { NarrativeSpec.load(from: visual) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.Palette.accentBrand)
                Text(bi("Tóm tắt thông minh (Narrative)", "Smart narrative"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(DS.Palette.paperLabel)
                Spacer()
                if onSaveSpec != nil {
                    Button(bi("+ Giá trị động", "+ Dynamic value")) {
                        showAddDynamic.toggle()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .accessibilityIdentifier("bipro.visual.narrative.addDynamic")
                }
            }

            if showAddDynamic {
                HStack(spacing: 6) {
                    TextField(bi("Tên", "Name"), text: $dynamicName)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                        .frame(width: 90)
                    TextField(bi("Biểu thức DAX, vd: [Total Sales]", "DAX expr, e.g. [Total Sales]"), text: $dynamicExpr)
                        .font(.system(size: 11, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                    Button(bi("Chèn", "Add")) {
                        appendDynamicBlock()
                    }
                    .controlSize(.small)
                    .disabled(dynamicExpr.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if !autoSummary.isEmpty {
                        Text(autoSummary)
                            .font(.system(size: 12))
                            .foregroundStyle(DS.Palette.paperLabel)
                    }
                    ForEach(spec.blocks) { block in
                        switch block {
                        case .text(_, let content):
                            Text(content)
                                .font(.system(size: 12))
                                .foregroundStyle(DS.Palette.paperLabel)
                        case .dynamicValue(let id, let name, let expr, _):
                            HStack(spacing: 6) {
                                Text("\(name):")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(DS.Palette.paperSecondaryLabel)
                                Text(evaluatedValues[id] ?? "…")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(DS.Palette.accentBrand)
                                    .underline()
                                    .help(expr)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
        .task(id: "\(visual.id)-\(spec.blocks.count)-\(interaction.modelVersion)-\(interaction.state(for: page).hashValue)") {
            await refreshNarrative()
        }
    }

    private func appendDynamicBlock() {
        var next = spec
        next.blocks.append(.dynamicValue(
            id: UUID().uuidString.lowercased(),
            name: dynamicName.trimmingCharacters(in: .whitespaces).isEmpty ? "Value" : dynamicName,
            daxExpression: dynamicExpr.trimmingCharacters(in: .whitespaces),
            formatString: nil
        ))
        onSaveSpec?(next)
        dynamicExpr = ""
        showAddDynamic = false
    }

    private func refreshNarrative() async {
        let currentSpec = spec
        let ws = workspace
        let pageTitle = page.displayName
        let lang: ResolvedLanguage = bi("vi", "en") == "vi" ? .vi : .en
        let filters: [QueryFilter] = []

        let result: (String, [String: String]) = await Task.detached {
            guard let engine = try? ws.daxEngine(), let meta = ws.metadata else {
                return (NarrativeSpec.generateAutoSummary(pageTitle: pageTitle, metrics: [], language: lang), [:])
            }
            var metrics: [(String, Double)] = []
            for m in meta.measures.prefix(3) {
                let res = try? await engine.execute("EVALUATE ROW(\"V\", [\(m.name)])")
                if let val = res?.tables.first?.rows.first?.first, let num = NumberDisplay.numericValue(val) {
                    metrics.append((m.name, num))
                }
            }
            let summary = NarrativeSpec.generateAutoSummary(pageTitle: pageTitle, metrics: metrics, language: lang)
            var evals: [String: String] = [:]
            for block in currentSpec.blocks {
                if case .dynamicValue(let id, _, let expr, _) = block {
                    evals[id] = await NarrativeSpec.evaluateDynamicValue(expression: expr, engine: engine, filters: filters)
                }
            }
            return (summary, evals)
        }.value

        await MainActor.run {
            autoSummary = result.0
            evaluatedValues = result.1
        }
    }
}
