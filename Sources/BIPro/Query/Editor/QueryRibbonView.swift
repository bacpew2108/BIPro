import ColumnStore
import SwiftUI

/// Các ô chọn ở tab View của Power Query. Mặc định như Power BI Desktop (ảnh 2026-11-26): Query Settings, Formula Bar,
/// Show whitespace bật; ba ô Column tắt.
struct PQViewOptions: Equatable {
    var querySettings = true
    var formulaBar = true
    var monospaced = false
    var showWhitespace = true
    var columnQuality = false
    var columnDistribution = false
    var columnProfile = false
    var alwaysAllow = false

    subscript(toggle: PQViewToggle) -> Bool {
        get { self[keyPath: Self.path(toggle)] }
        set { self[keyPath: Self.path(toggle)] = newValue }
    }

    private static func path(_ toggle: PQViewToggle) -> WritableKeyPath<PQViewOptions, Bool> {
        switch toggle {
        case .querySettings: \.querySettings
        case .formulaBar: \.formulaBar
        case .monospaced: \.monospaced
        case .showWhitespace: \.showWhitespace
        case .columnQuality: \.columnQuality
        case .columnDistribution: \.columnDistribution
        case .columnProfile: \.columnProfile
        case .alwaysAllow: \.alwaysAllow
        }
    }
}

/// Ribbon Power Query dùng cùng mức co với Ribbon chính.
typealias PQRibbonDensity = RibbonDensity

/// Ribbon Power Query (Phase J): vẽ `PQRibbonCatalog` như Power BI Desktop — tab chữ gạch chân, bảng trắng bo góc, nút lớn
/// biểu tượng trên chữ dưới, nút nhỏ xếp ba hàng, nhãn nhóm ở đáy, đường kẻ dọc giữa nhóm.
struct QueryRibbonView: View {
    @Binding var activeTab: QueryRibbonTab
    let context: QueryRibbonContext
    @Binding var options: PQViewOptions
    var hasMergeCandidates: Bool = false
    var hasBinaryColumn: Bool = false
    var isRecordingDiagnostics: Bool = false
    var hasSelectedStep: Bool = true
    var scrollable: Bool = true
    /// Thanh công thức đang có chữ chưa ghi (V-12).
    var isEditingFormula: Bool = false
    let onCommand: (QueryRibbonCommand) -> Void
    let onAction: (PQAction) -> Void

