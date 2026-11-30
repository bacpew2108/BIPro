import DAXEngine
import Foundation
import PBIXKit
import SwiftUI

/// Một dòng tác vụ trên biểu đồ Gantt (`ganttChart` — REA Power BI Desktop 2.160.1151.0).
struct GanttTaskItem: Identifiable, Hashable, Sendable {
    let id: Int
    let pointID: DataPointID
    let title: String
    let category: String?
    let startDate: Date
    let endDate: Date
    /// Tiến độ hoàn thành chuẩn hoá `0.0...1.0` (`nil` nếu không có cột Progress).
    let progress: Double?
    /// `true` khi là cột mốc (ngày kết thúc vắng hoặc trùng ngày bắt đầu).
    let isMilestone: Bool
    /// Giá trị các cột phụ bổ sung ở bảng bên trái (`Columns` role).
    let extraColumns: [String]
    /// Các cặp tên/giá trị cho tooltip (`Tooltips` role + ngày).
    let tooltips: [TooltipRow]

    var durationDays: Int {
        max(0, Int(((endDate.timeIntervalSince(startDate)) / 86_400.0).rounded()))
    }
}

/// Bố cục biểu đồ Gantt thuần Swift (không phụ thuộc thư viện ngoài).
struct GanttLayout: Sendable {
    let tasks: [GanttTaskItem]
    let extraColumnHeaders: [String]
    let categories: [String]
    let minDate: Date
    let maxDate: Date

    /// Chuyển giá trị DAX sang `Date` (hỗ trợ OLE `dateTime`, ISO-8601 string, hoặc số nguyên ngày).
    static func parseDate(_ value: Value) -> Date? {
        switch value {
        case .dateTime(let oleDays):
            guard oleDays.isFinite else { return nil }
            // OLE epoch: 1899-12-30T00:00:00Z = -2209161600s kể từ 1970-01-01T00:00:00Z
            return Date(timeIntervalSince1970: -2_209_161_600.0 + oleDays * 86_400.0)
        case .integer(let n):
            // Hỗ trợ số ngày OLE (khoảng 1970..2100) hoặc năm 4 chữ số
            if n >= 1900 && n <= 2200 {
                var comps = DateComponents()
                comps.year = Int(n); comps.month = 1; comps.day = 1
                return Calendar(identifier: .gregorian).date(from: comps)
            }
            return Date(timeIntervalSince1970: -2_209_161_600.0 + Double(n) * 86_400.0)
        case .double(let d):
            guard d.isFinite else { return nil }
            return Date(timeIntervalSince1970: -2_209_161_600.0 + d * 86_400.0)
        case .string(let raw):
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.isEmpty { return nil }
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withFullDate]
            if let d = iso.date(from: String(s.prefix(10))) { return d }
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            for pattern in ["yyyy-MM-dd", "yyyy/MM/dd", "MM/dd/yyyy", "dd/MM/yyyy", "MMM d, yyyy"] {
                fmt.dateFormat = pattern
                if let d = fmt.date(from: s) { return d }
            }
            return nil
        default:
            return nil
        }
    }

    init(table: TableDataView) {
        let taskIdx = table.columns.firstIndex(where: { $0.role == "Task" })
            ?? table.columns.firstIndex(where: { !$0.isMeasure })
            ?? 0
        let startIdx = table.columns.firstIndex(where: { $0.role == "StartDate" })
        let endIdx = table.columns.firstIndex(where: { $0.role == "EndDate" })
        let progressIdx = table.columns.firstIndex(where: { $0.role == "Progress" })
        let categoryIdx = table.columns.firstIndex(where: { $0.role == "Category" })
        let extraIndices = table.columns.indices.filter { table.columns[$0].role == "Columns" }
        let tooltipIndices = table.columns.indices.filter { table.columns[$0].role == "Tooltips" }

        self.extraColumnHeaders = extraIndices.map { table.columns[$0].displayName }

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US_POSIX")
        dateFmt.dateFormat = "yyyy-MM-dd"

        var parsedTasks: [GanttTaskItem] = []
        var catOrder: [String] = []
        var catSeen: Set<String> = []
        let fallbackOrigin = Date()

        for (rIdx, row) in table.rows.enumerated() {
            guard taskIdx < row.count else { continue }
            let taskVal = row[taskIdx]
            let title = taskVal.value == .blank
                ? biN("(Trống)", "(Blank)")
                : NumberDisplay.plain(taskVal)

            var start = startIdx.flatMap { $0 < row.count ? Self.parseDate(row[$0].value) : nil }
            var end = endIdx.flatMap { $0 < row.count ? Self.parseDate(row[$0].value) : nil }

            // Khi dữ liệu mẫu chỉ có Task chưa gắn ngày, xếp đều mỗi tác vụ 7 ngày để visual luôn rõ ràng.
            if start == nil && end == nil {
                start = fallbackOrigin.addingTimeInterval(Double(rIdx * 5) * 86_400)
                end = start?.addingTimeInterval(7 * 86_400)
            } else if let s = start, end == nil {
                end = s
            } else if start == nil, let e = end {
                start = e
            }
            guard let sDate = start, var eDate = end else { continue }
            if eDate < sDate { eDate = sDate }

            let isMilestone = (endIdx == nil && startIdx != nil) || abs(eDate.timeIntervalSince(sDate)) < 3600

            let progress: Double? = progressIdx.flatMap { idx -> Double? in
                guard idx < row.count, let raw = NumberDisplay.numericValue(row[idx].value) else { return nil }
                let normalized = raw > 1.0 ? raw / 100.0 : raw
                return max(0.0, min(1.0, normalized))
            }

            let category: String? = categoryIdx.flatMap { idx -> String? in
                guard idx < row.count, row[idx].value != .blank else { return nil }
                let text = NumberDisplay.plain(row[idx])
                if catSeen.insert(text).inserted { catOrder.append(text) }
                return text
            }

            let extras = extraIndices.map { idx in
                idx < row.count ? NumberDisplay.plain(row[idx]) : ""
            }

            var ptDict: [String: Value] = [:]
            if taskIdx < table.columns.count {
                ptDict[table.columns[taskIdx].queryRef] = taskVal.value
            }
            if let cIdx = categoryIdx, cIdx < table.columns.count, cIdx < row.count {
                ptDict[table.columns[cIdx].queryRef] = row[cIdx].value
            }

            var tips: [TooltipRow] = [
                TooltipRow(name: table.columns[taskIdx].displayName, value: title),
                TooltipRow(name: biN("Bắt đầu", "Start"), value: dateFmt.string(from: sDate)),
                TooltipRow(name: biN("Kết thúc", "End"), value: dateFmt.string(from: eDate)),
            ]
            if let p = progress {
                tips.append(TooltipRow(name: biN("Tiến độ", "Progress"), value: "\(Int((p * 100).rounded()))%"))
            }
            for tIdx in tooltipIndices where tIdx < row.count {
                tips.append(TooltipRow(name: table.columns[tIdx].displayName, value: NumberDisplay.plain(row[tIdx])))
            }

            parsedTasks.append(GanttTaskItem(
                id: rIdx,
                pointID: DataPointID(ptDict),
                title: title,
                category: category,
                startDate: sDate,
                endDate: eDate,
                progress: progress,
                isMilestone: isMilestone,
                extraColumns: extras,
                tooltips: tips
            ))
        }

        self.tasks = parsedTasks
        self.categories = catOrder
        let rawMin = parsedTasks.map(\.startDate).min() ?? fallbackOrigin
        let rawMax = parsedTasks.map(\.endDate).max() ?? fallbackOrigin.addingTimeInterval(30 * 86_400)
        let span = max(86_400 * 3, rawMax.timeIntervalSince(rawMin))
        let pad = span * 0.05
        self.minDate = rawMin.addingTimeInterval(-pad)
        self.maxDate = rawMax.addingTimeInterval(pad)
    }

    func xFraction(for date: Date) -> CGFloat {
        let total = max(1.0, maxDate.timeIntervalSince(minDate))
        let offset = date.timeIntervalSince(minDate)
        return CGFloat(max(0.0, min(1.0, offset / total)))
    }
}

