import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

/// Loại biểu đồ gợi ý từ câu hỏi ngôn ngữ tự nhiên Q&A (`qnaVisual` — REA Power BI Desktop 2.160.1151.0).
enum QnAChartKind: String, Hashable, Sendable {
    case bar
    case column
    case line
    case card
    case table

    var pbirVisualType: String {
        switch self {
        case .bar: "clusteredBarChart"
        case .column: "clusteredColumnChart"
        case .line: "lineChart"
        case .card: "cardVisual"
        case .table: "tableEx"
        }
    }
}

struct QnARef: Hashable, Sendable {
    let table: String
    let name: String
}

struct QnAParsedIntent: Equatable, Sendable {
    var question: String
    var measure: QnARef?
    var groupColumn: QnARef?
    var topN: Int?
    var sortDescending: Bool
    var chartKind: QnAChartKind
}

/// Bộ phân tích câu hỏi ngôn ngữ tự nhiên → ý định DAX hoàn toàn ngoại tuyến (hỗ trợ song ngữ Anh / Việt).
enum QnAQueryParser {
    static func parse(
        _ question: String,
        measures: [QnARef],
        columns: [QnARef]
    ) -> QnAParsedIntent {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        // 1. Nhận diện Top N / Bottom N
        var topN: Int? = nil
        var sortDescending = true
        let patterns: [(String, Bool)] = [
            (#"\btop\s+(\d{1,3})\b"#, true),
            (#"\bđầu\s+(\d{1,3})\b"#, true),
            (#"\bcao\s+nhất\s+(\d{1,3})\b"#, true),
            (#"\bbottom\s+(\d{1,3})\b"#, false),
            (#"\bthấp\s+nhất\s+(\d{1,3})\b"#, false),
        ]
        for (pat, desc) in patterns {
            if let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
               let range = Range(match.range(at: 1), in: lower),
               let n = Int(lower[range]), n > 0 {
                topN = n
                sortDescending = desc
                break
            }
        }

        // 2. Khớp Measure (ưu tiên tên dài nhất khớp chính xác không phân biệt hoa thường)
        let sortedMeasures = measures.sorted { $0.name.count > $1.name.count }
        let matchedMeasure = sortedMeasures.first { lower.contains($0.name.lowercased()) }

        // 3. Khớp Column (ưu tiên cột sau từ khoá "by"/"theo", sau đó toàn câu)
        let sortedCols = columns.sorted { $0.name.count > $1.name.count }
        var afterBy = lower
        for sep in [" by ", " theo ", " per ", " mỗi "] {
            if let r = lower.range(of: sep) {
                afterBy = String(lower[r.upperBound...])
                break
            }
        }
        let matchedColumn = sortedCols.first { afterBy.contains($0.name.lowercased()) }
            ?? sortedCols.first { lower.contains($0.name.lowercased()) && $0.name.lowercased() != matchedMeasure?.name.lowercased() }

        // 4. Chọn kiểu biểu đồ gợi ý
        let chartKind: QnAChartKind
        if lower.contains("line") || lower.contains("đường") || lower.contains("trend") || lower.contains("xu hướng") {
            chartKind = .line
        } else if lower.contains("column") || lower.contains("cột") {
            chartKind = .column
        } else if lower.contains("table") || lower.contains("bảng") {
            chartKind = .table
        } else if lower.contains("bar") || lower.contains("thanh") {
            chartKind = .bar
        } else if matchedColumn == nil {
            chartKind = .card
        } else {
            chartKind = .bar
        }

        return QnAParsedIntent(
            question: trimmed,
            measure: matchedMeasure ?? measures.first,
            groupColumn: matchedColumn,
            topN: topN,
            sortDescending: sortDescending,
            chartKind: chartKind
        )
    }

    /// Sinh truy vấn DAX an toàn từ ý định đã phân tích.
    static func buildDAX(from intent: QnAParsedIntent) -> String? {
        guard let m = intent.measure else { return nil }
        let mRef = "[\(m.name)]"
        if let c = intent.groupColumn {
            let colRef = "'\(c.table)'[\(c.name)]"
            let dir = intent.sortDescending ? "DESC" : "ASC"
            if let top = intent.topN {
                return "EVALUATE TOPN(\(top), SUMMARIZECOLUMNS(\(colRef), \"V\", \(mRef)), [V], \(dir))\nORDER BY [V] \(dir)"
            }
            return "EVALUATE TOPN(20, SUMMARIZECOLUMNS(\(colRef), \"V\", \(mRef)), [V], \(dir))\nORDER BY [V] \(dir)"
        }
        return "EVALUATE ROW(\"V\", \(mRef))"
    }
}

/// Visual Hỏi & Đáp ngoại tuyến (`qnaVisual` — REA Power BI Desktop 2.160.1151.0).
struct QnAVisualView: View {
    let workspace: Workspace
    let visual: ReportVisual
    let interaction: ReportInteraction
    var onConvertToVisual: ((QnAParsedIntent) -> Void)? = nil

    @State private var question: String = ""
    @State private var rows: [(label: String, value: Double, formatted: String)] = []
    @State private var singleResult: String? = nil
    @State private var lastIntent: QnAParsedIntent? = nil
    @State private var statusMessage: String? = nil
    @State private var isRunning = false

    private var availableMeasures: [QnARef] {
        (workspace.metadata?.measures ?? []).map { QnARef(table: $0.tableName, name: $0.name) }
    }

    private var availableColumns: [QnARef] {
        (workspace.metadata?.columns ?? [])
            .filter { !$0.isHidden }
            .map { QnARef(table: $0.tableName, name: $0.name) }
    }

    private var suggestions: [String] {
        guard let m = availableMeasures.first else { return [] }
        var out: [String] = [m.name]
        for col in availableColumns.prefix(2) {
            out.append("\(m.name) by \(col.name)")
        }
        if let col = availableColumns.first {
            out.append("Top 5 \(m.name) by \(col.name)")
        }
        return out
    }

    var body: some View {
        let accent = Color(hex: workspace.theme.dataColors.first ?? "#118DFF") ?? .accentColor
        VStack(alignment: .leading, spacing: 8) {
            // Ô nhập câu hỏi Q&A
            HStack(spacing: 6) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.system(size: 13))
                    .foregroundStyle(accent)
                TextField(
                    bi("Đặt câu hỏi về dữ liệu (vd. Top 5 Sales by Region)…", "Ask a question about your data (e.g. Top 5 Sales by Region)…"),
                    text: $question
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .onSubmit { Task { await runQuestion() } }

                if isRunning {
                    ProgressView().controlSize(.small)
                } else {
                    Button { Task { await runQuestion() } } label: {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain).biHover()
                }
                if let intent = lastIntent, let onConvertToVisual {
                    Button {
                        onConvertToVisual(intent)
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 13))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                    }
                    .buttonStyle(.plain).biHover()
                    .axID(AXID.qnaConvertToVisual)
                    .help(bi("Chuyển kết quả Q&A thành visual chuẩn", "Turn this Q&A result into a standard visual"))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: "#F3F2F1") ?? Color.gray.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(accent.opacity(0.35), lineWidth: 1))

            // Kết quả hoặc gợi ý câu hỏi
            if let single = singleResult {
                VStack(spacing: 4) {
                    Text(single)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Color(hex: "#252423") ?? .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                    if let m = lastIntent?.measure {
                        Text(m.name)
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !rows.isEmpty {
                let maxV = max(1e-6, rows.map { abs($0.value) }.max() ?? 1)
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                            HStack(spacing: 8) {
                                Text(r.label)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color(hex: "#252423") ?? .primary)
                                    .lineLimit(1)
                                    .frame(width: 110, alignment: .trailing)
                                GeometryReader { g in
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(accent)
                                        .frame(width: max(4, g.size.width * CGFloat(abs(r.value) / maxV)), height: 14)
                                }
                                .frame(height: 14)
                                Text(r.formatted)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#252423") ?? .primary)
                                    .frame(width: 68, alignment: .leading)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    if let msg = statusMessage {
                        Text(msg)
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                    }
                    if !suggestions.isEmpty {
                        Text(bi("Gợi ý câu hỏi từ mô hình dữ liệu:", "Try one of these questions:"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                        ForEach(suggestions, id: \.self) { sug in
                            Button {
                                question = sug
                                Task { await runQuestion() }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "sparkles").font(.system(size: 10)).foregroundStyle(accent)
                                    Text(sug).font(.system(size: 11.5)).foregroundStyle(Color(hex: "#252423") ?? .primary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 4).fill(accent.opacity(0.08)))
                            }
                            .buttonStyle(.plain).biHover()
                        }
                    } else {
                        Text(bi("Nạp dữ liệu vào mô hình để bắt đầu đặt câu hỏi Q&A ngoại tuyến.",
                                "Load data into the model to start asking offline Q&A questions."))
                            .font(.system(size: 11.5))
                            .foregroundStyle(DS.Palette.paperTertiaryLabel)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(10)
        .background(Color.white)
    }

    private func runQuestion() async {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let intent = QnAQueryParser.parse(q, measures: availableMeasures, columns: availableColumns)
        lastIntent = intent
        guard let dax = QnAQueryParser.buildDAX(from: intent) else {
            statusMessage = bi("Không tìm thấy measure phù hợp trong mô hình.", "No matching measure found in the model.")
            return
        }
        isRunning = true
        let ws = workspace
        let result: (String?, [(String, Double, String)], String?) = await Task.detached {
            guard let engine = try? ws.daxEngine() else {
                return (nil, [], "DAX engine unavailable")
            }
            do {
                let res = try await engine.execute(dax)
                guard let tbl = res.tables.first, !tbl.rows.isEmpty else {
                    return (nil, [], "No rows returned")
                }
                if intent.groupColumn == nil {
                    let v = tbl.rows[0].first ?? .blank
                    return (NumberDisplay.plain(DataCell(v)), [], nil)
                }
                var out: [(String, Double, String)] = []
                for row in tbl.rows where row.count >= 2 {
                    let lbl = NumberDisplay.plain(DataCell(row[0]))
                    let num = NumberDisplay.numericValue(row[1]) ?? 0
                    let fmt = NumberDisplay.plain(DataCell(row[1]))
                    out.append((lbl, num, fmt))
                }
                return (nil, out, nil)
            } catch {
                return (nil, [], String(describing: error))
            }
        }.value

        await MainActor.run {
            singleResult = result.0
            rows = result.1
            statusMessage = result.2
            isRunning = false
        }
    }
}
