import Foundation
import PBIXKit
import SwiftUI

/// Chế độ hiển thị chú thích công cụ của một visual (Phase N — Report Page Tooltips).
enum ReportPageTooltipMode: String, Codable, Hashable, Sendable, CaseIterable {
    case `default` = "Default"
    case reportPage = "ReportPage"
}

/// Cấu hình Report Page Tooltip lưu trong `visual.annotations["BIPro_ReportPageTooltip"]` chuẩn `visualContainer_2.15.0`,
/// có đọc tương thích ngược từ `visual.containerObjects["visualTooltip"]` của Power BI Desktop.
struct ReportPageTooltipConfig: Codable, Hashable, Sendable {
    static let annotationName = "BIPro_ReportPageTooltip"

    var isEnabled: Bool
    var mode: ReportPageTooltipMode
    /// Mã trang (`ReportPage.id`) khi `mode == .reportPage`. `nil` = Tự động chọn trang có `pageType == "Tooltip"`.
    var pageID: String?

    init(isEnabled: Bool = true, mode: ReportPageTooltipMode = .default, pageID: String? = nil) {
        self.isEnabled = isEnabled
        self.mode = mode
        self.pageID = pageID
    }

    var isDefault: Bool {
        isEnabled && mode == .default && (pageID == nil || pageID?.isEmpty == true)
    }

    func encodedJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func load(from visual: ReportVisual) -> ReportPageTooltipConfig {
        if let raw = visual.annotations[annotationName],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(ReportPageTooltipConfig.self, from: data) {
            return decoded
        }
        // Đọc tương thích ngược chuẩn Power BI Desktop (`visualContainerObjects.visualTooltip`).
        let co = visual.containerObjects
        let enabled = co.bool("visualTooltip", "show") ?? true
        let rawType = co.string("visualTooltip", "type")
        let section = co.string("visualTooltip", "section")
        let mode: ReportPageTooltipMode = (rawType?.lowercased() == "reportpage") ? .reportPage : .default
        return ReportPageTooltipConfig(isEnabled: enabled, mode: mode, pageID: section)
    }
}

enum ReportPageTooltipResolver {
    /// Trả về trang Tooltip mục tiêu nếu visual bật chế độ Report Page Tooltip và tìm thấy trang hợp lệ.
    static func resolvePage(for visual: ReportVisual, in pages: [ReportPage]) -> ReportPage? {
        let cfg = ReportPageTooltipConfig.load(from: visual)
        guard cfg.isEnabled, cfg.mode == .reportPage else { return nil }
        if let targetID = cfg.pageID, !targetID.isEmpty {
            return pages.first { $0.id == targetID }
        }
        return pages.first { $0.isTooltipPage }
    }
}

/// Một mục dữ liệu DAX sống của một visual trên trang Tooltip (Phase O — O3-02).
struct LiveTooltipVisualMetric: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let valueText: String
    let visualType: String
}

struct LiveTooltipSnapshot: Hashable, Sendable {
    let metrics: [LiveTooltipVisualMetric]
}

/// Bộ nạp bất đồng bộ Report Page Tooltip có debounce 120ms, huỷ tác vụ cũ và bộ đệm LRU 32 mục (Phase O — O3-02).
@MainActor
final class LiveTooltipLoader {
    private let capacity: Int
    private let debounceNanoseconds: UInt64
    private var cache: [String: LiveTooltipSnapshot] = [:]
    private var order: [String] = []
    private var activeTask: Task<LiveTooltipSnapshot?, Never>?

    init(capacity: Int = 32, debounceMilliseconds: UInt64 = 120) {
        self.capacity = max(4, capacity)
        self.debounceNanoseconds = debounceMilliseconds * 1_000_000
    }

    func cached(for key: String) -> LiveTooltipSnapshot? {
        guard let hit = cache[key] else { return nil }
        touch(key)
        return hit
    }