/// Biểu đồ Gantt chuẩn Power BI Desktop 2.160 (`ganttChart`).
struct GanttChartVisualView: View {
    let data: TableDataView
    let context: VisualRenderContext
    var interactive: Bool = true

    @State private var hoveredTask: GanttTaskItem?
    @State private var hoverLocation: CGPoint = .zero

    private var layout: GanttLayout { GanttLayout(table: data) }

    var body: some View {
        let l = layout
        if l.tasks.isEmpty {
            ZStack {
                Color.white
                Text(bi("Thêm Tác vụ, Ngày bắt đầu và Ngày kết thúc để vẽ biểu đồ Gantt.",
                        "Add Task, Start date, and End date to draw the Gantt chart."))
                    .font(.system(size: 12))
                    .foregroundStyle(DS.Palette.paperTertiaryLabel)
                    .multilineTextAlignment(.center)
                    .padding(16)
            }
        } else {
            let rowHeight: CGFloat = 28
            let headerHeight: CGFloat = 28
            let tickCount = 5
            let dateFmt: DateFormatter = {
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX")
                f.dateFormat = "MMM d"
                return f
            }()

            GeometryReader { geo in
                let leftWidth = min(max(130, geo.size.width * 0.34), 280)
                let timelineWidth = max(160, geo.size.width - leftWidth)

                ZStack(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        // Thanh tiêu đề
                        HStack(spacing: 0) {
                            HStack(spacing: 6) {
                                Text(bi("Tác vụ", "Task"))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#252423") ?? .primary)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                ForEach(Array(l.extraColumnHeaders.prefix(2).enumerated()), id: \.offset) { _, h in
                                    Text(h)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                                        .lineLimit(1)
                                        .frame(width: 54, alignment: .trailing)
                                }
                            }
                            .padding(.horizontal, 8)
                            .frame(width: leftWidth, height: headerHeight)
                            .background(Color(hex: "#F3F2F1") ?? Color.gray.opacity(0.08))

                            // Trục ngày
                            ZStack(alignment: .leading) {
                                Color(hex: "#F3F2F1") ?? Color.gray.opacity(0.08)
                                ForEach(0..<tickCount, id: \.self) { i in
                                    let frac = CGFloat(i) / CGFloat(max(1, tickCount - 1))
                                    let tickDate = l.minDate.addingTimeInterval(l.maxDate.timeIntervalSince(l.minDate) * Double(frac))
                                    Text(dateFmt.string(from: tickDate))
                                        .font(.system(size: 10))
                                        .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                                        .offset(x: max(4, min(timelineWidth - 46, frac * timelineWidth - 18)))
                                }
                            }
                            .frame(width: timelineWidth, height: headerHeight)
                        }
                        Divider()

                        // Danh sách hàng + thanh Gantt
                        ScrollView(.vertical, showsIndicators: interactive) {
                            ZStack(alignment: .topLeading) {
                                VStack(spacing: 0) {
                                    ForEach(l.tasks) { task in
                                        ganttRow(task, layout: l, leftWidth: leftWidth, timelineWidth: timelineWidth, rowHeight: rowHeight)
                                        Divider().opacity(0.35)
                                    }
                                }

                                // Đường kẻ "Hôm nay" nếu nằm trong dải thời gian
                                let now = Date()
                                if now >= l.minDate && now <= l.maxDate {
                                    let todayX = leftWidth + l.xFraction(for: now) * timelineWidth
                                    Path { p in
                                        p.move(to: CGPoint(x: todayX, y: 0))
                                        p.addLine(to: CGPoint(x: todayX, y: CGFloat(l.tasks.count) * (rowHeight + 1)))
                                    }
                                    .stroke(Color.red.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                                    .allowsHitTesting(false)
                                }
                            }
                        }
                    }
                    .background(Color.white)

                    // Tooltip nổi khi rê chuột
                    if interactive, let hovered = hoveredTask, !hovered.tooltips.isEmpty {
                        let left = hoverLocation.x > geo.size.width * 0.6
                        VisualTooltipView(rows: hovered.tooltips, pointerOnRight: left)
                            .fixedSize()
                            .offset(
                                x: max(4, min(geo.size.width - 210, hoverLocation.x + (left ? -190 : 14))),
                                y: max(4, min(geo.size.height - 110, hoverLocation.y + 10))
                            )
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private func ganttRow(
        _ task: GanttTaskItem,
        layout: GanttLayout,
        leftWidth: CGFloat,
        timelineWidth: CGFloat,
        rowHeight: CGFloat
    ) -> some View {
        let catIndex = task.category.flatMap { layout.categories.firstIndex(of: $0) } ?? 0
        let barColor = context.theme.dataColor(catIndex)
        let isSelected = context.selection.isEmpty || context.selection.contains(task.pointID)
        let startX = layout.xFraction(for: task.startDate) * timelineWidth
        let endX = layout.xFraction(for: task.endDate) * timelineWidth
        let barW = max(8, endX - startX)
        let barH: CGFloat = 15

        return HStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(task.title)
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: "#252423") ?? .primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                ForEach(Array(task.extraColumns.prefix(2).enumerated()), id: \.offset) { _, val in
                    Text(val)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                        .lineLimit(1)
                        .frame(width: 54, alignment: .trailing)
                }
            }
            .padding(.horizontal, 8)
            .frame(width: leftWidth, height: rowHeight)

            ZStack(alignment: .leading) {
                Color.clear
                if task.isMilestone {
                    Rectangle()
                        .fill(barColor)
                        .frame(width: 10, height: 10)
                        .rotationEffect(.degrees(45))
                        .offset(x: max(4, min(timelineWidth - 14, startX - 5)))
                } else {
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(barColor.opacity(0.32))
                            .frame(width: barW, height: barH)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(barColor)
                            .frame(width: barW * CGFloat(task.progress ?? 1.0), height: barH)
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(barColor, lineWidth: 0.75)
                            .frame(width: barW, height: barH)
                    }
                    .offset(x: startX)
                }
            }
            .frame(width: timelineWidth, height: rowHeight)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard interactive else { return }
                switch phase {
                case .active(let loc):
                    hoveredTask = task
                    hoverLocation = CGPoint(x: leftWidth + loc.x, y: CGFloat(task.id + 1) * rowHeight)
                case .ended:
                    if hoveredTask?.id == task.id { hoveredTask = nil }
                }
            }
        }
        .opacity(isSelected ? 1.0 : 0.35)
        .contentShape(Rectangle())
        .onTapGesture {   // biHover-exempt: hàng tác vụ trong biểu đồ Gantt dùng tương tác lọc chéo
            guard interactive else { return }
            context.actions.select(task.pointID, false)
        }
    }
}
