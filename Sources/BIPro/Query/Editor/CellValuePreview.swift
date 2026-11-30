import ColumnStore
import Foundation
import MEngine

/// Mô hình dữ liệu cho khung xem trước giá trị ô ở đáy lưới Power Query
/// (khớp `QueryResultDetailsPaneControl` trên Power BI Desktop 2.160).
public struct CellValuePreview: Equatable, Sendable {
    public struct Coordinates: Equatable, Sendable {
        public let row: Int
        public let column: Int

        public init(row: Int, column: Int) {
            self.row = row
            self.column = column
        }
    }

    public struct RecordField: Equatable, Sendable {
        public let name: String
        public let value: String
    }

    public enum Content: Equatable, Sendable {
        case scalar(text: String, isNull: Bool)
        case error(message: String)
        case record(fields: [RecordField], totalCount: Int)
        case list(items: [String], totalCount: Int)
        case table(columns: [String], rows: [[String]], totalRowCount: Int)
        case binary(byteCount: Int, preview: String)
    }

    public let coordinates: Coordinates
    public let columnName: String
    public let typeLabel: String
    public let content: Content
    public let canDrillDown: Bool
    /// Văn bản đầy đủ để sao chép vào bộ nhớ tạm.
    public let copyText: String

    /// Dựng bản xem trước cho ô `(row, column)` trong `table`.
    public static func make(from table: TableData, row: Int, column: Int,
                            maxPreviewItems: Int = 50, maxTableRows: Int = 12) -> CellValuePreview? {
        guard table.columns.indices.contains(column), row >= 0, row < table.rowCount else { return nil }
        let col = table.columns[column]
        let coords = Coordinates(row: row, column: column)

        if let error = table.error(row: row, column: column) {
            return CellValuePreview(
                coordinates: coords,
                columnName: col.name,
                typeLabel: biN("Lỗi", "Error"),
                content: .error(message: error),
                canDrillDown: false,
                copyText: error
            )
        }

        if let nestedTables = table.nested[column], nestedTables.indices.contains(row) {
            return tablePreview(nestedTables[row], coordinates: coords, columnName: col.name, maxRows: maxTableRows)
        }

        if table.structured[column] != nil {
            let mval = MTables.cell(table, row: row, column: column)
            return structuredPreview(mval, coordinates: coords, columnName: col.name,
                                     maxItems: maxPreviewItems, maxTableRows: maxTableRows)
        }

        let stored = table.value(row: row, column: column)
        if case .blank = stored {
            return CellValuePreview(
                coordinates: coords,
                columnName: col.name,
                typeLabel: QueryEditorFormat.typeBadge(col.data.type, source: col.sourceType),
                content: .scalar(text: "null", isNull: true),
                canDrillDown: false,
                copyText: ""
            )
        }

        let formatted: String
        if let sourceFormatted = NavigatorFormat.sourceCell(stored, col.sourceType) {
            formatted = sourceFormatted
        } else if case .string(let raw) = stored {
            formatted = raw
        } else {
            formatted = NavigatorFormat.cell(stored)
        }
        return CellValuePreview(
            coordinates: coords,
            columnName: col.name,
            typeLabel: QueryEditorFormat.typeBadge(col.data.type, source: col.sourceType),
            content: .scalar(text: formatted, isNull: false),
            canDrillDown: false,
            copyText: formatted
        )
    }

    private static func tablePreview(_ sub: TableData, coordinates: Coordinates, columnName: String,
                                     maxRows: Int) -> CellValuePreview {
        let colNames = sub.columns.map(\.name)
        let shownRows = min(sub.rowCount, maxRows)
        var rows: [[String]] = []
        rows.reserveCapacity(shownRows)
        for r in 0..<shownRows {
            var line: [String] = []
            line.reserveCapacity(sub.columns.count)
            for c in 0..<sub.columns.count {
                if let err = sub.error(row: r, column: c) {
                    line.append("Error: \(err)")
                } else {
                    let v = sub.value(row: r, column: c)
                    if case .blank = v {
                        line.append("null")
                    } else {
                        line.append(NavigatorFormat.sourceCell(v, sub.columns[c].sourceType) ?? NavigatorFormat.cell(v))
                    }
                }
            }
            rows.append(line)
        }
        let headerLine = colNames.joined(separator: "\t")
        let bodyLines = rows.map { $0.joined(separator: "\t") }
        let copy = ([headerLine] + bodyLines).joined(separator: "\n")
        return CellValuePreview(
            coordinates: coordinates,
            columnName: columnName,
            typeLabel: biN("Bảng (\(sub.rowCount) dòng)", "Table (\(sub.rowCount) rows)"),
            content: .table(columns: colNames, rows: rows, totalRowCount: sub.rowCount),
            canDrillDown: true,
            copyText: copy
        )
    }

