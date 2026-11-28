import ColumnStore
import CoreGraphics
import Foundation
import MEngine

/// Yêu cầu cuộn lưới ngang tới một cột cụ thể (K2-B07 Go to Column).
struct ColumnScrollRequest: Equatable, Sendable {
    let id = UUID()
    let column: String
}

/// Quản lý bề rộng cột, tự khít (auto-fit) và kéo đổi thứ tự cột trong lưới xem trước (K2-B06).
/// Tách khỏi View để test độc lập và giữ chi phí O(1) mỗi ô khi cuộn 1.000 × 30.
struct ColumnLayoutModel: Equatable, Sendable {
    static let defaultWidth: CGFloat = 140
    static let minWidth: CGFloat = 56
    static let maxWidth: CGFloat = 480
    static let maxAutoFitWidth: CGFloat = 420

    private(set) var widths: [String: CGFloat] = [:]

    func width(for column: String) -> CGFloat {
        widths[column] ?? Self.defaultWidth
    }

    func widthsArray(for columns: [String]) -> [CGFloat] {
        columns.map { widths[$0] ?? Self.defaultWidth }
    }

    mutating func setWidth(_ width: CGFloat, for column: String) {
        widths[column] = Self.clamp(width)
    }

    mutating func resize(column: String, startWidth: CGFloat, delta: CGFloat) {
        widths[column] = Self.clamp(startWidth + delta)
    }

    /// Bấm đúp mép cột: ước lượng chiều rộng vừa tiêu đề và tối đa `sampleLimit` dòng đầu,
    /// giữ thời gian tính rất nhỏ kể cả khi bảng có 1.000 dòng × 30 cột.
    @discardableResult
    mutating func autoFit(column: String, in table: TableData, sampleLimit: Int = 200) -> CGFloat {
        // Bề rộng tiêu đề: biểu tượng kiểu + khoảng trống + tên cột + mũi tên lọc
        var maxWidthNeeded = CGFloat(column.count) * 7.6 + 64
        if let colIdx = table.index(ofColumn: column) {
            let sourceType = table.columns[colIdx].sourceType
            let limit = min(table.rowCount, sampleLimit)
            for row in 0..<limit {
                let text: String
                if table.error(row: row, column: colIdx) != nil {
                    text = "Error"
                } else {
                    let val = table.value(row: row, column: colIdx)
                    if case .blank = val {
                        text = "null"
                    } else if let special = NavigatorFormat.sourceCell(val, sourceType) {
                        text = special
                    } else {
                        text = NavigatorFormat.cell(val)
                    }
                }
                let estimated = CGFloat(text.count) * 7.2 + 22
                if estimated > maxWidthNeeded {
                    maxWidthNeeded = estimated
                    if maxWidthNeeded >= Self.maxAutoFitWidth { break }
                }
            }
        }
        let fitted = min(max(maxWidthNeeded.rounded(.up), Self.minWidth), Self.maxAutoFitWidth)
        widths[column] = fitted
        return fitted
    }

    /// Kéo cột `source` sang vị trí của cột `target`. Trả thứ tự mới hoặc `nil` nếu không đổi.
    static func reordered(columns: [String], moving source: String, to target: String) -> [String]? {
        guard source != target,
              let srcIdx = columns.firstIndex(of: source),
              let dstIdx = columns.firstIndex(of: target) else { return nil }
        var updated = columns
        let moved = updated.remove(at: srcIdx)
        updated.insert(moved, at: dstIdx)
        return updated == columns ? nil : updated
    }

    static func reorderCommand(columns: [String], moving source: String, to target: String) -> StepCommand? {
        reordered(columns: columns, moving: source, to: target).map { .reorderColumns($0) }
    }

    private static func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value.rounded(), Self.minWidth), Self.maxWidth)
    }
}
