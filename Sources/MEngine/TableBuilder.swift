// Phase F (T049): cầu nối giữa giá trị M (`MValue`) và `TableData`, dùng cho `#table`, thư viện `Table.*` và nạp nguồn.

import PBIXKit
import ColumnStore
import Foundation
import Synchronization

public enum MTables {
    /// Kiểu M của cột khi dựng lại từ các giá trị do `cell` trả về.
    static func type(of column: TableColumn) -> MType {
        let kind: MType.Kind = switch (column.sourceType, column.data.type) {
        case (.date, .dateTime): .date
        case (.time, .dateTime): .time
        case (.duration, .double): .duration
        case (.dateTimeZone, .string): .datetimezone
        case (.binary, .string): .binary
        default: column.data.type.mTypeKind
        }
        return MType(kind, isNullable: true)
    }

    /// Giá trị M của một ô. Ô lỗi trả `.error`.
    public static func value(_ stored: StoredValue) -> MValue {
        switch stored {
        case .blank: .null
        case .integer(let v): .number(Double(v))
        case .double(let v): .number(v)
        case .currency(let v): .currency(v)
        case .string(let v): .text(v)
        case .boolean(let v): .logical(v)
        case .dateTime(let v): .dateTime(v)
        }
    }

    /// Giá trị M của ô; ô có cấu trúc (bản ghi, danh sách, bảng của `TableData.structured`) trả nguyên giá trị đó.
    public static func cell(_ table: TableData, row: Int, column: Int) -> MValue {
        guard table.columns.indices.contains(column) else { return .null }
        if let message = table.error(row: row, column: column) {
            for reason in ["DataFormat.Error", "Expression.Error"] where message.hasPrefix(reason + ": ") {
                return .error(MError(reason: reason, message: String(message.dropFirst(reason.count + 2))))
            }
            return .error(MError.expression(message))
        }
        if let cells = table.structured[column] {
            if let value = cells[row] as? MValue { return value }
            if let deferred = cells[row] as? MDeferred { return deferred.value }
            return .null
        }
        let stored = table.value(row: row, column: column)
        switch (table.columns[column].sourceType, stored) {
        case (.date, .dateTime(let serial)): return .date(serial)
        case (.time, .dateTime(let serial)): return .time(ColumnTypeFormats.normalizedSeconds(in: serial - floor(serial)))
        case (.duration, .double(let days)): return .duration(ColumnTypeFormats.normalizedSeconds(in: days))
        case (.dateTimeZone, .string(let text)): return ColumnTypeFormats.zone(text) ?? .text(text)
        case (.binary, .string(let text)):
            if text.hasPrefix("\\x"), let bytes = try? BinaryLibrary.fromText.call([.text(String(text.dropFirst(2))), .number(1)]) {
                return bytes
            }
            return Data(base64Encoded: text).map(MValue.binary) ?? .text(text)
        default: return value(stored)
        }
    }

    /// Một hàng thành bản ghi `[Cột = giá trị, ...]`.
    /// Cột bảng lồng (sau NestedJoin hoặc `Excel.Workbook`) cho giá trị `.table` của dòng đó.
    public static func row(_ table: TableData, _ row: Int) -> MValue {
        .record(table.columns.indices.map { column in
            if let nested = table.nested[column], nested.indices.contains(row) { return MField(name: table.columns[column].name, value: .table(nested[row])) }
            return MField(name: table.columns[column].name, value: cell(table, row: row, column: column))
        })
    }

