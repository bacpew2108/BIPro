// Phase F (T049): giá trị dựng sẵn của ngôn ngữ (không thuộc thư viện hàm của gói F-MFUN): `#table`, `#date`, `#datetime`,
// `#time`, `#duration` và hằng kiểu (`Int64.Type`, ...).

import PBIXKit
import ColumnStore
import Foundation

enum MBuiltins {
    static func value(named name: String) -> MValue? {
        if let type = MType.libraryConstants[name] { return .type(type) }
        if let constant = BinaryLibrary.constant(named: name) { return constant }
        switch name {
        case "#table": return .function(table)
        case "#date": return .function(date)
        case "#datetime": return .function(dateTime)
        case "#datetimezone": return .function(dateTimeZone)
        case "#time": return .function(time)
        case "#duration": return .function(duration)
        case "#binary": return .function(binary)
        // Hằng số của thư viện chuẩn (tài liệu M): Order.Ascending 0 / Descending 1; QuoteStyle.None 0 / Csv 1.
        case "Order.Ascending", "QuoteStyle.None": return .number(0)
        case "Order.Descending", "QuoteStyle.Csv": return .number(1)
        // JoinKind (Inner 0, LeftOuter 1, RightOuter 2, FullOuter 3, LeftAnti 4, RightAnti 5) và GroupKind (Local 0, Global 1): tài liệu M.
        case "JoinKind.Inner": return .number(0)
        case "JoinKind.LeftOuter", "GroupKind.Global": return .number(1)
        case "JoinKind.RightOuter": return .number(2)
        case "JoinKind.FullOuter": return .number(3)
        case "JoinKind.LeftAnti": return .number(4)
        case "JoinKind.RightAnti": return .number(5)
        case "JoinKind.LeftSemi": return .number(6)
        case "GroupKind.Local": return .number(0)
        // ExtraValues (List 0, Error 1, Ignore 2) và MissingField (Error 0, Ignore 1, UseNull 2): tài liệu M.
        case "ExtraValues.List", "MissingField.Error": return .number(0)
        case "ExtraValues.Error", "MissingField.Ignore": return .number(1)
        case "ExtraValues.Ignore", "MissingField.UseNull": return .number(2)
        // RoundingMode (Desktop 2.159, quan sát 2026-11-17): Up 0, Down 1, AwayFromZero 2, TowardZero 3, ToEven 4.
        case "RoundingMode.Up": return .number(0)
        case "RoundingMode.Down": return .number(1)
        case "RoundingMode.AwayFromZero": return .number(2)
        case "RoundingMode.TowardZero": return .number(3)
        case "RoundingMode.ToEven": return .number(4)
        default: return nil
        }
    }

    private static func ints(_ args: [MValue], _ names: [String]) throws -> [Double] {
        try zip(args, names).map { value, name in
            guard let n = MOperators.number(value), n.isFinite, abs(n) < 1e9, n == n.rounded() || name == "giây" else {
                throw MError.expression(lt("Giá trị \(name) phải là số", "The value \(name) must be a number"))
            }
            return n
        }
    }

    private static let table = MFunction(
        name: "#table", parameters: [MParameter(name: "columns"), MParameter(name: "rows")], observed: true
    ) { args in
        var names: [String] = []
        var types: [MType?] = []
        switch args[0] {
        case .list(let items):
            for item in items {
                guard case .text(let name) = item else { throw MError.expression(lt("Tên cột của #table phải là text", "Column names of #table must be text")) }
                names.append(name)
                types.append(nil)
            }
        case .type(let type) where type.kind == .table:
            for field in type.fields {
                names.append(field.name)
                types.append(field.type)
            }
        default:
            throw MError.unsupported(lt("#table với tham số cột kiểu \(args[0].kindName)", "#table with a column parameter of type \(args[0].kindName)"))
        }
        guard case .list(let rowValues) = args[1] else { throw MError.expression(lt("Các hàng của #table phải là danh sách", "The rows of #table must be a list")) }
        var rows: [[MValue]] = []
        for (index, row) in rowValues.enumerated() {
            if case .error(let e) = row { throw e }
            guard case .list(let cells) = row else { throw MError.expression(lt("Hàng \(index + 1) của #table phải là danh sách", "Row \(index + 1) of #table must be a list")) }
            guard cells.count == names.count else {
                throw MError.expression(lt("Số cột của hàng \(index + 1) (\(cells.count)) khác số cột của bảng (\(names.count))", "Row \(index + 1) has \(cells.count) columns but the table has \(names.count)"))
            }
            rows.append(cells)
        }
        return .table(try MTables.build(names: names, types: types, rows: rows))
    }

