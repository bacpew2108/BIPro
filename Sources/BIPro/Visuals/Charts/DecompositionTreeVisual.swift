// Phase L Đợt 5 (L5-03): Visual Decomposition Tree chạy 100% cục bộ (High value / Low value / Manual split).
import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

public enum DecompositionSplitMode: String, Codable, Hashable, Sendable {
    case manual
    case highValue
    case lowValue
}

public struct DecompositionTreeNode: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let value: Double
    public let ratio: Double
    public let fieldName: String

    public init(id: String, label: String, value: Double, ratio: Double, fieldName: String) {
        self.id = id
        self.label = label
        self.value = value
        self.ratio = ratio
        self.fieldName = fieldName
    }
}

public struct DecompositionTreeLevel: Identifiable, Hashable, Sendable {
    public let id: String
    public var fieldName: String
    public var mode: DecompositionSplitMode
    public var nodes: [DecompositionTreeNode]
    public var selectedNodeID: String?

    public init(id: String = UUID().uuidString.lowercased(), fieldName: String, mode: DecompositionSplitMode, nodes: [DecompositionTreeNode], selectedNodeID: String? = nil) {
        self.id = id
        self.fieldName = fieldName
        self.mode = mode
        self.nodes = nodes
        self.selectedNodeID = selectedNodeID
    }
}

/// Trạng thái và bộ tính phân rã đa cấp của Decomposition Tree (L5-03).
public struct DecompositionTreeState: Hashable, Sendable {
    public struct SampleRow: Hashable, Sendable {
        public var dimensions: [String: String]
        public var value: Double

        public init(dimensions: [String: String], value: Double) {
            self.dimensions = dimensions
            self.value = value
        }
    }

    public var analyzeLabel: String
    public var rootTotal: Double
    public var explainByFields: [String]
    public var levels: [DecompositionTreeLevel]

    public init(analyzeLabel: String, rootTotal: Double, explainByFields: [String], levels: [DecompositionTreeLevel] = []) {
        self.analyzeLabel = analyzeLabel
        self.rootTotal = rootTotal
        self.explainByFields = explainByFields
        self.levels = levels
    }

    /// Các cột chưa được mở nhánh trong cây hiện tại.
    public var remainingFields: [String] {
        let used = Set(levels.map(\.fieldName))
        return explainByFields.filter { !used.contains($0) }
    }

    /// Lọc tập dòng theo các nút đang được chọn ở các cấp trước.
    public func activePathFilters(upTo levelCount: Int) -> [(field: String, value: String)] {
        levels.prefix(levelCount).compactMap { level in
            guard let selID = level.selectedNodeID,
                  let node = level.nodes.first(where: { $0.id == selID }) else { return nil }
            return (level.fieldName, node.label)
        }
    }

    /// Phân rã tập dòng theo một cột `fieldName` cụ thể.
    public static func split(
        rows: [SampleRow],
        byField fieldName: String,
        mode: DecompositionSplitMode,
        filters: [(field: String, value: String)] = []
    ) -> [DecompositionTreeNode] {
        let filtered = rows.filter { row in
            filters.allSatisfy { f in row.dimensions[f.field] == f.value }
        }
        var totals: [String: Double] = [:]
        for row in filtered {
            let key = row.dimensions[fieldName] ?? "(Blank)"
            totals[key, default: 0] += row.value
        }
        let maxAbs = max(1e-12, totals.values.map(abs).max() ?? 1)
        var nodes = totals.map { key, val in
            DecompositionTreeNode(
                id: "\(fieldName)::\(key)",
                label: key,
                value: val,
                ratio: min(1.0, abs(val) / maxAbs),
                fieldName: fieldName
            )
        }
        switch mode {
        case .highValue, .manual:
            nodes.sort { $0.value == $1.value ? $0.label < $1.label : $0.value > $1.value }
        case .lowValue:
            nodes.sort { $0.value == $1.value ? $0.label < $1.label : $0.value < $1.value }
        }
        return nodes
    }

    /// Tự động chọn chiều `ExplainBy` cho kết quả cao nhất (`.highValue`) hoặc thấp nhất (`.lowValue`).
    public static func autoSplit(
        rows: [SampleRow],
        candidateFields: [String],
        mode: DecompositionSplitMode,
        filters: [(field: String, value: String)] = []
    ) -> (field: String, nodes: [DecompositionTreeNode])? {
        var best: (field: String, nodes: [DecompositionTreeNode], score: Double)?
        for field in candidateFields {
            let nodes = split(rows: rows, byField: field, mode: mode, filters: filters)
            guard let top = nodes.first else { continue }
            let score = top.value
            if let current = best {
                let isBetter = (mode == .lowValue) ? (score < current.score) : (score > current.score)
                if isBetter { best = (field, nodes, score) }
            } else {
                best = (field, nodes, score)
            }
        }
        return best.map { ($0.field, $0.nodes) }
    }

