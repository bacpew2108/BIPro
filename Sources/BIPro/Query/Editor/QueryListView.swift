import SwiftUI

struct QueryListView: View {
    let state: QueryEditorState
    let existingTableNames: Set<String>
    var scrollable: Bool = true
    /// Phase J: nút `<` thu gọn khung Queries thành dải hẹp, như Power BI.
    @Binding var collapsed: Bool
    /// B-F1: thông báo người dùng vừa bấm trong khung Queries để bỏ tiêu điểm lưới.
    var onInteract: () -> Void = {}

    @State private var renamingQueryID: UUID? = nil
    @State private var renameText: String = ""
    @State private var renameError: String? = nil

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

    private var expanded: some View {
        VStack(spacing: 0) {
            header
                .hairline(.bottom)

            if let error = renameError {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.Palette.danger)
                    Text(error)
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.danger)
                        .lineLimit(2)
                    Spacer()
                    Button {
                        renameError = nil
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
        }
        .frame(width: 180)
        .background(
            DS.Palette.chrome
                .onTapGesture {   // biHover-exempt: vùng trống khung truy vấn, bỏ tiêu điểm lưới
                    onInteract()
                }
        )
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

    private var queryList: some View {
        VStack(spacing: 2) {
            ForEach(state.queries) { query in
                queryRow(query: query)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
    }

    private func queryRow(query: QueryModel) -> some View {
        let isSelected = query.id == state.selectedQueryID
        let hasErrors = query.steps.contains { state.stepErrors[$0.name] != nil }

        return HStack(spacing: 8) {
            Image(systemName: "tablecells")
                .font(.system(size: 13))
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
                    .opacity(query.enableLoad ? 1.0 : 0.7)
                    .lineLimit(1)
            }

            Spacer()

            if hasErrors {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? .white : DS.Palette.warning)
                    .help(bi("Truy vấn có bước lỗi", "Query has step errors"))
            }
        }
        .padding(.horizontal, 8)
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

            Button(bi("Đổi tên…", "Rename…")) {
                onInteract()
                renamingQueryID = query.id
                renameText = query.name
                renameError = nil
            }
        }
    }

    private func commitRename(query: QueryModel) {
        // Ô chữ ghi thêm lần nữa sau khi nhả bàn phím.
        guard renamingQueryID == query.id else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != query.name {
            if let error = state.renameQuery(query.id, to: trimmed, existingTableNames: existingTableNames) {
                renameError = error
            } else {
                renameError = nil
            }
        }
        renamingQueryID = nil
    }
}
