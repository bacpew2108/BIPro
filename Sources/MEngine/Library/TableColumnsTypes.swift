// Phase F: Trợ giúp chuyển đổi kiểu cột cho Table.TransformColumnTypes.
import PBIXKit
import Foundation
import ColumnStore

enum TableColumnsTypesHelper {
    private static let localeNames = Set(Locale.availableIdentifiers.map { $0.lowercased().replacingOccurrences(of: "-", with: "_") })

    static func locale(from value: MValue) throws -> Locale? {
        let culture: MValue
        if case .record(let fields) = value {
            culture = fields.first { $0.name == "Culture" }?.value ?? .null
        } else {
            culture = value
        }
        if case .null = culture { return nil }
        guard case .text(let identifier) = culture,
              identifier.isEmpty || localeNames.contains(identifier.lowercased().replacingOccurrences(of: "-", with: "_")) else {
            throw MError.expression(lt("Table.TransformColumnTypes: thiết đặt vùng không hợp lệ", "Table.TransformColumnTypes: invalid culture"))
        }
        return Locale(identifier: identifier.isEmpty ? "en_US_POSIX" : identifier)
    }

    static func transformColumn(
        col: TableColumn,
        colIdx: Int,
        targetType: MType,
        table: TableData,
        locale: Locale?,
        newErrorMask: inout [Int: [Int: String]]
    ) throws -> TableColumn {
        let rowCount = table.rowCount
        let existingErrors = table.errorMask[colIdx] ?? [:]
        var colErrors: [Int: String] = existingErrors

        func normalizedNumber(_ text: String) -> String {
            let grouping = locale?.groupingSeparator ?? ","
            let decimal = locale?.decimalSeparator ?? "."
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: grouping, with: "")
                .replacingOccurrences(of: decimal, with: ".")
        }

        func number(_ text: String) -> Double? {
            guard let number = Double(normalizedNumber(text)), number.isFinite else { return nil }
            return number
        }

        func currency(_ text: String) -> Int64? {
            let input = normalizedNumber(text)
            guard let finite = Double(input), finite.isFinite,
                  var decimal = Decimal(string: input, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
            var scaled = Decimal()
            guard NSDecimalMultiplyByPowerOf10(&scaled, &decimal, 4, .bankers) == .noError else { return nil }
            var rounded = Decimal()
            NSDecimalRound(&rounded, &scaled, 0, .bankers)
            guard rounded >= Decimal(Int64.min), rounded <= Decimal(Int64.max) else { return nil }
            return NSDecimalNumber(decimal: rounded).int64Value
        }

        let dateFormats: [DateFormatter]
        if let locale, targetType.kind == .date || targetType.kind == .datetime || targetType.kind == .datetimezone {
            dateFormats = [DateFormatter.Style.medium, .short, .none].map { timeStyle in
                let formatter = DateFormatter()
                formatter.locale = locale
                formatter.calendar = Calendar(identifier: .gregorian)
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
                formatter.dateStyle = .short
                formatter.timeStyle = timeStyle
                return formatter
            }
        } else {
            dateFormats = []
        }

        let isoDateFormats: [DateFormatter]
        if !dateFormats.isEmpty {
            isoDateFormats = ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd", "yyyy/MM/dd"].map { format in
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
                formatter.dateFormat = format
                return formatter
            }
        } else {
            isoDateFormats = []
        }

        func dateSerial(_ text: String) -> Double? {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if locale == nil { return ValueDateHelper.parseDateString(trimmed) }
            let startsWithYear = trimmed.prefix(while: \.isNumber).count == 4
            for formatter in (startsWithYear ? isoDateFormats : dateFormats) {
                if let date = formatter.date(from: trimmed) { return date.timeIntervalSince1970 / 86_400 + 25_569 }
            }
            return nil
        }

        let newColumnData: ColumnData

        switch targetType.kind {
        case .int64, .int32, .int16, .int8:
            var vals: [Int64?] = []
            vals.reserveCapacity(rowCount)
            for r in 0..<rowCount {
                if let _ = existingErrors[r] {
                    vals.append(nil)
                    continue
                }
                let cell = MTables.cell(table, row: r, column: colIdx)
                switch cell {
                case .null:
                    vals.append(nil)
                case .number(let d):
                    if d == d.rounded() && abs(d) < 9.2e18 {
                        vals.append(Int64(d))
                    } else {
                        colErrors[r] = "DataFormat.Error: We couldn't convert to Number. Details: \(d)"
                        vals.append(nil)
                    }
                case .currency(let c):
                    let d = Double(c) / 10_000
                    if d == d.rounded() && abs(d) < 9.2e18 {
                        vals.append(Int64(d))
                    } else {
                        colErrors[r] = "DataFormat.Error: We couldn't convert to Number. Details: \(d)"
                        vals.append(nil)
                    }
                case .logical(let b):
                    vals.append(b ? 1 : 0)
                case .text(let s):
                    let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        vals.append(nil)
                    } else {
                        if let d = number(trimmed), d == d.rounded() && abs(d) < 9.2e18 {
                            vals.append(Int64(d))
                        } else {
                            colErrors[r] = "DataFormat.Error: We couldn't convert to Number. Details: \(s)"
                            vals.append(nil)
                        }
                    }
                case .date(let d), .dateTime(let d):
                    vals.append(Int64(d.rounded()))
                default:
                    colErrors[r] = "DataFormat.Error: We couldn't convert to Number. Details: \(cell.kindName)"
                    vals.append(nil)
                }
            }
            newColumnData = ColumnBuilder.integers(vals)

