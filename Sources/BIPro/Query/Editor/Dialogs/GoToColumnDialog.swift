import SwiftUI

/// Hộp thoại View ▸ Go to Column (K2-B07), khớp quan sát W0 (`go-to-column.png`, `go-to-column-search.png`).
struct GoToColumnDialog: View {
    @State private var model: GoToColumnModel
    var scrollable: Bool = true
    let onCommit: (String) -> Void
    let onCancel: () -> Void

    @FocusState private var searchFocused: Bool

    init(
        columns: [String],
        initialSelection: String? = nil,
        initialSearch: String = "",
        initialSortOrder: GoToColumnSortOrder = .original,
        scrollable: Bool = true,
        onCommit: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        var initial = GoToColumnModel(columns: columns, initialSelection: initialSelection)
        initial.sortOrder = initialSortOrder
        if !initialSearch.isEmpty {
            initial.updateSearch(initialSearch)
        }
        self._model = State(initialValue: initial)
        self.scrollable = scrollable
        self.onCommit = onCommit
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "tablecells")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(bi("Đi tới cột", "Go to Column"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Spacer()
            }

            Text(bi("Chọn cột muốn đi tới trong bảng xem trước.", "Select the column you want to go to."))
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.secondaryLabel)

            // Search bar + A/Z sort button
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.Palette.tertiaryLabel)

                    if scrollable {
                        TextField(
                            bi("Tìm cột…", "Search columns…"),
                            text: Binding(
                                get: { model.searchText },
                                set: { model.updateSearch($0) }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(DS.Typeface.body)
                        .focused($searchFocused)
                        .axID(AXID.pqGoToColumn("search"))
                    } else {
                        Text(model.searchText.isEmpty ? bi("Tìm cột…", "Search columns…") : model.searchText)
                            .font(DS.Typeface.body)
                            .foregroundStyle(model.searchText.isEmpty ? DS.Palette.tertiaryLabel : DS.Palette.label)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if !model.searchText.isEmpty {
                        Button {
                            model.updateSearch("")
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(DS.Palette.tertiaryLabel)
                        }
                        .buttonStyle(.plain).biHover()
                        .help(bi("Xoá tìm kiếm", "Clear search"))
                        .axID(AXID.pqGoToColumn("clear"))
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))

                Button {
                    model.toggleSortOrder()
                } label: {
                    HStack(spacing: 2) {
                        Text("A")
                            .font(.system(size: 10, weight: .semibold))
                        Image(systemName: "arrow.down")
                            .font(.system(size: 8, weight: .semibold))
                        Text("Z")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(model.sortOrder == .alphabetical ? DS.Palette.accent : DS.Palette.secondaryLabel)
                    .padding(.horizontal, 7)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Radius.control)
                            .fill(model.sortOrder == .alphabetical ? DS.Palette.selectionSoft : DS.Palette.chrome)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.Radius.control)
                            .strokeBorder(model.sortOrder == .alphabetical ? DS.Palette.accent : DS.Palette.separator)
                    )
                }
                .buttonStyle(.plain).biHover()
                .help(model.sortOrder == .alphabetical
                      ? bi("Sắp theo thứ tự tự nhiên", "Sort in natural order")
                      : bi("Sắp theo thứ tự A–Z", "Sort by name (A–Z)"))
                .accessibilityLabel(bi("Đổi thứ tự sắp xếp cột", "Toggle column sort order"))
                .axID(AXID.pqGoToColumn("sort"))
            }

            // Column list
            Group {
                if model.filteredColumns.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18))
                            .foregroundStyle(DS.Palette.tertiaryLabel)
                        Text(bi("Không tìm thấy cột phù hợp", "No matching columns"))
                            .font(DS.Typeface.bodySmall)
                            .foregroundStyle(DS.Palette.secondaryLabel)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if scrollable {
                    ScrollView {
                        columnListRows
                    }
                } else {
                    columnListRows
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .frame(height: 210)
            .background(DS.Palette.canvas)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.control))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))

            // Footer
            HStack(spacing: 8) {
                Spacer()
                Button(bi("Huỷ", "Cancel")) {
                    onCancel()
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .axID(AXID.pqGoToColumn("cancel"))

                Button("OK") {
                    if let selected = model.selectedColumn, model.canConfirm {
                        onCommit(selected)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canConfirm)
                .keyboardShortcut(.defaultAction)
                .axID(AXID.pqGoToColumn("ok"))
            }
            .padding(.top, 2)
        }
        .padding(16)
        .frame(width: 360)
        .background(DS.Palette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.tile))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.tile).strokeBorder(DS.Palette.separator))
        .onAppear {
            if scrollable {
                searchFocused = true
            }
        }
    }

    private var columnListRows: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(model.filteredColumns, id: \.self) { name in
                let isSelected = model.selectedColumn == name
                HStack(spacing: 8) {
                    Text(name)
                        .font(isSelected ? DS.Typeface.headlineSmall : DS.Typeface.body)
                        .foregroundStyle(isSelected ? .white : DS.Palette.label)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? DS.Palette.accent : Color.clear)
                .contentShape(Rectangle())
                .biHover(.row)
                .onTapGesture(count: 2) {   // biHover-exempt: dòng danh sách đã gắn .biHover(.row)
                    model.select(name)
                    onCommit(name)
                }
                .onTapGesture {   // biHover-exempt: dòng danh sách đã gắn .biHover(.row)
                    model.select(name)
                }
            }
        }
        .padding(.vertical, 3)
    }
}