    /// Mở thêm một cấp mới theo cột hoặc chế độ tự động (`highValue` / `lowValue`).
    public mutating func expand(rows: [SampleRow], field: String?, mode: DecompositionSplitMode) {
        let filters = activePathFilters(upTo: levels.count)
        let chosen: (field: String, nodes: [DecompositionTreeNode])?
        if let field, remainingFields.contains(field) {
            chosen = (field, Self.split(rows: rows, byField: field, mode: mode, filters: filters))
        } else {
            chosen = Self.autoSplit(rows: rows, candidateFields: remainingFields, mode: mode, filters: filters)
        }
        guard let chosen, !chosen.nodes.isEmpty else { return }
        let level = DecompositionTreeLevel(
            fieldName: chosen.field,
            mode: mode,
            nodes: chosen.nodes,
            selectedNodeID: chosen.nodes.first?.id
        )
        levels.append(level)
    }

    /// Đổi nút đang chọn tại cấp `levelIndex` và tính lại các cấp con phía sau.
    public mutating func selectNode(_ nodeID: String, at levelIndex: Int, rows: [SampleRow]) {
        guard levelIndex >= 0, levelIndex < levels.count else { return }
        levels[levelIndex].selectedNodeID = nodeID
        let trailingSpecs = levels.dropFirst(levelIndex + 1).map { ($0.fieldName, $0.mode) }
        levels.removeSubrange((levelIndex + 1)...)
        for (field, mode) in trailingSpecs {
            expand(rows: rows, field: field, mode: mode)
        }
    }

    /// Thu gọn từ cấp `levelIndex` trở đi.
    public mutating func collapse(from levelIndex: Int) {
        guard levelIndex >= 0, levelIndex < levels.count else { return }
        levels.removeSubrange(levelIndex...)
    }
}

/// Visual Decomposition Tree tương tác trên Report canvas.
struct DecompositionTreeVisualView: View {
    let workspace: Workspace
    let page: ReportPage
    let visual: ReportVisual
    let interaction: ReportInteraction

    @State private var rows: [DecompositionTreeState.SampleRow] = []
    @State private var tree = DecompositionTreeState(analyzeLabel: "", rootTotal: 0, explainByFields: [])
    @State private var isLoading = false

    private var analyzeField: ReportField? {
        visual.fields.first(where: { $0.role == "Analyze" }) ?? visual.fields.first(where: { $0.kind == .measure })
    }