        case .number, .double, .decimal, .percentage:
            var vals: [Double?] = []
            vals.reserveCapacity(rowCount)
            for r in 0..<rowCount {
                if let _ = existingErrors[r] {
                    vals.append(nil)
                    continue
                }
                let cell = MTables.cell(table, row: r, column: colIdx)
                switch cell {
                case .null:
                    vals.append(nil)
                case .number(let d):
                    vals.append(d)
                case .currency(let c):
                    vals.append(Double(c) / 10_000)
                case .logical(let b):
                    vals.append(b ? 1.0 : 0.0)
                case .text(let s):
                    let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        vals.append(nil)
                    } else {
                        let percent = targetType.kind == .percentage && trimmed.hasSuffix("%")
                        let numericText = percent ? String(trimmed.dropLast()) : trimmed
                        if let d = number(numericText) {
                            vals.append(percent ? d / 100 : d)
                        } else {
                            colErrors[r] = "DataFormat.Error: We couldn't convert to Number. Details: \(s)"
                            vals.append(nil)
                        }
                    }
                case .date(let d), .dateTime(let d), .duration(let d):
                    vals.append(d)
                default:
                    colErrors[r] = "DataFormat.Error: We couldn't convert to Number. Details: \(cell.kindName)"
                    vals.append(nil)
                }
            }
            newColumnData = ColumnBuilder.doubles(vals)

        case .currency:
            var vals: [Int64?] = []
            vals.reserveCapacity(rowCount)
            for r in 0..<rowCount {
                if let _ = existingErrors[r] {
                    vals.append(nil)
                    continue
                }
                let cell = MTables.cell(table, row: r, column: colIdx)
                let converted: Int64?
                switch cell {
                case .null:
                    vals.append(nil)
                    continue
                case .currency(let c):
                    converted = c
                case .number(let d):
                    // String(Double) dùng dấu chấm, độc lập locale nguồn.
                    var scaled = MRounding.round(d, digits: 4, mode: 4) * 10_000
                    scaled.round()
                    converted = Int64(exactly: scaled)
                case .text(let s):
                    converted = currency(s)
                default:
                    converted = nil
                }
                if converted == nil {
                    colErrors[r] = "DataFormat.Error: " + lt("Không đổi được sang Number.", "We couldn't convert to Number.")
                }
                vals.append(converted)
            }
            newColumnData = ColumnBuilder.currency(vals)

        case .date:
            var vals: [Double?] = []
            vals.reserveCapacity(rowCount)
            for r in 0..<rowCount {
                if let _ = existingErrors[r] {
                    vals.append(nil)
                    continue
                }
                let cell = MTables.cell(table, row: r, column: colIdx)
                switch cell {
                case .null:
                    vals.append(nil)
                case .date(let d):
                    vals.append(floor(d))
                case .dateTime(let d):
                    vals.append(floor(d)) // [SUY ĐOÁN phần giờ]: bỏ phần giờ
                case .text(let s):
                    if let serial = dateSerial(s) {
                        vals.append(floor(serial))
                    } else {
                        colErrors[r] = "DataFormat.Error: We couldn't convert to Date. Details: \(s)"
                        vals.append(nil)
                    }
                default:
                    colErrors[r] = "DataFormat.Error: We couldn't convert to Date. Details: \(cell.kindName)"
                    vals.append(nil)
                }
            }
            newColumnData = ColumnBuilder.dateTimes(vals)

        case .datetime:
            var vals: [Double?] = []
            vals.reserveCapacity(rowCount)
            for r in 0..<rowCount {
                if let _ = existingErrors[r] {
                    vals.append(nil)
                    continue
                }
                let cell = MTables.cell(table, row: r, column: colIdx)
                switch cell {
                case .null:
                    vals.append(nil)
                case .dateTime(let d), .date(let d), .time(let d):
                    // Time chỉ có phần ngày phân số, nên DateTime dùng ngày gốc 1899-12-30.
                    vals.append(d)
                case .text(let s):
                    if let serial = dateSerial(s) {
                        vals.append(serial)
                    } else {
                        colErrors[r] = "DataFormat.Error: We couldn't convert to DateTime. Details: \(s)"
                        vals.append(nil)
                    }
                default:
                    colErrors[r] = "DataFormat.Error: We couldn't convert to DateTime. Details: \(cell.kindName)"
                    vals.append(nil)
                }
            }
            newColumnData = ColumnBuilder.dateTimes(vals)

        case .time, .datetimezone, .duration, .binary:
            let convert = ColumnTypeFormats.converter(for: targetType.kind, locale: locale)
            var values: [MValue] = []
            values.reserveCapacity(rowCount)
            for row in 0..<rowCount {
                if row.isMultiple(of: 1024) { try MCancellation.check() }
                if existingErrors[row] != nil {
                    values.append(.null)
                } else if let value = convert(MTables.cell(table, row: row, column: colIdx)) {
                    values.append(value)
                } else {
                    colErrors[row] = ColumnTypeFormats.conversionError(targetType.kind)
                    values.append(.null)
                }
            }
            newColumnData = try MTables.column(values, type: targetType, name: col.name)

        case .text:
            var vals: [String?] = []
            vals.reserveCapacity(rowCount)
            for r in 0..<rowCount {
                if let _ = existingErrors[r] {
                    vals.append(nil)
                    continue
                }
                let cell = MTables.cell(table, row: r, column: colIdx)
                switch cell {
                case .null:
                    vals.append(nil)
                case .text(let s):
                    vals.append(s)
                case .number(let d):
                    if d.isNaN { vals.append("NaN") }
                    else if d.isInfinite { vals.append(d > 0 ? "Infinity" : "-Infinity") }
                    else if d == d.rounded() && abs(d) < 9.2e18 {
                        vals.append(String(Int64(d)))
                    } else {
                        vals.append(String(format: "%g", d))
                    }
                case .currency(let c):
                    let d = Double(c) / 10_000
                    if d == d.rounded() && abs(d) < 9.2e18 {
                        vals.append(String(Int64(d)))
                    } else {
                        vals.append(String(format: "%g", d))
                    }
                case .logical(let b):
                    vals.append(b ? "true" : "false")
                case .date(let d):
                    let civil = ValueDateHelper.civilFromSerial(d)
                    vals.append(String(format: "%04d-%02d-%02d", civil.year, civil.month, civil.day))
                case .dateTime(let d):
                    let datePart = floor(d)
                    let timePart = (d - datePart) * 86_400
                    let civil = ValueDateHelper.civilFromSerial(datePart)
                    let secs = timePart.isFinite ? Int(timePart.rounded()) : 0
                    let h = (secs / 3600) % 24
                    let m = (secs / 60) % 60
                    let s = secs % 60
                    vals.append(String(format: "%04d-%02d-%02d %02d:%02d:%02d", civil.year, civil.month, civil.day, h, m, s))
                case .time, .dateTimeZone, .duration, .binary:
                    if case .text(let formatted) = try? ValueText.textFrom(cell) {
                        vals.append(formatted)
                    } else {
                        colErrors[r] = "DataFormat.Error: " + lt("Không đổi được sang Text.", "We couldn't convert to Text.")
                        vals.append(nil)
                    }
                default:
                    vals.append(String(describing: cell))
                }
            }
            newColumnData = ColumnBuilder.strings(vals)

        case .logical:
            var vals: [Bool?] = []
            vals.reserveCapacity(rowCount)
            for r in 0..<rowCount {
                if let _ = existingErrors[r] {
                    vals.append(nil)
                    continue
                }
                let cell = MTables.cell(table, row: r, column: colIdx)
                switch cell {
                case .null:
                    vals.append(nil)
                case .logical(let b):
                    vals.append(b)
                case .text(let s):
                    let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if lower == "true" { vals.append(true) }
                    else if lower == "false" { vals.append(false) }
                    else {
                        colErrors[r] = "DataFormat.Error: We couldn't convert to Boolean. Details: \(s)"
                        vals.append(nil)
                    }
                default:
                    colErrors[r] = "DataFormat.Error: We couldn't convert to Boolean. Details: \(cell.kindName)"
                    vals.append(nil)
                }
            }
            newColumnData = ColumnBuilder.booleans(vals)

        default:
            throw MError.unsupported(lt("kiểu cột \(targetType.kind.rawValue)", "column type \(targetType.kind.rawValue)"))
        }

        if !colErrors.isEmpty {
            newErrorMask[colIdx] = colErrors
        } else {
            newErrorMask.removeValue(forKey: colIdx)
        }

        let sourceType: MSourceType? = switch targetType.kind {
        case .date: .date
        case .datetime: .dateTime
        case .time: .time
        case .datetimezone: .dateTimeZone
        case .duration: .duration
        case .binary: .binary
        default: nil
        }
        return TableColumn(name: col.name, data: newColumnData, sourceType: sourceType)
    }
}