    /// Chữ hiển thị của giá trị đơn nằm lẫn trong cột có cấu trúc.
    static func scalarText(_ value: MValue) -> String {
        switch value {
        case .text(let s): return s
        case .number(let d): return d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d)
        case .currency(let c): return String(Double(c) / 10_000)
        case .logical(let b): return b ? "TRUE" : "FALSE"
        case .date(let serial):
            let civil = ValueDateHelper.civilFromSerial(serial)
            return String(format: "%04d-%02d-%02d", civil.year, civil.month, civil.day)
        case .dateTime(let serial):
            let wholeDay = floor(serial)
            let civil = ValueDateHelper.civilFromSerial(wholeDay)
            let secs = Int(((serial - wholeDay) * 86_400).rounded())
            return String(format: "%04d-%02d-%02d %02d:%02d:%02d", civil.year, civil.month, civil.day, secs / 3600, secs / 60 % 60, secs % 60)
        case .time(let serial):
            let secs = Int((serial * 86_400).rounded())
            return String(format: "%02d:%02d:%02d", secs / 3600, secs / 60 % 60, secs % 60)
        case .duration(let days): return ColumnTypeFormats.durationText(days) ?? String(days)
        case .dateTimeZone(let serial, let offset): return ColumnTypeFormats.zoneText(serial, offset: offset) ?? ""
        case .binary: return "Binary"
        default: return ""
        }
    }

    /// Giá trị có cấu trúc (không đặt được vào cột thường) và chữ giữ chỗ của nó trong lưới ("Record", "List", "Table" như Desktop).
    static func placeholder(_ value: MValue) -> String? {
        switch value {
        case .record: "Record"
        case .list: "List"
        case .table: "Table"
        case .function: "Function"
        case .type: "Type"
        default: nil
        }
    }

    public static func column(_ table: TableData, _ column: Int) -> MValue {
        .list((0..<table.rowCount).map { cell(table, row: $0, column: column) })
    }

    /// So sánh cấu trúc hai bảng (tên cột, kiểu, từng ô, ô lỗi).
    public static func identical(_ a: TableData, _ b: TableData) -> Bool {
        guard a.rowCount == b.rowCount, a.columns.count == b.columns.count, a.errorMask == b.errorMask else { return false }
        for c in a.columns.indices {
            guard a.columns[c].name == b.columns[c].name, a.columns[c].data.type == b.columns[c].data.type else { return false }
            for r in 0..<a.rowCount where a.value(row: r, column: c) != b.value(row: r, column: c) { return false }
        }
        return true
    }

    /// Dựng bảng từ các hàng giá trị. `types[i] == nil` thì suy kiểu cột từ giá trị (xem `inferType`).
    public static func build(names: [String], types: [MType?], rows: [[MValue]]) throws -> TableData {
        guard rows.allSatisfy({ $0.count == names.count }) else {
            throw MError.expression(lt("Số ô trong hàng không khớp số cột", "The row width doesn't match the column count"))
        }
        return try build(names: names, types: types, columns: names.indices.map { index in rows.map { $0[index] } })
    }

    /// Dựng bảng từ các cột giá trị. Cột có bản ghi, danh sách hoặc bảng (kiểu `any`) thành cột giữ chỗ kèm `TableData.structured` (kiểu khai
    /// báo `text` cũng nhận, vì cột giữ chỗ là cột chuỗi khi phép biến đổi khác chép lại kiểu cột).
    public static func build(names: [String], types: [MType?], columns values: [[MValue]], nested: [Int: [TableData]] = [:],
                             allowMixedAny: Bool = false) throws -> TableData {
        guard names.count == types.count, names.count == values.count else {
            throw MError.expression(lt("Số tên cột, số kiểu và số cột dữ liệu phải bằng nhau", "The column names, types and data must have the same count"))
        }
        var columns: [TableColumn] = []
        var mask: [Int: [Int: String]] = [:]
        var structured: [Int: [Int: any Sendable]] = [:]
        for (index, name) in names.enumerated() {
            var values = values[index]
            // Ô có giá trị lỗi (phần tử danh sách lỗi): ô trống kèm thông điệp trong `errorMask` (Desktop: lỗi ở ô, bảng vẫn có).
            for (row, value) in values.enumerated() {
                if case .error(let error) = value { mask[index, default: [:]][row] = error.message; values[row] = .null }
            }
            let declared = types[index]?.kind
            let mixedAny = (declared == nil || declared == .any || declared == .anynonnull)
                && (allowMixedAny || values.contains { value in
                    switch value {
                    case .dateTimeZone, .binary, .time, .duration: true
                    default: false
                    }
                }) && (try? inferType(values, name: name)) == nil
            if mixedAny || values.contains(where: { placeholder($0) != nil }) {
                guard declared == nil || declared == .any || declared == .anynonnull || declared == .text || declared == .record || declared == .list || declared == .table else {
                    throw MError.expression(lt("Giá trị không khớp kiểu \(declared!.rawValue) của cột '\(name)'", "A value doesn't match type \(declared!.rawValue) of column '\(name)'"))
                }
                var cells: [Int: any Sendable] = [:]
                var labels: [String?] = []
                for (row, value) in values.enumerated() {
                    if case .null = value { labels.append(nil); continue }
                    if let label = placeholder(value) {
                        cells[row] = value
                        labels.append(label)
                    } else {
                        // Cột lẫn giá trị đơn với bản ghi/danh sách: giữ giá trị đó dạng có cấu trúc, chữ là giá trị của nó.
                        cells[row] = value
                        labels.append(scalarText(value))
                    }
                }
                structured[index] = cells
                columns.append(TableColumn(name: name, data: ColumnBuilder.strings(labels)))
                continue
            }
            let type = try columnType(values, declared: types[index], name: name)
            let data = try column(values, type: type, name: name)
            var sourceType: MSourceType?
            switch type.kind {
            case .time: sourceType = .time
            case .duration: sourceType = .duration
            case .datetimezone: sourceType = .dateTimeZone
            case .binary: sourceType = .binary
            case .date, .datetime:
                let declaredKind = types[index]?.kind
                let canInfer = declaredKind == nil || declaredKind == .any || declaredKind == .anynonnull
                let onlyDates = canInfer && values.allSatisfy {
                    if case .date = $0 { return true }
                    return $0 == .null
                }
                if declaredKind == .date || onlyDates {
                    sourceType = .date
                } else {
                    sourceType = .dateTime
                }
            default: break
            }
            columns.append(TableColumn(name: name, data: data, sourceType: sourceType))
        }
        do {
            return try TableData(columns: columns, errorMask: mask, nested: nested, structured: structured)
        } catch TableDataError.duplicateColumn(let name) {
            throw MError.expression(lt("Tên cột trùng: \(name)", "Duplicate column name: \(name)"))
        } catch TableDataError.emptyColumnName {
            throw MError.expression(lt("Tên cột không được rỗng", "Column names can't be empty"))
        }
    }

    /// Cột kiểu `any`: suy từ giá trị. Toàn `null` → chuỗi. Lẫn nhiều kiểu → báo chưa hỗ trợ (không đoán).
    static func inferType(_ values: [MValue], name: String) throws -> MType {
        var kind: MType.Kind?
        for value in values {
            let k: MType.Kind
            switch value {
            case .null: continue
            case .number: k = .number
            case .currency: k = .currency
            case .text: k = .text
            case .logical: k = .logical
            case .date, .dateTime: k = .datetime
            case .time: k = .time
            case .duration: k = .duration
            case .dateTimeZone: k = .datetimezone
            case .binary: k = .binary
            case .error(let e): throw e
            default: throw MError.unsupported(lt("cột '\(name)' chứa giá trị không phải số, chuỗi, logic hoặc ngày", "column '\(name)' contains values that aren't numbers, text, logical or dates"))
            }
            if let kind, kind != k { throw MError.unsupported(lt("cột '\(name)' lẫn nhiều kiểu (any)", "column '\(name)' mixes several types (any)")) }
            kind = k
        }
        return MType(kind ?? .text, isNullable: true)
    }

    private static func columnType(_ values: [MValue], declared: MType?, name: String) throws -> MType {
        let explicit = declared.flatMap { $0.kind == .any || $0.kind == .anynonnull ? nil : $0 }
        return try explicit ?? inferType(values, name: name)
    }

    static func column(_ values: [MValue], type declared: MType?, name: String) throws -> ColumnData {
        let type = try columnType(values, declared: declared, name: name)
        func mismatch(_ v: MValue) -> MError { MError.expression(lt("Giá trị không khớp kiểu \(type.kind.rawValue) của cột '\(name)'", "A value doesn't match type \(type.kind.rawValue) of column '\(name)'")) }
        func number(_ v: MValue) throws -> Double? {
            switch v {
            case .null: return nil
            case .number(let d): return d
            case .currency(let c): return Double(c) / 10_000
            case .error(let e): throw e
            default: throw mismatch(v)
            }
        }
        switch type.kind {
        case .int64, .int32, .int16, .int8:
            return ColumnBuilder.integers(try values.map { v in
                guard let d = try number(v) else { return nil }
                guard d == d.rounded(), abs(d) < 9.2e18 else { throw MError.expression(lt("Giá trị \(d) không phải số nguyên (cột '\(name)')", "The value \(d) isn't an integer (column '\(name)')")) }
                return Int64(d)
            })
        case .number, .double, .decimal, .percentage, .any, .anynonnull:
            return ColumnBuilder.doubles(try values.map { try number($0) })
        case .currency:
            return ColumnBuilder.currency(try values.map { v in
                if case .currency(let amount) = v { return amount }
                guard let d = try number(v) else { return nil }
                guard let amount = Int64(exactly: (d * 10_000).rounded()) else { throw mismatch(v) }
                return amount
            })
        case .text:
            return ColumnBuilder.strings(try values.map { v in
                switch v {
                case .null: nil
                case .text(let s): s
                case .error(let e): throw e
                default: throw mismatch(v)
                }
            })
        case .logical:
            return ColumnBuilder.booleans(try values.map { v in
                switch v {
                case .null: nil
                case .logical(let b): b
                case .error(let e): throw e
                default: throw mismatch(v)
                }
            })
        case .date, .datetime:
            return ColumnBuilder.dateTimes(try values.map { v in
                switch v {
                case .null: nil
                case .date(let d), .dateTime(let d): d
                case .error(let e): throw e
                default: throw mismatch(v)
                }
            })
        case .time:
            return ColumnBuilder.dateTimes(try values.map { value in
                switch value {
                case .null: nil
                case .time(let serial) where (0..<1).contains(serial): serial
                default: throw mismatch(value)
                }
            })
        case .duration:
            return ColumnBuilder.doubles(try values.map { value in
                switch value {
                case .null: nil
                case .duration(let days) where ColumnTypeFormats.validDuration(days): days
                default: throw mismatch(value)
                }
            })
        case .datetimezone, .binary:
            return ColumnBuilder.strings(try values.map { value in
                switch (type.kind, value) {
                case (_, .null): return nil
                case (.datetimezone, .dateTimeZone(let serial, let offset)):
                    guard let text = ColumnTypeFormats.zoneText(serial, offset: offset) else { throw mismatch(value) }
                    return text
                case (.binary, .binary(let data)): return data.base64EncodedString()
                default: throw mismatch(value)
                }
            })
        default:
            throw MError.unsupported(lt("kiểu cột \(type.kind.rawValue)", "column type \(type.kind.rawValue)"))
        }
    }
}

/// Ô có cấu trúc tính trễ (T092): giá trị chỉ được tính ở lần đầu đọc ô (`MTables.cell`, `MTables.row`) rồi giữ lại. Dùng cho cột `Data`
/// của bảng điều hướng nguồn cơ sở dữ liệu: `Source{[Schema=…,Item=…]}[Data]` chỉ đọc bảng được chọn. Lỗi khi tính thành `.error`
/// (ném khi truy cập trường). `tag` mang thông tin nguồn cho hàm khác đọc lại (ví dụ `Value.NativeQuery` lấy địa chỉ máy chủ).
public final class MDeferred: Sendable {
    public let tag: (any Sendable)?
    private let compute: @Sendable () throws -> MValue
    private let cache = Mutex<MValue?>(nil)

    public init(tag: (any Sendable)?, compute: @escaping @Sendable () throws -> MValue) {
        self.tag = tag
        self.compute = compute
    }

    public var value: MValue {
        cache.withLock { cached in
            if let cached { return cached }
            let result: MValue
            do { result = try compute() } catch let error as MError { result = .error(error) } catch {
                result = .error(MError(reason: "DataSource.Error", message: error.localizedDescription))
            }
            cached = result
            return result
        }
    }
}