    private var explainFields: [ReportField] {
        let explicit = visual.fields.filter { $0.role == "ExplainBy" }
        if !explicit.isEmpty { return explicit }
        return visual.fields.filter { $0.kind == .column }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if analyzeField == nil {
                emptyPrompt
            } else if isLoading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView([.horizontal, .vertical]) {
                    HStack(alignment: .top, spacing: 20) {
                        rootColumn
                        ForEach(Array(tree.levels.enumerated()), id: \.element.id) { idx, level in
                            levelColumn(level: level, index: idx)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
        .task(id: "\(visual.id)-\(visual.fields.count)-\(interaction.modelVersion)") {
            await loadData()
        }
    }

    private var emptyPrompt: some View {
        VStack(spacing: 6) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.system(size: 22))
                .foregroundStyle(DS.Palette.accentBrand)
            Text(bi("Cây phân rã (Decomposition tree)", "Decomposition tree"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.Palette.paperLabel)
            Text(bi("Thêm trường vào ô Analyze và Explain by để phân tích nguyên nhân gốc.", "Add fields to Analyze and Explain by to explore root causes."))
                .font(.system(size: 11))
                .foregroundStyle(DS.Palette.paperSecondaryLabel)
                .multilineTextAlignment(.center)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var rootColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tree.analyzeLabel.isEmpty ? bi("Tổng", "Total") : tree.analyzeLabel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.Palette.paperSecondaryLabel)
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(NumberDisplay.text(DataCell(.double(tree.rootTotal))))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DS.Palette.paperLabel)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(workspace.theme.dataColor(0))
                        .frame(width: 110, height: 10)
                }
                if !tree.remainingFields.isEmpty {
                    plusMenu
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: "#F5F7FA") ?? Color.white))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DS.Palette.paperBorder, lineWidth: 0.8))
        }
    }

    private var plusMenu: some View {
        Menu {
            Button(bi("Giá trị cao nhất (High value)", "High value")) {
                tree.expand(rows: rows, field: nil, mode: .highValue)
            }
            Button(bi("Giá trị thấp nhất (Low value)", "Low value")) {
                tree.expand(rows: rows, field: nil, mode: .lowValue)
            }
            Divider()
            ForEach(tree.remainingFields, id: \.self) { field in
                Button(field) {
                    tree.expand(rows: rows, field: field, mode: .manual)
                }
            }
        } label: {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 15))
                .foregroundStyle(DS.Palette.accentBrand)
        }
        .menuStyle(.borderlessButton).biHover()
        .fixedSize()
        .accessibilityIdentifier("bipro.visual.decomp.plus")
    }

    private func levelColumn(level: DecompositionTreeLevel, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(level.fieldName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.Palette.paperLabel)
                if level.mode != .manual {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(DS.Palette.warning)
                }
                Spacer()
                Button {
                    tree.collapse(from: index)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(DS.Palette.paperSecondaryLabel)
                }
                .buttonStyle(.plain).biHover()
            }
            .frame(width: 155)

            ForEach(level.nodes.prefix(10)) { node in
                let active = level.selectedNodeID == node.id
                Button {
                    tree.selectNode(node.id, at: index, rows: rows)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(node.label)
                                .font(.system(size: 11, weight: active ? .semibold : .regular))
                                .foregroundStyle(DS.Palette.paperLabel)
                                .lineLimit(1)
                            Spacer()
                            Text(NumberDisplay.text(DataCell(.double(node.value))))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(DS.Palette.paperSecondaryLabel)
                        }
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2).fill(Color(hex: "#E5E7EB") ?? .gray.opacity(0.2))
                            RoundedRectangle(cornerRadius: 2)
                                .fill(active ? workspace.theme.dataColor(0) : workspace.theme.dataColor(1).opacity(0.65))
                                .frame(width: max(4, 140 * CGFloat(node.ratio)))
                        }
                        .frame(width: 140, height: 7)
                    }
                    .padding(6)
                    .frame(width: 155, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 5).fill(active ? workspace.theme.dataColor(0).opacity(0.1) : Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(active ? workspace.theme.dataColor(0) : DS.Palette.paperBorder, lineWidth: active ? 1.2 : 0.6))
                }
                .buttonStyle(.plain).biHover()
            }
        }
    }

    private func loadData() async {
        guard let analyze = analyzeField else { return }
        isLoading = true
        let explains = explainFields
        let ws = workspace
        let loaded: ([DecompositionTreeState.SampleRow], Double) = await Task.detached {
            guard let engine = try? ws.daxEngine() else { return ([], 0) }
            let valExpr = analyze.kind == .measure
                ? "[\(analyze.property)]"
                : "SUM('\(analyze.entity)'[\(analyze.property)])"
            if explains.isEmpty {
                let res = try? await engine.execute("EVALUATE ROW(\"V\", \(valExpr))")
                let total = res?.tables.first?.rows.first?.first.flatMap { NumberDisplay.numericValue($0) } ?? 0
                return ([], total)
            }
            let dimArgs = explains.map { "'\($0.entity)'[\($0.property)]" }.joined(separator: ", ")
            let query = "EVALUATE TOPN(500, SUMMARIZECOLUMNS(\(dimArgs), \"__V\", \(valExpr)))"
            guard let res = try? await engine.execute(query), let table = res.tables.first else { return ([], 0) }
            var samples: [DecompositionTreeState.SampleRow] = []
            var total = 0.0
            for r in table.rows where r.count == explains.count + 1 {
                guard let v = NumberDisplay.numericValue(r[explains.count]) else { continue }
                var dims: [String: String] = [:]
                for (i, f) in explains.enumerated() {
                    dims[f.displayName ?? f.property] = Self.displayText(r[i])
                }
                samples.append(.init(dimensions: dims, value: v))
                total += v
            }
            return (samples, total)
        }.value
        await MainActor.run {
            rows = loaded.0
            tree = DecompositionTreeState(
                analyzeLabel: analyze.displayName ?? analyze.property,
                rootTotal: loaded.1,
                explainByFields: explains.map { $0.displayName ?? $0.property }
            )
            if !tree.explainByFields.isEmpty {
                tree.expand(rows: rows, field: nil, mode: .highValue)
            }
            isLoading = false
        }
    }

    private nonisolated static func displayText(_ val: Value) -> String {
        switch val {
        case .string(let s): return s
        case .integer(let i): return String(i)
        case .double(let d): return String(format: "%.4g", d)
        case .currency(let c): return String(format: "%.2f", Double(c) / 10_000.0)
        case .boolean(let b): return b ? "True" : "False"
        case .dateTime(let d):
            let c = DateDisplay.civil(serial: d)
            return String(format: "%04d-%02d-%02d", c.year, c.month, c.day)
        case .blank: return "(Blank)"
        }
    }
}
