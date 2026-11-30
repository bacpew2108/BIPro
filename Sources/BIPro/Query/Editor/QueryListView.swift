import SwiftUI

struct QueryListView: View {
    let state: QueryEditorState
    let existingTableNames: Set<String>
    var scrollable: Bool = true
    /// Phase J: nút `<` thu gọn khung Queries thành dải hẹp, như Power BI.
    @Binding var collapsed: Bool
    /// B-F1: thông báo người dùng vừa bấm trong khung Queries để bỏ tiêu điểm lưới.
    var onInteract: () -> Void = {}
    /// Phase K1-02 / K5-02: mở hộp thuộc tính truy vấn / tạo hàm cho truy vấn đang chọn.
    var onOpenProperties: (UUID) -> Void = { _ in }
    var onCreateFunction: (UUID) -> Void = { _ in }

    @State private var searchText: String = ""
    @State private var collapsedGroupIDs: Set<UUID> = []
    @State private var renamingQueryID: UUID? = nil
    @State private var renameText: String = ""
    @State private var errorBanner: String? = nil
    @State private var groupDialogMode: GroupDialogMode? = nil

    private enum GroupDialogMode: Identifiable {
        case create(parentID: UUID?)
        case edit(QueryGroup)

        var id: String {
            switch self {
            case .create(let pid): return "new-\(pid?.uuidString ?? "root")"
            case .edit(let g): return "edit-\(g.id.uuidString)"
            }
        }
    }

    var body: some View {
        if collapsed { collapsedStrip } else { expanded }
    }