    private static let date = MFunction(
        name: "#date", parameters: [MParameter(name: "year"), MParameter(name: "month"), MParameter(name: "day")], observed: true
    ) { args in
        let v = try ints(args, ["năm", "tháng", "ngày"])
        guard let serial = MDates.serial(year: Int(v[0]), month: Int(v[1]), day: Int(v[2])) else {
            if !(1...12).contains(Int(v[1])) { throw MError.expression(lt("Giá trị tháng không hợp lệ: \(Int(v[1]))", "Invalid month value: \(Int(v[1]))")) }
            throw MError.expression(lt("Ngày không tồn tại: \(Int(v[0]))-\(Int(v[1]))-\(Int(v[2]))", "The date doesn't exist: \(Int(v[0]))-\(Int(v[1]))-\(Int(v[2]))"))
        }
        return .date(serial)
    }

    private static let dateTime = MFunction(
        name: "#datetime", parameters: ["year", "month", "day", "hour", "minute", "second"].map { MParameter(name: $0) }, observed: true
    ) { args in
        let v = try ints(args, ["năm", "tháng", "ngày", "giờ", "phút", "giây"])
        guard let serial = MDates.serial(year: Int(v[0]), month: Int(v[1]), day: Int(v[2])) else {
            throw MError.expression(lt("Giá trị tháng hoặc ngày không hợp lệ", "Invalid month or day value"))
        }
        return .dateTime(serial + (v[3] * 3600 + v[4] * 60 + v[5]) / 86_400)
    }

    private static let time = MFunction(
        name: "#time", parameters: ["hour", "minute", "second"].map { MParameter(name: $0) }, observed: true
    ) { args in
        let v = try ints(args, ["giờ", "phút", "giây"])
        return .time((v[0] * 3600 + v[1] * 60 + v[2]) / 86_400)
    }

    private static let dateTimeZone = MFunction(
        name: "#datetimezone",
        parameters: ["year", "month", "day", "hour", "minute", "second", "zoneHours", "zoneMinutes"].map { MParameter(name: $0) },
        observed: true
    ) { args in
        let values = try ints(args, ["năm", "tháng", "ngày", "giờ", "phút", "giây", "giờ múi", "phút múi"])
        let hours = Int(values[6]), minutes = Int(values[7])
        // W0 đo offset âm gồm giờ và phút. [SUY ĐOÁN] biên offset và dấu của hai phần.
        guard abs(minutes) < 60, !(hours < 0 && minutes > 0 || hours > 0 && minutes < 0),
              (0..<24).contains(values[3]), (0..<60).contains(values[4]), (0..<60).contains(values[5]),
              let day = MDates.serial(year: Int(values[0]), month: Int(values[1]), day: Int(values[2])),
              let result = ColumnTypeFormats.zoned(day + (values[3] * 3600 + values[4] * 60 + values[5]) / 86_400,
                                                   offset: hours * 60 + minutes) else {
            throw MError.expression(lt("Literal DateTimeZone không hợp lệ", "Invalid DateTimeZone literal"))
        }
        return result
    }

    private static let binary = MFunction(
        name: "#binary", parameters: [MParameter(name: "bytes")], observed: true
    ) { args in
        guard case .list(let items) = args[0] else {
            throw MError.expression(lt("#binary cần danh sách byte", "#binary requires a list of bytes"))
        }
        let bytes = try items.map { item -> UInt8 in
            if case .error(let error) = item { throw error }
            guard let number = MOperators.number(item), let byte = UInt8(exactly: number) else {
                throw MError.expression(lt("Byte trong #binary phải là số nguyên từ 0 tới 255", "Each #binary byte must be an integer from 0 to 255"))
            }
            return byte
        }
        return .binary(Data(bytes))
    }

    private static let duration = MFunction(
        name: "#duration", parameters: ["days", "hours", "minutes", "seconds"].map { MParameter(name: $0) }, observed: true
    ) { args in
        let v = try ints(args, ["ngày", "giờ", "phút", "giây"])
        return .duration(v[0] + (v[1] * 3600 + v[2] * 60 + v[3]) / 86_400)
    }
}
