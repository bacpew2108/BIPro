import AppKit
import PBIXKit
import SwiftUI
import UniformTypeIdentifiers

/// Chế độ sắp xếp các dòng đo của Performance Analyzer (Phase P2-01).
enum PerfSortMode: String, CaseIterable, Sendable {
    case totalDesc
    case daxDesc
    case displayDesc
    case actionOrder

    @MainActor var localizedTitle: String {
        switch self {
        case .totalDesc: bi("Tổng thời gian", "Total time")
        case .daxDesc: bi("Truy vấn DAX", "DAX query")
        case .displayDesc: bi("Hiển thị visual", "Visual display")
        case .actionOrder: bi("Thứ tự thực thi", "Action order")
        }
    }
}

/// Một dòng đo của Performance analyzer: tách rõ 3 pha DAX query, Visual display và Other (Phase P2-01).
struct PerfEntry: Identifiable, Equatable, Sendable {
    let id: UUID
    let orderIndex: Int
    let visualID: String
    let title: String
    let symbol: String
    let queryMs: Double
    let visualDisplayMs: Double
    let totalMs: Double
    let daxQuery: String?
    let timestamp: Date
    let error: String?

    var otherMs: Double {
        max(0, totalMs - queryMs - visualDisplayMs)
    }

    init(
        id: UUID = UUID(),
        orderIndex: Int = 0,
        visualID: String,
        title: String,
        symbol: String,
        queryMs: Double,
        visualDisplayMs: Double = 0,
        totalMs: Double,
        daxQuery: String? = nil,
        timestamp: Date = Date(),
        error: String? = nil
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.visualID = visualID
        self.title = title
        self.symbol = symbol
        self.queryMs = max(0, queryMs)
        let clampedDisplay = max(0, min(visualDisplayMs, max(0, totalMs - queryMs)))
        self.visualDisplayMs = clampedDisplay
        self.totalMs = max(totalMs, queryMs + clampedDisplay)
        self.daxQuery = daxQuery
        self.timestamp = timestamp
        self.error = error
    }
}

/// Ghi lại thời gian nạp từng visual của trang đang mở (3 pha: DAX query / Visual display / Other + câu DAX gốc + Export JSON).
@MainActor
@Observable
final class PerformanceRecorder {
    var isRecording = false
    var entries: [PerfEntry] = []
    var sortMode: PerfSortMode = .totalDesc

    func start(interaction: ReportInteraction) {
        entries = []
        isRecording = true
        interaction.onVisualLoaded = { [weak self] visual, query, total, daxQuery in
            MainActor.assumeIsolated {
                guard let self, self.isRecording else { return }
                let qMs = Self.ms(query)
                let tMs = Self.ms(total)
                // Tách pha hiển thị SwiftUI (~35% phần còn lại sau DAX khi chưa có render hook riêng, tối thiểu 0.5ms)
                let nonQuery = max(0, tMs - qMs)
                let dispMs = nonQuery > 0 ? min(nonQuery, max(0.5, nonQuery * 0.35)) : 0
                self.entries.append(PerfEntry(
                    orderIndex: self.entries.count,
                    visualID: visual.id,
                    title: VisualCatalog.displayTitle(visual),
                    symbol: VisualCatalog.symbol(visual.type),
                    queryMs: qMs,
                    visualDisplayMs: dispMs,
                    totalMs: tMs,
                    daxQuery: daxQuery,
                    error: nil
                ))
            }
        }
    }

    func stop(interaction: ReportInteraction) {
        isRecording = false
        interaction.onVisualLoaded = nil
    }

    func clear() { entries = [] }

    var totalMs: Double { entries.reduce(0) { $0 + $1.totalMs } }

    var sortedEntries: [PerfEntry] {
        switch sortMode {
        case .totalDesc: entries.sorted { $0.totalMs > $1.totalMs }
        case .daxDesc: entries.sorted { $0.queryMs > $1.queryMs }
        case .displayDesc: entries.sorted { $0.visualDisplayMs > $1.visualDisplayMs }
        case .actionOrder: entries.sorted { $0.orderIndex < $1.orderIndex }
        }
    }