    private var collapseButton: some View {
        Button { collapsed.toggle() } label: {
            Image(systemName: collapsed ? "chevron.right" : "chevron.left")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DS.Palette.secondaryLabel)
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain).biHover()
        .help(collapsed ? bi("Mở khung Queries", "Expand Queries pane") : bi("Thu gọn khung Queries", "Collapse Queries pane"))
        .accessibilityLabel(collapsed ? bi("Mở khung Queries", "Expand Queries pane") : bi("Thu gọn khung Queries", "Collapse Queries pane"))
        .axID(AXID.pqQueriesCollapse)
    }

    private var collapsedStrip: some View {
        VStack(spacing: 12) {
            collapseButton
            Text(bi("Truy vấn", "Queries"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.secondaryLabel)
                .fixedSize()
                .rotationEffect(.degrees(-90))
                .frame(width: 24, height: 80)
            Spacer()
        }
        .padding(.top, 8)
        .frame(width: 30)
        .frame(maxHeight: .infinity)
        .background(DS.Palette.chrome)
    }

    private var filteredQueries: [QueryModel] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return state.queries }
        return state.queries.filter { $0.name.lowercased().contains(needle) }
    }

    private var expanded: some View {
        VStack(spacing: 0) {
            header
                .hairline(.bottom)

            if scrollable {
                searchBar
                    .hairline(.bottom)
            }

            if let error = errorBanner {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.Palette.danger)
                    Text(error)
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.danger)
                        .lineLimit(3)
                    Spacer()
                    Button {
                        errorBanner = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9))
                            .foregroundStyle(DS.Palette.secondaryLabel)
                    }
                    .buttonStyle(.plain).biHover()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(DS.Palette.danger.opacity(0.08))
                .hairline(.bottom)
            }

            Group {
                if scrollable {
                    ScrollView(.vertical) {
                        queryList
                    }
                } else {
                    queryList
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .contextMenu {
                Button(bi("Truy vấn trống mới", "New Blank Query")) {
                    onInteract()
                    handleEditResult(state.newBlankQuery().map { _ in () })
                }
                Button(bi("Nhóm mới…", "New Group…")) {
                    onInteract()
                    groupDialogMode = .create(parentID: nil)
                }
            }
        }
        .frame(width: 196)
        .background(
            DS.Palette.chrome
                .onTapGesture {   // biHover-exempt: vùng trống khung truy vấn, bỏ tiêu điểm lưới
                    onInteract()
                }
        )
        .sheet(item: $groupDialogMode) { mode in
            switch mode {
            case .create(let parentID):
                QueryGroupDialog(isNew: true, onCommit: { name, desc in
                    switch state.createQueryGroup(name: name, parentID: parentID) {
                    case .success(let gid):
                        if !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            _ = state.setQueryGroupProperties(gid, name: name, description: desc)
                        }
                        groupDialogMode = nil
                        return nil
                    case .failure(.rejected(let msg)):
                        return msg
                    case .failure(.hasDependents(let deps)):
                        return deps.joined(separator: ", ")
                    }
                }, onCancel: { groupDialogMode = nil })
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            case .edit(let group):
                QueryGroupDialog(isNew: false, initialName: group.name, initialDescription: group.description, onCommit: { name, desc in
                    switch state.setQueryGroupProperties(group.id, name: name, description: desc) {
                    case .success:
                        groupDialogMode = nil
                        return nil
                    case .failure(.rejected(let msg)):
                        return msg
                    case .failure(.hasDependents(let deps)):
                        return deps.joined(separator: ", ")
                    }
                }, onCancel: { groupDialogMode = nil })
                .preferredColorScheme(AppPreferences.shared.preferredColorScheme)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(bi("Truy vấn [\(state.queries.count)]", "Queries [\(state.queries.count)]"))
                .font(DS.Typeface.headlineSmall)
                .foregroundStyle(DS.Palette.label)
                .lineLimit(1)

            Spacer()

            collapseButton
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
    }

    private var searchBar: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10))
                .foregroundStyle(DS.Palette.tertiaryLabel)
            TextField(bi("Tìm truy vấn…", "Search queries…"), text: $searchText)
                .textFieldStyle(.plain)
                .font(DS.Typeface.bodySmall)
                .accessibilityIdentifier("bipro.pq.queries.search")
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                }
                .buttonStyle(.plain).biHover()
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(DS.Palette.canvas.opacity(0.6))
    }

    private var queryList: some View {
        VStack(alignment: .leading, spacing: 2) {
            let rootGroups = state.queryGroups.filter { $0.parentID == nil }
            ForEach(rootGroups) { group in
                groupSection(group, depth: 0)
            }
            let ungrouped = filteredQueries.filter { q in
                guard let gid = q.groupID else { return true }
                return !state.queryGroups.contains(where: { $0.id == gid })
            }
            if !rootGroups.isEmpty && !ungrouped.isEmpty {
                Text(bi("Truy vấn khác [\(ungrouped.count)]", "Other Queries [\(ungrouped.count)]"))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.tertiaryLabel)
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
            }
            ForEach(ungrouped) { query in
                queryRow(query: query, indent: 0)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
    }

    private func groupSection(_ group: QueryGroup, depth: Int) -> AnyView {
        let isCollapsed = collapsedGroupIDs.contains(group.id)
        let children = state.queryGroups.filter { $0.parentID == group.id }
        let memberQueries = filteredQueries.filter { $0.groupID == group.id }
        return AnyView(
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .frame(width: 12)
                    Image(systemName: "folder")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.Palette.accent)
                    Text("\(group.name) [\(memberQueries.count)]")
                        .font(DS.Typeface.headlineSmall)
                        .foregroundStyle(DS.Palette.label)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.leading, CGFloat(depth * 12) + 4)
                .padding(.trailing, 6)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
                .biHover(.row)
                .help(group.description)
                .onTapGesture {
                    onInteract()
                    if isCollapsed { collapsedGroupIDs.remove(group.id) } else { collapsedGroupIDs.insert(group.id) }
                }
                .contextMenu {
                    Button(bi("Nhóm con mới…", "New Subgroup…")) {
                        onInteract()
                        groupDialogMode = .create(parentID: group.id)
                    }
                    Button(bi("Thuộc tính…", "Properties…")) {
                        onInteract()
                        groupDialogMode = .edit(group)
                    }
                    Divider()
                    Button(bi("Bỏ nhóm (Xoá thư mục)", "Ungroup")) {
                        onInteract()
                        handleEditResult(state.deleteQueryGroup(group.id))
                    }
                }

                if !isCollapsed {
                    ForEach(children) { child in
                        groupSection(child, depth: depth + 1)
                    }
                    ForEach(memberQueries) { query in
                        queryRow(query: query, indent: depth + 1)
                    }
                }
            }
        )
    }

    private func queryRow(query: QueryModel, indent: Int) -> some View {
        let isSelected = query.id == state.selectedQueryID
        let hasErrors = query.steps.contains { state.stepErrors[$0.name] != nil }
        let isFunc = state.functionParameterNames(of: query.id) != nil
        let indexInQueries = state.queries.firstIndex(where: { $0.id == query.id })

        return HStack(spacing: 7) {
            Image(systemName: isFunc ? "function" : "tablecells")
                .font(.system(size: 12))
                .foregroundStyle(isSelected ? .white : DS.Palette.accent)

            if renamingQueryID == query.id {
                TextField("", text: $renameText, onCommit: {
                    commitRename(query: query)
                })
                .textFieldStyle(.roundedBorder)
                .font(DS.Typeface.body)
            } else {
                Text(query.name)
                    .font(isSelected ? DS.Typeface.headlineSmall : DS.Typeface.body)
                    .foregroundStyle(isSelected ? .white : (query.enableLoad ? DS.Palette.label : DS.Palette.secondaryLabel))
                    .italic(!query.enableLoad)
                    .opacity(query.enableLoad ? 1.0 : 0.75)
                    .lineLimit(1)
            }

            Spacer()

            if !query.queryDescription.isEmpty {
                Image(systemName: "info.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(isSelected ? Color.white.opacity(0.85) : DS.Palette.tertiaryLabel)
                    .help(query.queryDescription)
            }

            if hasErrors {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? .white : DS.Palette.warning)
                    .help(bi("Truy vấn có bước lỗi", "Query has step errors"))
            }
        }
        .padding(.leading, CGFloat(indent * 12) + 8)
        .padding(.trailing, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: DS.Radius.control)
            .fill(isSelected ? DS.Palette.accent : Color.clear))
        .contentShape(Rectangle())
        .biHover(.row)
        .onTapGesture {
            onInteract()
            state.selectQuery(query.id)
        }
        .contextMenu {
            Button(bi("Đổi tên…", "Rename…")) {
                onInteract()
                renamingQueryID = query.id
                renameText = query.name
                errorBanner = nil
            }
            Button(bi("Xoá", "Delete")) {
                onInteract()
                handleEditResult(state.deleteQuery(query.id))
            }
            Button(bi("Nhân bản", "Duplicate")) {
                onInteract()
                handleEditResult(state.duplicateQuery(query.id).map { _ in () })
            }
            Button(bi("Tham chiếu", "Reference")) {
                onInteract()
                handleEditResult(state.referenceQuery(query.id).map { _ in () })
            }

            Divider()

            if !isFunc {
                Button {
                    onInteract()
                    state.setEnableLoad(query.id, !query.enableLoad)
                } label: {
                    if query.enableLoad {
                        Label(bi("Bật tải vào mô hình", "Enable load"), systemImage: "checkmark")
                    } else {
                        Text(bi("Bật tải vào mô hình", "Enable load"))
                    }
                }

                Button {
                    onInteract()
                    if let props = state.queryProperties(of: query.id) {
                        var next = props
                        next.includeInRefresh.toggle()
                        handleEditResult(state.setQueryProperties(next, for: query.id))
                    }
                } label: {
                    if query.enableLoad && query.includeInRefresh {
                        Label(bi("Bao gồm khi làm mới báo cáo", "Include in report refresh"), systemImage: "checkmark")
                    } else {
                        Text(bi("Bao gồm khi làm mới báo cáo", "Include in report refresh"))
                    }
                }
                .disabled(!query.enableLoad)

                Button(bi("Tạo hàm…", "Create Function…")) {
                    onInteract()
                    onCreateFunction(query.id)
                }
            }

            Divider()

            if let idx = indexInQueries {
                Button(bi("Chuyển lên", "Move Up")) {
                    onInteract()
                    handleEditResult(state.moveQuery(query.id, to: idx - 1))
                }
                .disabled(idx == 0)

                Button(bi("Chuyển xuống", "Move Down")) {
                    onInteract()
                    handleEditResult(state.moveQuery(query.id, to: idx + 1))
                }
                .disabled(idx >= state.queries.count - 1)
            }

            Menu(bi("Chuyển vào nhóm", "Move to Group")) {
                Button(bi("Nhóm mới…", "New Group…")) {
                    onInteract()
                    groupDialogMode = .create(parentID: nil)
                }
                if query.groupID != nil {
                    Button(bi("Ngoài nhóm (Gốc)", "Ungrouped (Root)")) {
                        onInteract()
                        handleEditResult(state.moveQuery(query.id, toGroup: nil))
                    }
                }
                if !state.queryGroups.isEmpty {
                    Divider()
                    ForEach(state.queryGroups) { group in
                        Button(group.name) {
                            onInteract()
                            handleEditResult(state.moveQuery(query.id, toGroup: group.id))
                        }
                        .disabled(query.groupID == group.id)
                    }
                }
            }

            Divider()

            Button(bi("Thuộc tính…", "Properties…")) {
                onInteract()
                onOpenProperties(query.id)
            }
        }
    }

    private func handleEditResult(_ result: Result<Void, QueryEditError>) {
        switch result {
        case .success:
            errorBanner = nil
        case .failure(.rejected(let msg)):
            errorBanner = msg
        case .failure(.hasDependents(let deps)):
            let list = deps.joined(separator: ", ")
            errorBanner = biN("Không thể xoá vì đang được dùng bởi: \(list)", "Can't delete because it is referenced by: \(list)")
        }
    }

    private func commitRename(query: QueryModel) {
        // Ô chữ ghi thêm lần nữa sau khi nhả bàn phím.
        guard renamingQueryID == query.id else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != query.name {
            if let error = state.renameQuery(query.id, to: trimmed, existingTableNames: existingTableNames) {
                errorBanner = error
            } else {
                errorBanner = nil
            }
        }
        renamingQueryID = nil
    }
}
