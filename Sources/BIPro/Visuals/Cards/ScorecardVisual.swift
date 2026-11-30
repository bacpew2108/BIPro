import Foundation
import PBIXKit
import SwiftUI

/// Trạng thái mục tiêu KPI trong Thẻ điểm (`scorecard` — REA Power BI Desktop 2.160.1151.0).
enum ScorecardGoalStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case onTrack = "OnTrack"
    case atRisk = "AtRisk"
    case behind = "Behind"
    case completed = "Completed"
    case notStarted = "NotStarted"

    @MainActor
    var title: String {
        switch self {
        case .onTrack: bi("Đúng tiến độ", "On track")
        case .atRisk: bi("Có rủi ro", "At risk")
        case .behind: bi("Chậm tiến độ", "Behind")
        case .completed: bi("Hoàn thành", "Completed")
        case .notStarted: bi("Chưa bắt đầu", "Not started")
        }
    }

    var badgeColor: Color {
        switch self {
        case .onTrack: Color(hex: "#107C10") ?? .green
        case .atRisk: Color(hex: "#D83B01") ?? .orange
        case .behind: Color(hex: "#D13438") ?? .red
        case .completed: Color(hex: "#0078D4") ?? .blue
        case .notStarted: Color(hex: "#605E5C") ?? .gray
        }
    }
}

struct ScorecardGoal: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var name: String
    var currentValue: Double
    var targetValue: Double
    var unit: String
    var status: ScorecardGoalStatus
    var dueDate: String
    var owner: String
    var notes: String

    init(
        id: String = UUID().uuidString.lowercased(),
        name: String,
        currentValue: Double,
        targetValue: Double,
        unit: String = "",
        status: ScorecardGoalStatus = .onTrack,
        dueDate: String = "",
        owner: String = "",
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.currentValue = currentValue
        self.targetValue = targetValue
        self.unit = unit
        self.status = status
        self.dueDate = dueDate
        self.owner = owner
        self.notes = notes
    }

    var completionRatio: Double {
        guard targetValue > 0 else { return currentValue > 0 ? 1.0 : 0.0 }
        return max(0.0, min(1.0, currentValue / targetValue))
    }
}

/// Đặc tả Thẻ điểm KPI lưu trong `visual.annotations["BIPro_Scorecard"]` chuẩn `visualContainer_2.15.0`.
struct ScorecardSpec: Codable, Hashable, Sendable {
    static let annotationName = "BIPro_Scorecard"

    var title: String
    var goals: [ScorecardGoal]

    init(title: String = "KPI Scorecard", goals: [ScorecardGoal] = Self.sampleGoals) {
        self.title = title
        self.goals = goals
    }

    static let sampleGoals: [ScorecardGoal] = [
        ScorecardGoal(name: "Doanh thu quý / Quarterly Revenue", currentValue: 840, targetValue: 1000, unit: "K", status: .onTrack, dueDate: "2026-12-31", owner: "Sales"),
        ScorecardGoal(name: "Tỷ lệ giữ chân / Retention Rate", currentValue: 88, targetValue: 92, unit: "%", status: .atRisk, dueDate: "2026-12-15", owner: "CS"),
        ScorecardGoal(name: "Biên lợi nhuận / Gross Margin", currentValue: 34, targetValue: 32, unit: "%", status: .completed, dueDate: "2026-11-30", owner: "Finance"),
    ]

    func encodedJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func load(from visual: ReportVisual) -> ScorecardSpec {
        if let raw = visual.annotations[annotationName],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(ScorecardSpec.self, from: data) {
            return decoded
        }
        let title = visual.containerObjects.string("title", "text") ?? "KPI Scorecard"
        return ScorecardSpec(title: title, goals: Self.sampleGoals)
    }
}

/// Visual Thẻ điểm KPI ngoại tuyến (`scorecard` — REA Power BI Desktop 2.160.1151.0).
struct ScorecardVisualView: View {
    let visual: ReportVisual
    let theme: ReportTheme
    var onSaveSpec: ((ScorecardSpec) -> Void)? = nil

    @State private var localSpec: ScorecardSpec?
    @State private var showAddGoal = false
    @State private var newName = ""
    @State private var newCurrent = "50"
    @State private var newTarget = "100"
    @State private var newStatus: ScorecardGoalStatus = .onTrack
    @State private var newDueDate = ""