    func cancelPending() {
        activeTask?.cancel()
        activeTask = nil
    }

    func load(
        key: String,
        evaluator: @escaping @Sendable () async -> LiveTooltipSnapshot
    ) async -> LiveTooltipSnapshot? {
        if let hit = cached(for: key) { return hit }
        activeTask?.cancel()
        let delay = debounceNanoseconds
        let task = Task<LiveTooltipSnapshot?, Never> {
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            if Task.isCancelled { return nil }
            let snap = await evaluator()
            if Task.isCancelled { return nil }
            return snap
        }
        activeTask = task
        guard let snap = await task.value else { return nil }
        store(snap, for: key)
        return snap
    }

    private func touch(_ key: String) {
        order.removeAll { $0 == key }
        order.append(key)
    }

    private func store(_ snap: LiveTooltipSnapshot, for key: String) {
        cache[key] = snap
        touch(key)
        while order.count > capacity {
            let evicted = order.removeFirst()
            cache.removeValue(forKey: evicted)
        }
    }
}

/// Khung xem trước Report Page Tooltip khi di chuột qua điểm dữ liệu (Phase N + Phase O O3-02 Live DAX).
struct ReportPageTooltipView: View {
    let tooltipPage: ReportPage
    let rows: [TooltipRow]
    let theme: ReportTheme
    var pointerOnRight: Bool = false
    var liveMetrics: [LiveTooltipVisualMetric] = []

    private var frameSize: CGSize {
        let w = min(max(tooltipPage.width, 200), 320)
        let h = min(max(tooltipPage.height, 130), 240)
        return CGSize(width: w, height: h)
    }

    private var pageBackground: Color {
        if let lit = tooltipPage.objects.color("background", "color"),
           let color = theme.color(lit) {
            return color
        }
        return Color.white
    }

    var body: some View {
        let size = frameSize
        let accent = Color(hex: theme.dataColors.first ?? "#118DFF") ?? Color.accentColor
        VStack(alignment: .leading, spacing: 8) {
            // Tiêu đề trang Tooltip & ngữ cảnh điểm đang di chuột
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent)
                    .frame(width: 3, height: 14)
                Text(tooltipPage.displayName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#252423") ?? .primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let head = rows.first {
                    Text(head.value)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }
            }

            Divider()

            // Dữ liệu chi tiết từ điểm đang lọc
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(rows.prefix(5).enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 8) {
                        Text(row.name)
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(row.value)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color(hex: "#252423") ?? .primary)
                            .lineLimit(1)
                    }
                }
            }

            // Dữ liệu DAX sống hoặc sơ đồ thu nhỏ các visual thiết kế trên trang Tooltip
            if !liveMetrics.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(liveMetrics.prefix(4))) { metric in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 3) {
                                Image(systemName: VisualCatalog.symbol(metric.visualType))
                                    .font(.system(size: 9))
                                    .foregroundStyle(accent)
                                Text(metric.title)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                                    .lineLimit(1)
                            }
                            Text(metric.valueText)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#252423") ?? .primary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 4).fill(accent.opacity(0.08)))
                    }
                }
            } else if !tooltipPage.visuals.isEmpty {
                let previewVisuals = Array(tooltipPage.visuals.prefix(4))
                HStack(spacing: 6) {
                    ForEach(previewVisuals) { vis in
                        VStack(alignment: .leading, spacing: 2) {
                            Image(systemName: VisualCatalog.symbol(vis.type))
                                .font(.system(size: 10))
                                .foregroundStyle(accent)
                            Text(vis.containerObjects.string("title", "text") ?? vis.fields.first?.label ?? vis.type)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Color(hex: "#323130") ?? .primary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.035)))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(pageBackground)
                .shadow(color: Color.black.opacity(0.18), radius: 8, x: pointerOnRight ? -2 : 2, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color.black.opacity(0.1), lineWidth: 1)
        )
    }
}