    /// Đủ chỗ cho nút lớn hai dòng hoặc ba hàng nút nhỏ, cộng nhãn nhóm.
    static let panelHeight: CGFloat = 92

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            panel
                .frame(height: Self.panelHeight)
                .background(RoundedRectangle(cornerRadius: 8).fill(DS.Palette.canvas))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(DS.Palette.separator))
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
        }
        .background(DS.Palette.chrome)
        .hairline(.bottom)
        .environment(\.isSnapshotRender, !scrollable)
    }

    // MARK: - Tab

    private var tabBar: some View {
        let lang = AppPreferences.shared.effectiveLanguage
        return HStack(spacing: 4) {
            ForEach(QueryRibbonTab.allCases, id: \.self) { tab in
                let selected = tab == activeTab
                Button { activeTab = tab } label: {
                    Text(tab.localizedTitle(language: lang))
                        .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? DS.Palette.label : DS.Palette.secondaryLabel)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .overlay(alignment: .bottom) {
                            if selected { Rectangle().fill(DS.Palette.accent).frame(height: 2).padding(.horizontal, 10) }
                        }
                }
                .buttonStyle(.biPlain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .axID(AXID.pqTab(tab.rawValue))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
    }

    // MARK: - Bảng nút

    /// Chọn phương án rộng nhất vừa bề ngang; không cuộn. Ảnh tĩnh (không cuộn) không đo được nên vẽ phương án gọn vừa 1280 pt.
    @ViewBuilder private var panel: some View {
        let groupsOfTab = PQRibbonCatalog.groups(for: activeTab)
        let layouts = Self.layouts(groupsOfTab)
        if scrollable {
            // Khoá gồm chữ đang hiện trên nút: "Data Type: …" đổi bề rộng theo kiểu cột đang chọn.
            let titles = groupsOfTab.flatMap(\.items).map(displayTitle).joined(separator: "|")
            FittingVariants(key: "\(activeTab.rawValue)/\(AppPreferences.shared.effectiveLanguage)/\(titles)",
                            count: layouts.count, height: Self.panelHeight) { index in
                groups(layout: layouts[index]).padding(.horizontal, 4)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                ForEach(Array(layouts.enumerated()), id: \.offset) { _, layout in groups(layout: layout) }
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
        }
    }

    /// Các phương án từ rộng tới gọn, mỗi phương án là mức co của từng nhóm: tất cả đầy đủ, tất cả thu nhỏ, rồi lần lượt từ phải
    /// sang trái bỏ chữ nút nhỏ (`mixed`), sau đó xếp nút lớn thành biểu tượng (`iconOnly`) — nhóm bên trái giữ chữ lâu nhất.
    static func layouts(_ groups: [PQRibbonGroup]) -> [[PQRibbonDensity]] {
        var current = Array(repeating: PQRibbonDensity.regular, count: groups.count)
        var result = [current]
        current = Array(repeating: .compact, count: groups.count)
        result.append(current)
        for level in [PQRibbonDensity.mixed, .iconOnly] {
            for index in groups.indices.reversed() {
                // Bỏ qua nhóm mà mức này không đổi gì, để `ViewThatFits` đo ít phương án hơn.
                let changes = groups[index].items.contains { item in
                    level == .mixed ? item.size == .small : standsAlone(item, density: .mixed) && !standsAlone(item, density: .iconOnly)
                }
                guard changes else { continue }
                current[index] = level
                result.append(current)
            }
        }
        return result
    }

    /// Mọi nhóm của tab đang mở, mỗi nhóm ở mức co tương ứng.
    func groups(layout: [PQRibbonDensity]) -> some View {
        let all = PQRibbonCatalog.groups(for: activeTab)
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(all.enumerated()), id: \.element.id) { index, group in
                groupView(group, density: index < layout.count ? layout[index] : .iconOnly)
                if index < all.count - 1 { RibbonDivider() }
            }
        }
    }

    /// Mọi nhóm của tab đang mở ở cùng một mức co.
    func groups(_ density: PQRibbonDensity) -> some View {
        groups(layout: Array(repeating: density, count: PQRibbonCatalog.groups(for: activeTab).count))
    }

    private func groupView(_ group: PQRibbonGroup, density: PQRibbonDensity) -> some View {
        VStack(spacing: 1) {
            // Mức gọn vẫn chừa khe giữa các cột để chữ hai nút kề nhau không dính vào nhau.
            HStack(alignment: .top, spacing: density == .iconOnly ? 1 : (density == .regular ? 2 : 4)) {
                ForEach(Self.columns(group.items, density: density), id: \.first!.id) { column in
                    if column.count == 1, Self.standsAlone(column[0], density: density) {
                        itemView(column[0], density: density)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(column) { itemView($0, density: density) }
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            Text(group.title.localized)
                .font(.system(size: density == .regular ? 10.5 : 10))
                .foregroundStyle(DS.Palette.secondaryLabel)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, density == .regular ? 6 : 3)
        .padding(.vertical, 3)
    }

    /// Nút lớn đứng riêng một cột (mức chỉ biểu tượng thì chỉ Close & Apply còn đứng riêng).
    static func standsAlone(_ item: PQRibbonItem, density: PQRibbonDensity) -> Bool {
        guard item.size == .large else { return false }
        if case .split = item.kind { return true }
        return density != .iconOnly
    }

    /// Nút đứng riêng một cột; các nút còn lại liền nhau xếp cột tối đa ba hàng.
    static func columns(_ items: [PQRibbonItem], density: PQRibbonDensity) -> [[PQRibbonItem]] {
        var result: [[PQRibbonItem]] = []
        var stack: [PQRibbonItem] = []
        for item in items {
            if standsAlone(item, density: density) {
                if !stack.isEmpty { result.append(stack); stack = [] }
                result.append([item])
            } else {
                stack.append(item)
                if stack.count == 3 { result.append(stack); stack = [] }
            }
        }
        if !stack.isEmpty { result.append(stack) }
        return result
    }

    /// Mục này có hiện chữ ở mức co đó không (không hiện thì tên nằm trong tooltip).
    private static func showsText(_ item: PQRibbonItem, density: PQRibbonDensity) -> Bool {
        switch item.size {
        case .large: standsAlone(item, density: density)
        case .small: density == .regular || density == .compact
        case .iconOnly: false
        case .checkbox: true
        }
    }

    // MARK: - Một nút

    @ViewBuilder
    private func itemView(_ item: PQRibbonItem, density: PQRibbonDensity) -> some View {
        let title = displayTitle(item)
        if let toggle = item.toggle {
            checkbox(item, title: title, isOn: options[toggle]) { options[toggle].toggle() }
        } else if let reason = disabledReason(item) {
            disabledView(item, title: title, reason: reason, density: density)
        } else {
            enabledView(item, title: title, density: density)
        }
    }

    /// Nút xám (chưa làm, hoặc chưa đủ điều kiện): luôn là nút vô hiệu kiểu `.plain` — không hover, tooltip nêu lý do
    /// (`.biPlain` trên nút vô hiệu trong sheet làm tooltip không hiện: đo 2026-11-26).
    private func disabledView(_ item: PQRibbonItem, title: String, reason: String, density: PQRibbonDensity) -> some View {
        Button {} label: {
            Group {
                if item.size == .checkbox { checkboxFace(title: title, isOn: false) } else { face(item, title: title, density: density) }
            }
            .background(Color.black.opacity(0.0001))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)   // biHover-exempt: nút vô hiệu, không hover
        .disabled(true)
        .opacity(0.45)
        .help(Self.showsText(item, density: density) ? reason : "\(title): \(reason)")
        .accessibilityLabel(title)
        .axID(AXID.pqCommand(item.id))
    }

    @ViewBuilder
    private func enabledView(_ item: PQRibbonItem, title: String, density: PQRibbonDensity) -> some View {
        switch item.kind {
        case .button(let target):
            Button { perform(target) } label: { face(item, title: title, density: density) }
                .buttonStyle(.biPlain)
                .help(title)
                .accessibilityLabel(title)
                .axID(AXID.pqCommand(item.id))
        case .menu(let entries):
            RibbonMenuButton(disabled: false, help: title, accessibilityLabel: title) {
                menuEntries(entries)
            } label: {
                face(item, title: title, density: density)
            }
            .axID(AXID.pqCommand(item.id))
        case .split(let target, let entries):
            VStack(spacing: 0) {
                Button { perform(target) } label: { face(item, title: title, density: density, showsChevron: false) }
                    .buttonStyle(.biPlain)
                    .help(title)
                    .accessibilityLabel(title)
                    .axID(AXID.pqCommand(item.id))
                RibbonMenuButton(disabled: false, help: title, accessibilityLabel: bi("Thêm lựa chọn đóng", "More close options")) {
                    menuEntries(entries)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 36, height: 12)
                        .contentShape(Rectangle())
                }
                .axID(AXID.pqCommand("\(item.id).more"))
            }
        case .toggle, .unsupported:
            EmptyView()   // đã xử lý ở `itemView`
        }
    }

    @ViewBuilder
    private func menuEntries(_ entries: [PQMenuEntry]) -> some View {
        ForEach(entries) { entry in
            if entry.separatorBefore { Divider() }
            Button(entry.title.localized) { perform(entry.target) }
                .disabled(!isEnabled(entry.target))
        }
    }

    private func checkboxFace(title: String, isOn: Bool) -> some View {
        HStack(spacing: 6) {
            CheckboxMark(isOn: isOn)
            Text(title).font(DS.Typeface.bodySmall).foregroundStyle(DS.Palette.label).fixedSize()
        }
        .padding(.horizontal, 4)
        .frame(height: 24)
    }

    private func checkbox(_ item: PQRibbonItem, title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { checkboxFace(title: title, isOn: isOn) }
        .buttonStyle(.biPlain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .axID(AXID.pqCommand(item.id))
    }

    @ViewBuilder
    private func face(_ item: PQRibbonItem, title: String, density: PQRibbonDensity, showsChevron: Bool? = nil) -> some View {
        let chevron = showsChevron ?? item.chevron
        let tint = DS.Palette.accent
        let tight = density != .regular
        if !Self.showsText(item, density: density) {
            HStack(spacing: 1) {
                Image(systemName: item.symbol).font(.system(size: 13)).foregroundStyle(tint).frame(width: 17)
                if chevron { chevronMark }
            }
            .padding(.horizontal, 3)
            .frame(height: item.size == .iconOnly && density == .regular ? 28 : 22)
        } else if item.size == .large {
            VStack(spacing: tight ? 1 : 2) {
                Image(systemName: item.symbol)
                    .font(.system(size: tight ? 15 : 19))
                    .foregroundStyle(tint)
                    .frame(height: tight ? 19 : 24)
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text(RibbonItemView.balancedTwoLineTitle(title, hasMenu: chevron))
                        .font(.system(size: tight ? 10 : 11))
                        .foregroundStyle(DS.Palette.label)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize()
                    if chevron { chevronMark }
                }
            }
            .padding(.horizontal, tight ? 2 : 4)
            .padding(.top, 2)
            .frame(minWidth: tight ? 34 : 44, minHeight: showsChevron == false ? (tight ? 48 : 54) : 66, alignment: .top)
        } else {
            HStack(spacing: tight ? 3 : 5) {
                Image(systemName: item.symbol).font(.system(size: tight ? 11 : 12)).foregroundStyle(tint).frame(width: tight ? 13 : 15)
                Text(title)
                    .font(tight ? .system(size: 10.5) : DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.label)
                    .fixedSize()
                if chevron { chevronMark }
            }
            .padding(.horizontal, tight ? 3 : 5)
            .frame(height: 22)
        }
    }

    private var chevronMark: some View {
        Image(systemName: "chevron.down").font(.system(size: 7, weight: .semibold)).foregroundStyle(DS.Palette.secondaryLabel)
    }

    // MARK: - Trạng thái

    /// Nút Data Type ghi kèm kiểu của cột đang chọn ("Data Type: Date/Time"), như Power BI.
    private func displayTitle(_ item: PQRibbonItem) -> String {
        guard item.id.hasSuffix(".dataType"), context.selectedColumns.count == 1 else { return item.title.localized }
        let col = context.selectedColumns[0]
        guard let type = context.columnTypes[col] else { return item.title.localized }
        let resolved = MColumnTypeCatalog.defaultType(for: type, sourceType: context.columnSourceTypes[col])
        return "\(item.title.localized): \(MColumnTypeCatalog.title(for: resolved).localized)"
    }

    /// V-12: đang sửa công thức thì Desktop làm mờ lệnh biến đổi, Refresh Preview, Merge và Append.
    nonisolated static func waitsForFormula(_ target: PQTarget) -> Bool {
        switch target {
        case .command: true
        case .action(let action):
            action == .refreshPreview || action == .merge || action == .mergeAsNew
                || action == .append || action == .appendAsNew
                || action == .conditionalColumn || action == .invokeCustomFunction
                || action == .columnFromExamplesAll || action == .columnFromExamplesSelection
                || action == .detectDataType || action == .renameSelectedColumn
                || action == .runRScript || action == .runPythonScript
        }
    }

    private func isEnabled(_ target: PQTarget) -> Bool {
        if isEditingFormula, Self.waitsForFormula(target) { return false }
        return switch target {
        case .command(let command): command.isEnabled(context: context)
        case .action(.merge), .action(.mergeAsNew), .action(.append), .action(.appendAsNew): hasMergeCandidates
        case .action(.goToColumn), .action(.conditionalColumn), .action(.invokeCustomFunction), .action(.columnFromExamplesAll),
             .action(.runRScript), .action(.runPythonScript):
            !context.allColumns.isEmpty
        case .action(.columnFromExamplesSelection), .action(.detectDataType):
            !context.selectedColumns.isEmpty
        case .action(.renameSelectedColumn):
            context.selectedColumns.count == 1
        case .action(.combineFiles):
            hasBinaryColumn
        case .action(.exportResults):
            !context.allColumns.isEmpty
        case .action(.diagnoseStep):
            hasSelectedStep
        case .action(.startDiagnostics):
            !isRecordingDiagnostics
        case .action(.stopDiagnostics):
            isRecordingDiagnostics
        case .action: true
        }
    }

    /// Lý do nút đang xám (chưa làm, hoặc chưa đủ điều kiện với cột đang chọn); `nil` khi bấm được.
    private func disabledReason(_ item: PQRibbonItem) -> String? {
        if let reason = item.disabledReason { return reason.localized }
        if isEditingFormula, item.commands.contains(where: { Self.waitsForFormula(.command($0)) })
            || item.actions.contains(where: { Self.waitsForFormula(.action($0)) }) {
            return bi("Ghi hoặc huỷ công thức đang sửa trước", "Commit or discard the formula you're editing first")
        }
        if item.actions.contains(.merge), !hasMergeCandidates { return bi("Cần có truy vấn khác để gộp", "Requires another query to merge") }
        if item.actions.contains(.append), !hasMergeCandidates { return bi("Cần có truy vấn khác để nối", "Requires another query to append") }
        if item.actions == [.combineFiles], !hasBinaryColumn {
            return bi("Cần bảng có cột nhị phân (ví dụ Folder.Files)", "Requires a table with a binary column (such as Folder.Files)")
        }
        if item.actions == [.exportResults], context.allColumns.isEmpty {
            return bi("Truy vấn chưa có dữ liệu bảng để xuất", "Query has no table data to export")
        }
        if item.actions == [.diagnoseStep], !hasSelectedStep {
            return bi("Chọn một bước để chẩn đoán", "Select a step to diagnose")
        }
        if item.actions == [.startDiagnostics], isRecordingDiagnostics {
            return bi("Phiên chẩn đoán đang chạy", "Diagnostics recording is already running")
        }
        if item.actions == [.stopDiagnostics], !isRecordingDiagnostics {
            return bi("Chưa bắt đầu phiên chẩn đoán", "Diagnostics recording hasn't started")
        }
        if item.actions == [.detectDataType], context.selectedColumns.isEmpty {
            return bi("Chọn ít nhất một cột để dò kiểu", "Select at least one column to detect data type")
        }
        if item.actions == [.renameSelectedColumn], context.selectedColumns.count != 1 {
            return bi("Chọn đúng 1 cột để đổi tên", "Select a single column to rename")
        }
        if item.actions == [.goToColumn] || item.actions == [.conditionalColumn] || item.actions == [.invokeCustomFunction] || item.actions.contains(.columnFromExamplesAll),
           context.allColumns.isEmpty {
            return bi("Bảng hiện chưa có cột nào", "Table has no columns")
        }
        let commands = item.commands
        guard !commands.isEmpty, !commands.contains(where: { $0.isEnabled(context: context) }) else { return nil }
        if commands == [.pivot] {
            return bi("Xoay cột: chọn cột thuộc tính trước, cột giá trị sau", "Pivot: select attribute column first, then value column")
        }
        if item.id.hasSuffix(".mergeColumns") {
            return bi("Chọn ít nhất 2 cột để gộp", "Select at least two columns to merge")
        }
        if item.id.hasSuffix(".convertToList") {
            return bi("Chọn đúng 1 cột để chuyển thành danh sách", "Select a single column to convert to a list")
        }
        if item.id.hasSuffix(".format") || item.id.hasSuffix(".extract") || item.id.hasSuffix(".splitColumn") || item.id.hasSuffix(".parse") {
            return bi("Chọn cột kiểu văn bản phù hợp", "Select a compatible text column")
        }
        if item.id == "add.statistics" {
            return bi("Chọn ít nhất 2 cột số để tính thống kê theo dòng", "Select at least two numeric columns for row statistics")
        }
        if item.id.hasSuffix(".statistics") || item.id.hasSuffix(".standard") || item.id.hasSuffix(".scientific")
            || item.id.hasSuffix(".trigonometry") || item.id.hasSuffix(".rounding") || item.id.hasSuffix(".information") {
            return bi("Chọn cột kiểu số phù hợp", "Select a compatible numeric column")
        }
        if item.id.hasSuffix(".date") { return bi("Chọn 1 cột kiểu Ngày/Giờ hoặc văn bản (Parse)", "Select a single Date/DateTime or text (Parse) column") }
        if item.id.hasSuffix(".time") { return bi("Chọn 1 cột kiểu Giờ/Ngày giờ hoặc văn bản (Parse)", "Select a single Time/DateTime or text (Parse) column") }
        if item.id.hasSuffix(".duration") { return bi("Chọn 1 cột kiểu Khoảng thời gian (Duration)", "Select a single Duration column") }
        return bi("Chọn ít nhất một cột", "Select at least one column")
    }

    private func perform(_ target: PQTarget) {
        switch target {
        case .command(let command): onCommand(command)
        case .action(let action): onAction(action)
        }
    }
}