    private static func structuredPreview(_ value: MValue, coordinates: Coordinates, columnName: String,
                                          maxItems: Int, maxTableRows: Int) -> CellValuePreview {
        switch value {
        case .table(let sub):
            return tablePreview(sub, coordinates: coordinates, columnName: columnName, maxRows: maxTableRows)
        case .record(let fields):
            let shown = fields.prefix(maxItems).map { RecordField(name: $0.name, value: formatMValue($0.value)) }
            let copy = shown.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
            return CellValuePreview(
                coordinates: coordinates,
                columnName: columnName,
                typeLabel: biN("Bản ghi (\(fields.count) trường)", "Record (\(fields.count) fields)"),
                content: .record(fields: shown, totalCount: fields.count),
                canDrillDown: true,
                copyText: copy
            )
        case .list(let items):
            let shown = items.prefix(maxItems).map(formatMValue)
            return CellValuePreview(
                coordinates: coordinates,
                columnName: columnName,
                typeLabel: biN("Danh sách (\(items.count) mục)", "List (\(items.count) items)"),
                content: .list(items: shown, totalCount: items.count),
                canDrillDown: true,
                copyText: shown.joined(separator: "\n")
            )
        case .binary(let data):
            let utf8 = String(data: data.prefix(256), encoding: .utf8)
            let hex = data.prefix(32).map { String(format: "%02X", $0) }.joined(separator: " ")
            let preview = utf8 ?? hex
            return CellValuePreview(
                coordinates: coordinates,
                columnName: columnName,
                typeLabel: biN("Nhị phân (\(data.count) byte)", "Binary (\(data.count) bytes)"),
                content: .binary(byteCount: data.count, preview: preview),
                canDrillDown: true,
                copyText: preview
            )
        case .error(let err):
            let msg = "\(err.reason): \(err.message)"
            return CellValuePreview(
                coordinates: coordinates,
                columnName: columnName,
                typeLabel: biN("Lỗi", "Error"),
                content: .error(message: msg),
                canDrillDown: false,
                copyText: msg
            )
        case .null:
            return CellValuePreview(
                coordinates: coordinates,
                columnName: columnName,
                typeLabel: "null",
                content: .scalar(text: "null", isNull: true),
                canDrillDown: false,
                copyText: ""
            )
        default:
            let text = formatMValue(value)
            return CellValuePreview(
                coordinates: coordinates,
                columnName: columnName,
                typeLabel: value.kindName,
                content: .scalar(text: text, isNull: false),
                canDrillDown: false,
                copyText: text
            )
        }
    }

    private static func formatMValue(_ value: MValue) -> String {
        switch value {
        case .null: return "null"
        case .text(let s): return s
        case .logical(let b): return b ? "TRUE" : "FALSE"
        case .number(let d): return NavigatorFormat.cell(.double(d))
        case .currency(let c): return NavigatorFormat.cell(.currency(c))
        case .date(let d): return NavigatorFormat.sourceCell(.dateTime(d), .date) ?? NavigatorFormat.cell(.dateTime(d))
        case .dateTime(let d): return NavigatorFormat.cell(.dateTime(d))
        case .time(let s): return NavigatorFormat.sourceCell(.dateTime(s / 86400.0), .time) ?? "\(s)s"
        case .duration(let s): return NavigatorFormat.sourceCell(.double(s / 86400.0), .duration) ?? "\(s)s"
        case .dateTimeZone(let serial, let offsetMinutes):
            let sign = offsetMinutes >= 0 ? "+" : "-"
            let absMin = abs(offsetMinutes)
            let base = NavigatorFormat.cell(.dateTime(serial))
            return String(format: "%@ %@%02d:%02d", base, sign, absMin / 60, absMin % 60)
        case .table(let t): return biN("[Bảng: \(t.rowCount) dòng × \(t.columns.count) cột]", "[Table: \(t.rowCount) rows × \(t.columns.count) cols]")
        case .record(let fields): return biN("[Bản ghi: \(fields.count) trường]", "[Record: \(fields.count) fields]")
        case .list(let items): return biN("[Danh sách: \(items.count) mục]", "[List: \(items.count) items]")
        case .binary(let data): return biN("[Nhị phân: \(data.count) byte]", "[Binary: \(data.count) bytes]")
        case .error(let err): return "\(err.reason): \(err.message)"
        default: return value.kindName
        }
    }
}
