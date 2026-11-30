// Phase F: Thư viện hàm M nhóm Date.
import PBIXKit
import Foundation
import ColumnStore

enum ValueDateHelper {
    static func civilFromSerial(_ serial: Double) -> (year: Int, month: Int, day: Int) {
        // Ngày ngoài phạm vi (vô cực, NaN) không được làm sập app: kẹp về khoảng hợp lệ của M (năm 1–9999).
        let z = Int(floor(serial.isFinite ? min(max(serial, -693_593), 2_958_465) : 0)) + 693_899
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        let year = m <= 2 ? y + 1 : y
        return (year, m, d)
    }

    static func parseDateString(_ s: String) -> Double? {
        // Hỗ trợ YYYY-MM-DD hoặc YYYY/MM/DD
        let parts = s.split(whereSeparator: { $0 == "-" || $0 == "/" })
        guard parts.count >= 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2].prefix(2)) else {
            return nil
        }
        return MDates.serial(year: y, month: m, day: d)
    }
}

enum ValueDate {
    static let functions: [MFunction] = [
        // [SUY ĐOÁN]
        MFunction(
            name: "Date.Year",
            parameters: [MParameter(name: "dateTime")],
            observed: false
        ) { args in
            switch args[0] {
            case .null: return .null
            // Giá trị kèm múi giờ đọc ngày ghi trong nó (Desktop không đổi múi).
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _):
                let civil = ValueDateHelper.civilFromSerial(d)
                return .number(Double(civil.year))
            default:
                throw MError.expression(lt("Date.Year: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.Year: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Date.Month",
            parameters: [MParameter(name: "dateTime")],
            observed: false
        ) { args in
            switch args[0] {
            case .null: return .null
            // Giá trị kèm múi giờ đọc ngày ghi trong nó (Desktop không đổi múi).
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _):
                let civil = ValueDateHelper.civilFromSerial(d)
                return .number(Double(civil.month))
            default:
                throw MError.expression(lt("Date.Month: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.Month: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Date.Day",
            parameters: [MParameter(name: "dateTime")],
            observed: false
        ) { args in
            switch args[0] {
            case .null: return .null
            // Giá trị kèm múi giờ đọc ngày ghi trong nó (Desktop không đổi múi).
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _):
                let civil = ValueDateHelper.civilFromSerial(d)
                return .number(Double(civil.day))
            default:
                throw MError.expression(lt("Date.Day: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.Day: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        // Desktop 2.160 (probe Đợt 2): Date.From hỗ trợ date, datetime, datetimezone, text (en-US/ISO).
        MFunction(
            name: "Date.From",
            parameters: [MParameter(name: "value"), MParameter(name: "culture", isOptional: true)],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d): return .date(floor(d))
            case .dateTime(let d), .dateTimeZone(let d, _): return .date(floor(d))
            case .number(let n): return .date(floor(n))
            case .text(let s):
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if let serial = ValueDateHelper.parseDateString(trimmed) {
                    return .date(serial)
                }
                let locale = try TableColumnsTypesHelper.locale(from: args[1])
                if case .dateTimeZone(let serial, _)? = ColumnTypeFormats.converter(for: .datetimezone, locale: locale)(args[0]) {
                    return .date(floor(serial))
                }
                throw MError.expression(lt("DataFormat.Error: Không thể chuyển '\(s)' sang Date", "DataFormat.Error: Couldn't convert '\(s)' to Date"))
            default:
                throw MError.expression(lt("Date.From: chưa hỗ trợ chuyển đổi từ kiểu \(args[0].kindName)", "Date.From: conversion from type \(args[0].kindName) isn't supported yet"))
            }
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Date.AddDays",
            parameters: [MParameter(name: "dateTime"), MParameter(name: "numberOfDays")],
            observed: false
        ) { args in
            if case .null = args[0] { return .null }
            let days = try args.number(1, "Date.AddDays")
            switch args[0] {
            case .date(let d): return .date(d + days)
            case .dateTime(let d): return .dateTime(d + days)
            default:
                throw MError.expression(lt("Date.AddDays: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.AddDays: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Date.AddMonths",
            parameters: [MParameter(name: "dateTime"), MParameter(name: "numberOfMonths")],
            observed: false
        ) { args in
            if case .null = args[0] { return .null }
            let deltaMonths = try MInt.from(args.number(1, "Date.AddMonths"), "Date.AddMonths")
            let d: Double
            let isDateTime: Bool
            let timeFraction: Double
            switch args[0] {
            case .date(let val):
                d = val
                isDateTime = false
                timeFraction = 0
            case .dateTime(let val):
                d = floor(val)
                isDateTime = true
                timeFraction = val - d
            default:
                throw MError.expression(lt("Date.AddMonths: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.AddMonths: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }

            let civil = ValueDateHelper.civilFromSerial(d)
            let totalMonths = civil.year * 12 + (civil.month - 1) + deltaMonths
            let newYear = totalMonths >= 0 ? totalMonths / 12 : (totalMonths - 11) / 12
            let newMonth = ((totalMonths % 12) + 12) % 12 + 1
            let maxDay = MDates.daysInMonth(year: newYear, month: newMonth)
            let newDay = min(civil.day, maxDay)
            guard let newSerial = MDates.serial(year: newYear, month: newMonth, day: newDay) else {
                throw MError.expression(lt("Date.AddMonths: tính ngày mới không thành công", "Date.AddMonths: couldn't compute the new date"))
            }
            return isDateTime ? .dateTime(newSerial + timeFraction) : .date(newSerial)
        },

        // Desktop 2.160 (probe Đợt 2): hỗ trợ date, datetime, datetimezone.
        MFunction(
            name: "Date.DayOfWeek",
            parameters: [MParameter(name: "dateTime"), MParameter(name: "firstDayOfWeek", isOptional: true)],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let d: Double
            switch args[0] {
            case .date(let val): d = val
            case .dateTime(let val), .dateTimeZone(let val, _): d = floor(val)
            default:
                throw MError.expression(lt("Date.DayOfWeek: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.DayOfWeek: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
            // 1899-12-30 (serial 0) là Thứ Bảy (Saturday = 6). Sunday = 0, Monday = 1, ..., Saturday = 6.
            let serialInt = try MInt.from(floor(d), "Date.DayOfWeek")
            let sundayZeroDOW = ((serialInt + 6) % 7 + 7) % 7
            let firstDay = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("Date.DayOfWeek: firstDayOfWeek phải là số", "Date.DayOfWeek: firstDayOfWeek must be a number")) }
                return try MInt.from(n, "Date.DayOfWeek")
            } ?? 0
            let adjusted = ((sundayZeroDOW - firstDay) % 7 + 7) % 7
            return .number(Double(adjusted))
        },

        // Wave 3C (T021): Các hàm trích xuất ngày bổ sung
        MFunction(
            name: "Date.QuarterOfYear",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            // Giá trị kèm múi giờ đọc ngày ghi trong nó (Desktop không đổi múi).
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _):
                let civil = ValueDateHelper.civilFromSerial(d)
                return .number(Double((civil.month - 1) / 3 + 1))
            default:
                throw MError.expression(lt("Date.QuarterOfYear: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.QuarterOfYear: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        MFunction(
            name: "Date.StartOfMonth",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: civil.month, day: 1) else { return .null }
                return .date(serial)
            case .dateTime(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: civil.month, day: 1) else { return .null }
                return .dateTime(serial)
            case .dateTimeZone(let d, let offset):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: civil.month, day: 1) else { return .null }
                return .dateTimeZone(serial, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.StartOfMonth: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.StartOfMonth: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        MFunction(
            name: "Date.EndOfMonth",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                let last = MDates.daysInMonth(year: civil.year, month: civil.month)
                guard let serial = MDates.serial(year: civil.year, month: civil.month, day: last) else { return .null }
                return .date(serial)
            case .dateTime(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                let last = MDates.daysInMonth(year: civil.year, month: civil.month)
                guard let serial = MDates.serial(year: civil.year, month: civil.month, day: last) else { return .null }
                return .dateTime(serial + (86_399.9999999 / 86_400.0))
            case .dateTimeZone(let d, let offset):
                let civil = ValueDateHelper.civilFromSerial(d)
                let last = MDates.daysInMonth(year: civil.year, month: civil.month)
                guard let serial = MDates.serial(year: civil.year, month: civil.month, day: last) else { return .null }
                return .dateTimeZone(serial + (86_399.9999999 / 86_400.0), offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.EndOfMonth: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.EndOfMonth: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        MFunction(
            name: "Date.MonthName",
            parameters: [MParameter(name: "date"), MParameter(name: "culture", isOptional: true)],
            observed: true
        ) { args in
            let names = ["January", "February", "March", "April", "May", "June",
                         "July", "August", "September", "October", "November", "December"]
            switch args[0] {
            case .null: return .null
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _):
                let civil = ValueDateHelper.civilFromSerial(d)
                let idx = max(1, min(12, civil.month)) - 1
                return .text(names[idx])
            default:
                throw MError.expression(lt("Date.MonthName: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.MonthName: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        MFunction(
            name: "Date.DayOfWeekName",
            parameters: [MParameter(name: "date"), MParameter(name: "culture", isOptional: true)],
            observed: true
        ) { args in
            let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
            switch args[0] {
            case .null: return .null
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _):
                let serialInt = try MInt.from(floor(d), "Date.DayOfWeekName")
                let idx = ((serialInt + 6) % 7 + 7) % 7
                return .text(names[idx])
            default:
                throw MError.expression(lt("Date.DayOfWeekName: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.DayOfWeekName: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        // MARK: - Phase K4-04 (Desktop 2.160, probe Đợt 2): Date.*, DateTime.*, DateTimeZone.*

        MFunction(
            name: "Date.DaysInMonth",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _):
                let civil = ValueDateHelper.civilFromSerial(d)
                return .number(Double(MDates.daysInMonth(year: civil.year, month: civil.month)))
            default:
                throw MError.expression(lt("Date.DaysInMonth: đối số 1 phải là date, datetime hoặc datetimezone", "Date.DaysInMonth: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.StartOfYear",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: 1, day: 1) else { return .null }
                return .date(serial)
            case .dateTime(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: 1, day: 1) else { return .null }
                return .dateTime(serial)
            case .dateTimeZone(let d, let offset):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: 1, day: 1) else { return .null }
                return .dateTimeZone(serial, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.StartOfYear: đối số 1 phải là date, datetime hoặc datetimezone", "Date.StartOfYear: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.EndOfYear",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            let endFrac = 86_399.9999999 / 86_400.0
            switch args[0] {
            case .null: return .null
            case .date(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: 12, day: 31) else { return .null }
                return .date(serial)
            case .dateTime(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: 12, day: 31) else { return .null }
                return .dateTime(serial + endFrac)
            case .dateTimeZone(let d, let offset):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let serial = MDates.serial(year: civil.year, month: 12, day: 31) else { return .null }
                return .dateTimeZone(serial + endFrac, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.EndOfYear: đối số 1 phải là date, datetime hoặc datetimezone", "Date.EndOfYear: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.StartOfQuarter",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                let qStart = ((civil.month - 1) / 3) * 3 + 1
                guard let serial = MDates.serial(year: civil.year, month: qStart, day: 1) else { return .null }
                return .date(serial)
            case .dateTime(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                let qStart = ((civil.month - 1) / 3) * 3 + 1
                guard let serial = MDates.serial(year: civil.year, month: qStart, day: 1) else { return .null }
                return .dateTime(serial)
            case .dateTimeZone(let d, let offset):
                let civil = ValueDateHelper.civilFromSerial(d)
                let qStart = ((civil.month - 1) / 3) * 3 + 1
                guard let serial = MDates.serial(year: civil.year, month: qStart, day: 1) else { return .null }
                return .dateTimeZone(serial, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.StartOfQuarter: đối số 1 phải là date, datetime hoặc datetimezone", "Date.StartOfQuarter: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.EndOfQuarter",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            let endFrac = 86_399.9999999 / 86_400.0
            switch args[0] {
            case .null: return .null
            case .date(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                let qEnd = ((civil.month - 1) / 3 + 1) * 3
                let last = MDates.daysInMonth(year: civil.year, month: qEnd)
                guard let serial = MDates.serial(year: civil.year, month: qEnd, day: last) else { return .null }
                return .date(serial)
            case .dateTime(let d):
                let civil = ValueDateHelper.civilFromSerial(d)
                let qEnd = ((civil.month - 1) / 3 + 1) * 3
                let last = MDates.daysInMonth(year: civil.year, month: qEnd)
                guard let serial = MDates.serial(year: civil.year, month: qEnd, day: last) else { return .null }
                return .dateTime(serial + endFrac)
            case .dateTimeZone(let d, let offset):
                let civil = ValueDateHelper.civilFromSerial(d)
                let qEnd = ((civil.month - 1) / 3 + 1) * 3
                let last = MDates.daysInMonth(year: civil.year, month: qEnd)
                guard let serial = MDates.serial(year: civil.year, month: qEnd, day: last) else { return .null }
                return .dateTimeZone(serial + endFrac, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.EndOfQuarter: đối số 1 phải là date, datetime hoặc datetimezone", "Date.EndOfQuarter: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.DayOfYear",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _):
                let civil = ValueDateHelper.civilFromSerial(d)
                guard let jan1 = MDates.serial(year: civil.year, month: 1, day: 1) else { return .null }
                return .number(floor(d) - jan1 + 1)
            default:
                throw MError.expression(lt("Date.DayOfYear: đối số 1 phải là date, datetime hoặc datetimezone", "Date.DayOfYear: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.WeekOfYear",
            parameters: [MParameter(name: "dateTime"), MParameter(name: "firstDayOfWeek", isOptional: true)],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let d: Double
            switch args[0] {
            case .date(let val), .dateTime(let val), .dateTimeZone(let val, _): d = floor(val)
            default:
                throw MError.expression(lt("Date.WeekOfYear: đối số 1 phải là date, datetime hoặc datetimezone", "Date.WeekOfYear: argument 1 must be date, datetime, or datetimezone"))
            }
            let firstDay = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("Date.WeekOfYear: firstDayOfWeek phải là số", "Date.WeekOfYear: firstDayOfWeek must be a number")) }
                return try MInt.from(n, "Date.WeekOfYear")
            } ?? 0
            let civil = ValueDateHelper.civilFromSerial(d)
            guard let jan1 = MDates.serial(year: civil.year, month: 1, day: 1) else { return .null }
            let jan1Dow = (((Int(jan1) + 6) % 7 + 7) % 7 - firstDay + 7) % 7
            let doy = Int(d - jan1)
            return .number(Double((doy + jan1Dow) / 7 + 1))
        },

        MFunction(
            name: "Date.WeekOfMonth",
            parameters: [MParameter(name: "dateTime"), MParameter(name: "firstDayOfWeek", isOptional: true)],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let d: Double
            switch args[0] {
            case .date(let val), .dateTime(let val), .dateTimeZone(let val, _): d = floor(val)
            default:
                throw MError.expression(lt("Date.WeekOfMonth: đối số 1 phải là date, datetime hoặc datetimezone", "Date.WeekOfMonth: argument 1 must be date, datetime, or datetimezone"))
            }
            let firstDay = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("Date.WeekOfMonth: firstDayOfWeek phải là số", "Date.WeekOfMonth: firstDayOfWeek must be a number")) }
                return try MInt.from(n, "Date.WeekOfMonth")
            } ?? 0
            let civil = ValueDateHelper.civilFromSerial(d)
            guard let firstOfMonth = MDates.serial(year: civil.year, month: civil.month, day: 1) else { return .null }
            let firstDow = (((Int(firstOfMonth) + 6) % 7 + 7) % 7 - firstDay + 7) % 7
            let dom = civil.day - 1
            return .number(Double((dom + firstDow) / 7 + 1))
        },

        MFunction(
            name: "Date.StartOfWeek",
            parameters: [MParameter(name: "dateTime"), MParameter(name: "firstDayOfWeek", isOptional: true)],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let firstDay = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("Date.StartOfWeek: firstDayOfWeek phải là số", "Date.StartOfWeek: firstDayOfWeek must be a number")) }
                return try MInt.from(n, "Date.StartOfWeek")
            } ?? 0
            func weekStart(_ d: Double) -> Double {
                let day = floor(d)
                let dow = (((Int(day) + 6) % 7 + 7) % 7 - firstDay + 7) % 7
                return day - Double(dow)
            }
            switch args[0] {
            case .date(let d): return .date(weekStart(d))
            case .dateTime(let d): return .dateTime(weekStart(d))
            case .dateTimeZone(let d, let offset): return .dateTimeZone(weekStart(d), offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.StartOfWeek: đối số 1 phải là date, datetime hoặc datetimezone", "Date.StartOfWeek: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.EndOfWeek",
            parameters: [MParameter(name: "dateTime"), MParameter(name: "firstDayOfWeek", isOptional: true)],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let firstDay = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("Date.EndOfWeek: firstDayOfWeek phải là số", "Date.EndOfWeek: firstDayOfWeek must be a number")) }
                return try MInt.from(n, "Date.EndOfWeek")
            } ?? 0
            let endFrac = 86_399.9999999 / 86_400.0
            func weekEndDay(_ d: Double) -> Double {
                let day = floor(d)
                let dow = (((Int(day) + 6) % 7 + 7) % 7 - firstDay + 7) % 7
                return day - Double(dow) + 6.0
            }
            switch args[0] {
            case .date(let d): return .date(weekEndDay(d))
            case .dateTime(let d): return .dateTime(weekEndDay(d) + endFrac)
            case .dateTimeZone(let d, let offset): return .dateTimeZone(weekEndDay(d) + endFrac, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.EndOfWeek: đối số 1 phải là date, datetime hoặc datetimezone", "Date.EndOfWeek: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.StartOfDay",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d): return .date(floor(d))
            case .dateTime(let d): return .dateTime(floor(d))
            case .dateTimeZone(let d, let offset): return .dateTimeZone(floor(d), offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.StartOfDay: đối số 1 phải là date, datetime hoặc datetimezone", "Date.StartOfDay: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "Date.EndOfDay",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            let endFrac = 86_399.9999999 / 86_400.0
            switch args[0] {
            case .null: return .null
            case .date(let d): return .date(floor(d))
            case .dateTime(let d): return .dateTime(floor(d) + endFrac)
            case .dateTimeZone(let d, let offset): return .dateTimeZone(floor(d) + endFrac, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Date.EndOfDay: đối số 1 phải là date, datetime hoặc datetimezone", "Date.EndOfDay: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "DateTime.Date",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d), .dateTime(let d), .dateTimeZone(let d, _): return .date(floor(d))
            default:
                throw MError.expression(lt("DateTime.Date: đối số 1 phải là date, datetime hoặc datetimezone", "DateTime.Date: argument 1 must be date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "DateTime.Time",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .time(let t): return .time(t)
            case .dateTime(let d), .dateTimeZone(let d, _): return .time(ColumnTypeFormats.normalizedSeconds(in: d - floor(d)))
            case .date: return .time(0)
            default:
                throw MError.expression(lt("DateTime.Time: đối số 1 phải là time, date, datetime hoặc datetimezone", "DateTime.Time: argument 1 must be time, date, datetime, or datetimezone"))
            }
        },

        MFunction(
            name: "DateTime.LocalNow",
            parameters: [],
            observed: true
        ) { _ in
            .dateTime(MClock.now.serial)
        },

        MFunction(
            name: "DateTimeZone.LocalNow",
            parameters: [],
            observed: true
        ) { _ in
            let now = MClock.now
            return .dateTimeZone(now.serial, offsetMinutes: now.offsetMinutes)
        },

        MFunction(
            name: "DateTimeZone.From",
            parameters: [MParameter(name: "value"), MParameter(name: "culture", isOptional: true)],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let locale = try TableColumnsTypesHelper.locale(from: args[1])
            let conv = ColumnTypeFormats.converter(for: .datetimezone, locale: locale)
            guard let result = conv(args[0]) else {
                throw MError.expression(ColumnTypeFormats.conversionError(.datetimezone))
            }
            return result
        },

        MFunction(
            name: "DateTimeZone.ToLocal",
            parameters: [MParameter(name: "dateTimeZone")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .dateTimeZone(let serial, let offset):
                let utc = serial - Double(offset) / 1440.0
                let localOffset = MClock.now.offsetMinutes(atUTC: utc)
                return .dateTimeZone(utc + Double(localOffset) / 1440.0, offsetMinutes: localOffset)
            default:
                throw MError.expression(lt("DateTimeZone.ToLocal: đối số 1 phải là datetimezone, nhận \(args[0].kindName)",
                                           "DateTimeZone.ToLocal: argument 1 must be datetimezone, got \(args[0].kindName)"))
            }
        }
    ]
}
