import Foundation

/// Thứ tự hiển thị cột trong hộp Go to Column (K2-B07).
enum GoToColumnSortOrder: Equatable, Sendable {
    case original
    case alphabetical
}

/// Model test được cho hộp thoại View ▸ Go to Column (K2-B07).
struct GoToColumnModel: Equatable, Sendable {
    let allColumns: [String]
    var searchText: String = ""
    var sortOrder: GoToColumnSortOrder = .original
    var selectedColumn: String?

    init(columns: [String], initialSelection: String? = nil) {
        self.allColumns = columns
        if let initialSelection, columns.contains(initialSelection) {
            self.selectedColumn = initialSelection
        } else {
            self.selectedColumn = columns.first
        }
    }

    var filteredColumns: [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched: [String]
        if query.isEmpty {
            matched = allColumns
        } else {
            matched = allColumns.filter { $0.localizedCaseInsensitiveContains(query) }
        }
        switch sortOrder {
        case .original:
            return matched
        case .alphabetical:
            return matched.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
    }

    mutating func updateSearch(_ text: String) {
        searchText = text
        reconcileSelection()
    }

    mutating func toggleSortOrder() {
        sortOrder = (sortOrder == .original) ? .alphabetical : .original
        reconcileSelection()
    }

    mutating func select(_ column: String) {
        guard filteredColumns.contains(column) else { return }
        selectedColumn = column
    }

    var canConfirm: Bool {
        guard let selectedColumn else { return false }
        return filteredColumns.contains(selectedColumn)
    }

    private mutating func reconcileSelection() {
        let current = filteredColumns
        if let sel = selectedColumn, current.contains(sel) {
            return
        }
        selectedColumn = current.first
    }
}
