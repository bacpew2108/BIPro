import ColumnStore
import MEngine
import SwiftUI

/// Hộp lọc ở mũi tên tiêu đề cột (K2-B08): sắp xếp, xoá sắp xếp/lọc, Remove Empty,
/// menu Text/Number/Date Filters, ô tìm, Select All (3 trạng thái), báo chưa đủ và Load more.
struct ColumnFilterPopover: View {
    @Bindable var model: ColumnFilterModel
    var scrollable: Bool = true
    let onSort: (Bool) -> Void
    let onClearStep: () -> Void
    let onRemoveEmpty: () -> Void
    let onOpenFilterRows: (FilterOperator, FilterOperator?) -> Void
    let onCommit: (StepCommand) -> Void
    let onCancel: () -> Void
    /// Clear Filter; mặc định như Clear Sort.
    var onClearFilter: (() -> Void)? = nil
    /// Mục chạy ngay trong menu lọc theo kiểu (Is Earliest…).
    var onRun: (StepCommand) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.Palette.accent)
                Text(model.columnName)
                    .font(DS.Typeface.headlineSmall)
                    .foregroundStyle(DS.Palette.label)
                    .lineLimit(1)
                Spacer()
            }

            // Top action rows (Sort, Clear, Remove Empty, Type Filters)
            VStack(alignment: .leading, spacing: 2) {
                actionRow(
                    icon: "arrow.up",
                    title: bi("Sắp xếp tăng dần", "Sort Ascending"),
                    enabled: true,
                    disabledReason: nil,
                    axPart: "sortAsc"
                ) {
                    onSort(false)
                }

                actionRow(
                    icon: "arrow.down",
                    title: bi("Sắp xếp giảm dần", "Sort Descending"),
                    enabled: true,
                    disabledReason: nil,
                    axPart: "sortDesc"
                ) {
                    onSort(true)
                }

                actionRow(
                    icon: "arrow.up.arrow.down.circle",
                    title: bi("Xoá sắp xếp", "Clear Sort"),
                    enabled: model.hasActiveSort && model.canClearCurrentStep,
                    disabledReason: bi("Cột này chưa có sắp xếp ở bước hiện tại", "No active sort on this column at the current step"),
                    axPart: "clearSort"
                ) {
                    onClearStep()
                }

                Divider().padding(.vertical, 2)

                actionRow(
                    icon: "line.3.horizontal.decrease.circle.fill",
                    title: bi("Xoá lọc", "Clear Filter"),
                    enabled: model.hasActiveFilter && model.canClearCurrentStep,
                    disabledReason: bi("Cột này chưa có bộ lọc ở bước hiện tại", "No active filter on this column at the current step"),
                    axPart: "clearFilter"
                ) {
                    if let onClearFilter { onClearFilter() } else { onClearStep() }
                }

                actionRow(
                    icon: "text.badge.minus",
                    title: bi("Xoá giá trị trống", "Remove Empty"),
                    enabled: true,
                    disabledReason: nil,
                    axPart: "removeEmpty"
                ) {
                    onRemoveEmpty()
                }

                filterRowsSubmenu
            }

            Divider()

            // Search box
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.Palette.tertiaryLabel)

                if scrollable {
                    TextField(bi("Tìm kiếm…", "Search…"), text: $model.searchText)
                        .textFieldStyle(.plain)
                        .font(DS.Typeface.bodySmall)
                        .axID(AXID.pqColumnFilter("search"))
                } else {
                    Text(model.searchText.isEmpty ? bi("Tìm kiếm…", "Search…") : model.searchText)
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(model.searchText.isEmpty ? DS.Palette.tertiaryLabel : DS.Palette.label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !model.searchText.isEmpty {
                    Button {
                        model.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(DS.Palette.tertiaryLabel)
                    }
                    .buttonStyle(.plain).biHover()
                    .help(bi("Xoá tìm kiếm", "Clear search"))
                    .axID(AXID.pqColumnFilter("clearSearch"))
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.canvas))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))

            // Value checkboxes list
            VStack(alignment: .leading, spacing: 0) {
                // Select All / Select All Search Results row
                Button {
                    model.toggleSelectAll()
                } label: {
                    HStack(spacing: 6) {
                        triStateCheckbox(model.selectAllState)
                        Text(model.isSearching
                             ? bi("(Chọn tất cả kết quả tìm kiếm)", "(Select All Search Results)")
                             : bi("(Chọn tất cả)", "(Select All)"))
                            .font(DS.Typeface.bodySmall)
                            .fontWeight(.medium)
                            .foregroundStyle(DS.Palette.label)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.biPlain(.row))
                .axID(AXID.pqColumnFilter("selectAll"))

                Divider()

                Group {
                    if model.visibleOptions.isEmpty {
                        Text(bi("Không có giá trị phù hợp", "No matching values"))
                            .font(DS.Typeface.labelSmall)
                            .foregroundStyle(DS.Palette.tertiaryLabel)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 16)
                    } else if scrollable {
                        ScrollView {
                            valueRows(limit: model.visibleOptions.count)
                        }
                    } else {
                        valueRows(limit: min(model.visibleOptions.count, 7))
                    }
                }
                .frame(height: 152, alignment: .top)
                .clipped()
            }
            .background(DS.Palette.canvas)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.control))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.control).strokeBorder(DS.Palette.separator))

            // Completeness / Load more strip
            completenessBanner

            // Footer
            HStack(spacing: 8) {
                Spacer()
                Button(bi("Huỷ", "Cancel")) {
                    onCancel()
                }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .axID(AXID.pqColumnFilter("cancel"))

                let command = model.buildCommand()
                Button("OK") {
                    if let cmd = command {
                        onCommit(cmd)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(command == nil)
                .keyboardShortcut(.defaultAction)
                .axID(AXID.pqColumnFilter("ok"))
            }
            .padding(.top, 2)
        }
        .padding(12)
        .frame(width: 286)
        .background(DS.Palette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.tile))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.tile).strokeBorder(DS.Palette.separator))
        .popoverElevation()
    }

    @ViewBuilder
    private func actionRow(icon: String, title: String, enabled: Bool, disabledReason: String?, axPart: String, action: @escaping () -> Void) -> some View {
        let label = HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(enabled ? DS.Palette.accent : DS.Palette.tertiaryLabel)
                .frame(width: 14)
            Text(title)
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(enabled ? DS.Palette.label : DS.Palette.tertiaryLabel)
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)

        if enabled {
            Button(action: action) { label }
                .buttonStyle(.biPlain(.row))
                .axID(AXID.pqColumnFilter(axPart))
        } else {
            Button {} label: { label }
                .buttonStyle(.plain)   // biHover-exempt: nút vô hiệu, không hover
                .disabled(true)
                .help(disabledReason ?? "")
                .axID(AXID.pqColumnFilter(axPart))
        }
    }

    @ViewBuilder
    private var filterRowsSubmenu: some View {
        let title = ColumnFilterModel.filterSubmenuTitle(for: model.daxType, sourceType: model.sourceType).localized
        let entries = ColumnFilterModel.filterSubmenuEntries(for: model.daxType, sourceType: model.sourceType)
        let rowFace = HStack(spacing: 8) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 11))
                .foregroundStyle(DS.Palette.accent)
                .frame(width: 14)
            Text(title)
                .font(DS.Typeface.bodySmall)
                .foregroundStyle(DS.Palette.label)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(DS.Palette.tertiaryLabel)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)

        if scrollable {
            Menu {
                ForEach(entries) { entry in
                    if entry.separatorBefore { Divider() }
                    if entry.children.isEmpty {
                        filterEntryButton(entry)
                    } else {
                        Menu(entry.title.localized) {
                            ForEach(entry.children) { child in
                                if child.separatorBefore { Divider() }
                                filterEntryButton(child)
                            }
                        }
                    }
                }
            } label: {
                rowFace
            }
            .menuStyle(.button)
            .buttonStyle(.biPlain(.row))
            .menuIndicator(.hidden)
            .axID(AXID.pqColumnFilter("typeFilters"))
        } else {
            rowFace
        }
    }

    private func filterEntryButton(_ entry: ColumnFilterOperatorMenuEntry) -> some View {
        Button(entry.title.localized) {
            if let command = entry.command(for: model.columnName) {
                onRun(command)
            } else {
                onOpenFilterRows(entry.initialOperator, entry.secondOperator)
            }
        }
    }

    private func valueRows(limit: Int) -> some View {
        let items = Array(model.visibleOptions.prefix(limit))
        return VStack(alignment: .leading, spacing: 1) {
            ForEach(items) { option in
                let isChecked = model.selectedIDs.contains(option.id)
                Button {
                    model.toggleOption(option.id)
                } label: {
                    HStack(spacing: 6) {
                        CheckboxMark(isOn: isChecked)
                        Text(option.label)
                            .font(DS.Typeface.bodySmall)
                            .italic(option.literal == .null)
                            .foregroundStyle(option.literal == .null ? DS.Palette.secondaryLabel : DS.Palette.label)
                            .lineLimit(1)
                        Spacer()
                        if let count = option.count {
                            Text("\(count)")
                                .font(DS.Typeface.mono)
                                .foregroundStyle(DS.Palette.tertiaryLabel)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                }
                .buttonStyle(.biPlain(.row))
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var completenessBanner: some View {
        switch model.completeness {
        case .complete:
            EmptyView()
        case .previewMayBeIncomplete:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.Palette.warning)
                    Text(bi("Danh sách có thể chưa đầy đủ.", "List may be incomplete."))
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                    Spacer()
                    if model.isLoadingMore {
                        ProgressView()
                            .controlSize(.small)
                    } else if !model.hasLoadedMore {
                        Button(bi("Tải thêm", "Load more")) {
                            Task { @MainActor in
                                await model.loadMore()
                            }
                        }
                        .buttonStyle(.plain).biHover()
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.accent)
                        .axID(AXID.pqColumnFilter("loadMore"))
                    }
                }
                if let err = model.loadMoreError {
                    Text(err)
                        .font(DS.Typeface.labelSmall)
                        .foregroundStyle(DS.Palette.danger)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.warning.opacity(0.08)))
        case .distinctLimitReached(let limit):
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.Palette.secondaryLabel)
                Text(bi("Đã đạt giới hạn \(limit) giá trị.", "Limit of \(limit) values reached."))
                    .font(DS.Typeface.labelSmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: DS.Radius.control).fill(DS.Palette.chrome))
            .axID(AXID.pqColumnFilter("limitReached"))
        }
    }

    @ViewBuilder
    private func triStateCheckbox(_ state: ColumnFilterSelectAllState) -> some View {
        switch state {
        case .all:
            CheckboxMark(isOn: true)
        case .none:
            CheckboxMark(isOn: false)
        case .some:
            ZStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(DS.Palette.accent)
                    .frame(width: 14, height: 14)
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 8, height: 2)
            }
        }
    }
}
