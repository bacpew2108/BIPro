import ColumnStore
import Foundation
import MEngine

/// Bộ chuyển dữ liệu lưới xem trước sang TSV để sao chép vào bảng tạm (K2-B01, K2-B02, K2-B03, K2-B05).
/// Khớp quan sát W0 (`QUAN-SAT.md`): có dòng tiêu đề, CRLF giữa các hàng, `null` cho ô null và chuỗi rỗng cho ô lỗi.
public enum PreviewGridClipboard {
    public static func cellText(table: TableData, row: Int, column: Int) -> String {
        guard table.columns.indices.contains(column), row >= 0, row < table.rowCount else { return "" }
        if table.error(row: row, column: column) != nil { return "" }
        let value = table.value(row: row, column: column)
        if case .blank = value { return "null" }
        if let source = NavigatorFormat.sourceCell(value, table.columns[column].sourceType) {
            return sanitizeTSVField(source)
        }
        return sanitizeTSVField(NavigatorFormat.cell(value))
    }

    public static func tsv(table: TableData, columns: [String]) -> String {
        let selectedSet = Set(columns)
        let indices = table.columns.indices.filter { selectedSet.contains(table.columns[$0].name) }
        guard !indices.isEmpty else { return "" }
        var lines: [String] = []
        lines.reserveCapacity(table.rowCount + 1)
        lines.append(indices.map { sanitizeTSVField(table.columns[$0].name) }.joined(separator: "\t"))
        for row in 0..<table.rowCount {
            let cells = indices.map { colIdx in
                cellText(table: table, row: row, column: colIdx)
            }
            lines.append(cells.joined(separator: "\t"))
        }
        return lines.joined(separator: "\r\n")
    }

    public static func tsvEntireTable(_ table: TableData) -> String {
        tsv(table: table, columns: table.columns.map(\.name))
    }

    private static func sanitizeTSVField(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
    }
}