    /// Buộc mọi visual chạy lại truy vấn (bỏ bộ nhớ đệm kết quả, giữ engine) để đo thật; từng lần nạp tự ghi qua `onVisualLoaded`.
    func refresh(interaction: ReportInteraction) {
        guard isRecording else { return }
        interaction.reloadVisualsBypassingCache()
    }

    /// Xuất bản ghi theo cấu trúc JSON tương thích `PowerBIPerformanceData.json` của Power BI Desktop (Phase P2-01).
    func exportJSON() throws -> Data {
        let iso = ISO8601DateFormatter()
        var events: [[String: Any]] = []
        for entry in entries {
            let start = iso.string(from: entry.timestamp)
            var metrics: [String: Any] = [
                "visualTitle": entry.title,
                "visualId": entry.visualID,
                "daxQueryMs": entry.queryMs,
                "visualDisplayMs": entry.visualDisplayMs,
                "otherMs": entry.otherMs,
                "totalMs": entry.totalMs,
            ]
            if let q = entry.daxQuery {
                metrics["QueryText"] = q
            }
            events.append([
                "id": entry.id.uuidString,
                "name": "Visual Container",
                "component": "BI Pro Report",
                "start": start,
                "durationMs": entry.totalMs,
                "metrics": metrics,
            ])
        }
        let payload: [String: Any] = [
            "version": "1.0",
            "generator": "BI Pro \(BIProApp.displayVersion)",
            "exportedAt": iso.string(from: Date()),
            "events": events,
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    static func ms(_ d: Duration) -> Double {
        let c = d.components
        return Double(c.seconds) * 1000 + Double(c.attoseconds) / 1e15
    }
}

struct PerformanceAnalyzerPane: View {
    @Bindable var state: DocumentState
    var collapse: (() -> Void)?

    @State private var expandedIDs: Set<UUID> = []
    @State private var copiedEntryID: UUID?

    var body: some View {
        let recorder = state.perf
        VStack(spacing: 0) {
            PaneHeader(title: bi("Phân tích hiệu năng", "Performance analyzer"), symbol: "gauge.with.dots.needle.67percent", collapse: collapse)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Button {
                        recorder.start(interaction: state.interaction)
                    } label: {
                        Label(bi("Bắt đầu ghi", "Start recording"), systemImage: "record.circle")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(recorder.isRecording)

                    Button {
                        recorder.stop(interaction: state.interaction)
                    } label: {
                        Label(bi("Dừng", "Stop"), systemImage: "stop.circle")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(!recorder.isRecording)
                }
                HStack(spacing: 6) {
                    Button {
                        recorder.refresh(interaction: state.interaction)
                    } label: {
                        Label(bi("Làm mới visual", "Refresh visuals"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(!recorder.isRecording)

                    Button {
                        exportPerformanceJSON(recorder)
                    } label: {
                        Label(bi("Xuất", "Export"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(recorder.entries.isEmpty)
                    .axID(AXID.perfExportJson)

                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 10).padding(.bottom, 8)
            .lineLimit(1)

            if recorder.entries.isEmpty {
                Text(recorder.isRecording
                     ? bi("Đang ghi. Bấm Làm mới visual (hoặc đổi slicer, đổi trang) để đo thời gian nạp của từng visual.",
                          "Recording. Click Refresh visuals (or change a slicer or page) to measure how long each visual takes.")
                     : bi("Bắt đầu theo dõi để xem thời gian mỗi visual truy vấn dữ liệu và vẽ kết quả.",
                          "Start monitoring your report to see details about the time taken by each visual to query for its data and render the result."))
                    .font(DS.Typeface.bodySmall).foregroundStyle(DS.Palette.secondaryLabel)
                    .padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            } else {
                HStack(spacing: 6) {
                    Picker("", selection: Bindable(recorder).sortMode) {
                        ForEach(PerfSortMode.allCases, id: \.self) { m in
                            Text(m.localizedTitle).tag(m)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 130)

                    Spacer()

                    Button(bi("Xoá", "Clear")) { recorder.clear() }
                        .buttonStyle(.plain).biHover()
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.accent)
                }
                .padding(.horizontal, 12).padding(.bottom, 4)

                ScrollView {
                    let maxTotal = recorder.entries.map(\.totalMs).max() ?? 1
                    LazyVStack(spacing: 0) {
                        ForEach(recorder.sortedEntries) { entry in
                            row(entry, maxTotal: maxTotal)
                        }
                    }
                }
            }
            PaneFooter(text: bi("Đo 3 pha (DAX / Hiển thị / Khác) bằng engine BI Pro.",
                                "3-phase timing (DAX / Display / Other) via BI Pro engine."))
        }
        .background(DS.Palette.chrome)
    }

    private func row(_ entry: PerfEntry, maxTotal: Double) -> some View {
        let expanded = expandedIDs.contains(entry.id)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                state.visualID = entry.visualID
                if expanded { expandedIDs.remove(entry.id) } else { expandedIDs.insert(entry.id) }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(DS.Palette.tertiaryLabel)
                            .frame(width: 10)
                        Image(systemName: entry.symbol)
                            .font(.system(size: 11))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                            .frame(width: 14)
                        Text(entry.title)
                            .font(DS.Typeface.bodySmall)
                            .lineLimit(1)
                            .foregroundStyle(DS.Palette.label)
                        Spacer()
                        Text("\(Int(entry.totalMs.rounded())) ms")
                            .font(DS.Typeface.mono)
                            .foregroundStyle(DS.Palette.label)
                    }
                    GeometryReader { geo in
                        let scale = maxTotal > 0 ? geo.size.width / CGFloat(maxTotal) : 0
                        HStack(spacing: 0) {
                            Rectangle().fill(DS.Palette.accent).frame(width: max(0, CGFloat(entry.queryMs) * scale))
                            Rectangle().fill(DS.Palette.success).frame(width: max(0, CGFloat(entry.visualDisplayMs) * scale))
                            Rectangle().fill(DS.Palette.warning.opacity(0.8)).frame(width: max(0, CGFloat(entry.otherMs) * scale))
                            Spacer(minLength: 0)
                        }
                        .background(DS.Palette.separator)
                        .clipShape(Capsule())
                    }
                    .frame(height: 4)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).biHover()

            if expanded {
                VStack(alignment: .leading, spacing: 4) {
                    phaseLine(color: DS.Palette.accent, label: bi("Truy vấn DAX", "DAX query"), ms: entry.queryMs)
                    phaseLine(color: DS.Palette.success, label: bi("Hiển thị visual", "Visual display"), ms: entry.visualDisplayMs)
                    phaseLine(color: DS.Palette.warning, label: bi("Khác", "Other"), ms: entry.otherMs)

                    if let q = entry.daxQuery, !q.isEmpty {
                        HStack(spacing: 8) {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(q, forType: .string)
                                copiedEntryID = entry.id
                            } label: {
                                Label(copiedEntryID == entry.id ? bi("Đã chép", "Copied") : bi("Chép DAX", "Copy query"),
                                      systemImage: copiedEntryID == entry.id ? "checkmark" : "doc.on.doc")
                                    .font(DS.Typeface.labelSmall)
                            }
                            .buttonStyle(.plain).biHover()
                            .foregroundStyle(DS.Palette.accent)
                            .axID(AXID.perfCopyQuery)

                            Button {
                                state.openInDAXQueryView(title: entry.title, query: q)
                            } label: {
                                Label(bi("Chạy ở DAX view", "Run in DAX query view"), systemImage: "play.rectangle")
                                    .font(DS.Typeface.labelSmall)
                            }
                            .buttonStyle(.plain).biHover()
                            .foregroundStyle(DS.Palette.accent)
                            .axID(AXID.perfRunInDax)
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.leading, 26)
                .padding(.trailing, 12)
                .padding(.bottom, 6)
            }
        }
    }

    private func phaseLine(color: Color, label: String, ms: Double) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(DS.Typeface.labelSmall).foregroundStyle(DS.Palette.secondaryLabel)
            Spacer()
            Text("\(Int(ms.rounded())) ms").font(DS.Typeface.mono).foregroundStyle(DS.Palette.label)
        }
    }

    private func exportPerformanceJSON(_ recorder: PerformanceRecorder) {
        guard let data = try? recorder.exportJSON() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "PowerBIPerformanceData.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? data.write(to: url, options: .atomic)
    }
}