    private var spec: ScorecardSpec { localSpec ?? ScorecardSpec.load(from: visual) }

    var body: some View {
        let current = spec
        let showProgress = visual.objects.bool("goals", "showProgress") ?? true
        let showStatus = visual.objects.bool("goals", "showStatus") ?? true
        let showDueDate = visual.objects.bool("goals", "showDueDate") ?? true
        let accent = Color(hex: theme.dataColors.first ?? "#118DFF") ?? .accentColor

        VStack(alignment: .leading, spacing: 0) {
            // Tiêu đề thẻ điểm
            HStack(spacing: 8) {
                Image(systemName: "checklist.checked")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                Text(current.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(hex: "#252423") ?? .primary)
                    .lineLimit(1)
                Spacer()
                Text("\(current.goals.count) \(bi("mục tiêu", "metrics"))")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                Button {
                    showAddGoal.toggle()
                } label: {
                    Image(systemName: showAddGoal ? "xmark.circle" : "plus.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(accent)
                }
                .buttonStyle(.plain).biHover()
                .help(bi("Thêm mục tiêu KPI", "Add KPI metric"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(hex: "#F8F8F8") ?? Color.gray.opacity(0.06))

            Divider()

            if showAddGoal {
                HStack(spacing: 6) {
                    TextField(bi("Tên mục tiêu", "Metric name"), text: $newName)
                        .textFieldStyle(.roundedBorder)
                    TextField("50", text: $newCurrent)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 52)
                    Text("/")
                    TextField("100", text: $newTarget)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 52)
                    Picker("", selection: $newStatus) {
                        ForEach(ScorecardGoalStatus.allCases, id: \.self) { st in
                            Text(st.title).tag(st)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 105)
                    Button(bi("Thêm", "Add")) {
                        addGoal()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(8)
                .background(Color(hex: "#F3F2F1") ?? Color.gray.opacity(0.08))
                Divider()
            }

            // Bảng mục tiêu
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    ForEach(current.goals) { goal in
                        goalRow(goal, accent: accent, showProgress: showProgress, showStatus: showStatus, showDueDate: showDueDate)
                        Divider().opacity(0.45)
                    }
                }
            }
        }
        .background(Color.white)
        .onAppear {
            localSpec = ScorecardSpec.load(from: visual)
        }
    }

    private func goalRow(_ goal: ScorecardGoal, accent: Color, showProgress: Bool, showStatus: Bool, showDueDate: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.name)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#252423") ?? .primary)
                    .lineLimit(1)
                if !goal.owner.isEmpty || (showDueDate && !goal.dueDate.isEmpty) {
                    HStack(spacing: 6) {
                        if !goal.owner.isEmpty {
                            Text(goal.owner)
                        }
                        if showDueDate, !goal.dueDate.isEmpty {
                            Text("• \(goal.dueDate)")
                        }
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 3) {
                    Text("\(formatNum(goal.currentValue))\(goal.unit)")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color(hex: "#252423") ?? .primary)
                    Text("/ \(formatNum(goal.targetValue))\(goal.unit)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(hex: "#605E5C") ?? .secondary)
                }
                if showProgress {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.08))
                            Capsule()
                                .fill(goal.status.badgeColor)
                                .frame(width: g.size.width * CGFloat(goal.completionRatio))
                        }
                    }
                    .frame(width: 84, height: 5)
                }
            }

            if showStatus {
                Text(goal.status.title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(goal.status.badgeColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(goal.status.badgeColor.opacity(0.14)))
                    .frame(minWidth: 74, alignment: .center)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    private func formatNum(_ v: Double) -> String {
        v.rounded() == v ? "\(Int(v))" : String(format: "%.1f", v)
    }

    private func addGoal() {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var next = spec
        next.goals.append(ScorecardGoal(
            name: trimmed,
            currentValue: Double(newCurrent) ?? 0,
            targetValue: Double(newTarget) ?? 100,
            status: newStatus,
            dueDate: newDueDate
        ))
        localSpec = next
        onSaveSpec?(next)
        newName = ""
        showAddGoal = false
    }
}
