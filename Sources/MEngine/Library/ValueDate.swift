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

        // [SUY ĐOÁN]
        MFunction(
            name: "Date.From",
            parameters: [MParameter(name: "value"), MParameter(name: "culture", isOptional: true)],
            observed: false
        ) { args in
            switch args[0] {
            case .null: return .null
            case .date(let d): return .date(d)
            case .dateTime(let d): return .date(floor(d))
            case .text(let s):
                guard let serial = ValueDateHelper.parseDateString(s) else {
                    throw MError.expression(lt("DataFormat.Error: Không thể chuyển '\(s)' sang Date", "DataFormat.Error: Couldn't convert '\(s)' to Date"))
                }
                return .date(serial)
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

        // [SUY ĐOÁN]
        MFunction(
            name: "Date.DayOfWeek",
            parameters: [MParameter(name: "dateTime"), MParameter(name: "firstDayOfWeek", isOptional: true)],
            observed: false
        ) { args in
            if case .null = args[0] { return .null }
            let d: Double
            switch args[0] {
            case .date(let val): d = val
            case .dateTime(let val): d = floor(val)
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
            observed: false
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
            observed: false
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
            default:
                throw MError.expression(lt("Date.StartOfMonth: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.StartOfMonth: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        MFunction(
            name: "Date.EndOfMonth",
            parameters: [MParameter(name: "dateTime")],
            observed: false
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
                return .dateTime(serial + (86399.0 / 86400.0))
            default:
                throw MError.expression(lt("Date.EndOfMonth: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.EndOfMonth: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        },

        MFunction(
            name: "Date.MonthName",
            parameters: [MParameter(name: "date"), MParameter(name: "culture", isOptional: true)],
            observed: false
        ) { args in
            let names = ["January", "February", "March", "April", "May", "June",
                         "July", "August", "September", "October", "November", "December"]
            switch args[0] {
            case .null: return .null
            case .date(let d), .dateTime(let d):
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
            observed: false
        ) { args in
            let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
            switch args[0] {
            case .null: return .null
            case .date(let d), .dateTime(let d):
                let serialInt = try MInt.from(floor(d), "Date.DayOfWeekName")
                let idx = ((serialInt + 6) % 7 + 7) % 7
                return .text(names[idx])
            default:
                throw MError.expression(lt("Date.DayOfWeekName: đối số 1 phải là date hoặc datetime, nhận \(args[0].kindName)", "Date.DayOfWeekName: argument 1 must be a date or datetime, got \(args[0].kindName)"))
            }
        }
    ]
}
