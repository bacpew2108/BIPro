// Phase K4-05 & K4-06: Thư viện hàm M nhóm Time và Duration (Desktop 2.160, probe Đợt 2).
import Foundation
import PBIXKit

enum ValueTimeDuration {
    private static let endOfDayFraction = (86_399.9999999 / 86_400.0)
    private static let endOfHourOffsetSeconds = 3_599.9999999

    private static func timeFraction(from value: MValue, function: String) throws -> Double {
        switch value {
        case .time(let t): return t
        case .dateTime(let d), .dateTimeZone(let d, _): return d - floor(d)
        default:
            throw MError.expression(lt("\(function): đối số 1 phải là time, datetime hoặc datetimezone, nhận \(value.kindName)",
                                       "\(function): argument 1 must be time, datetime, or datetimezone, got \(value.kindName)"))
        }
    }

    private static func durationParts(_ days: Double) -> (days: Int, hours: Int, minutes: Int, seconds: Double) {
        let sign = days < 0 ? -1.0 : 1.0
        let absDays = abs(days)
        let wholeDays = floor(absDays)
        let remSeconds = ((absDays - wholeDays) * 86_400.0 * 10_000_000.0).rounded() / 10_000_000.0
        let totalWholeSeconds = Int(floor(remSeconds))
        let hours = totalWholeSeconds / 3600
        let minutes = (totalWholeSeconds % 3600) / 60
        let seconds = remSeconds - Double(hours * 3600 + minutes * 60)
        return (Int(sign * wholeDays), Int(sign) * hours, Int(sign) * minutes, sign * seconds)
    }

    static let functions: [MFunction] = [
        // MARK: - Time.*

        MFunction(
            name: "Time.From",
            parameters: [MParameter(name: "value"), MParameter(name: "culture", isOptional: true)],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let locale = try TableColumnsTypesHelper.locale(from: args[1])
            let conv = ColumnTypeFormats.converter(for: .time, locale: locale)
            guard let result = conv(args[0]) else {
                throw MError.expression(ColumnTypeFormats.conversionError(.time))
            }
            return result
        },

        MFunction(
            name: "Time.Hour",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let frac = try timeFraction(from: args[0], function: "Time.Hour")
            let secs = Int(floor(((frac * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0))
            return .number(Double((secs / 3600) % 24))
        },

        MFunction(
            name: "Time.Minute",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let frac = try timeFraction(from: args[0], function: "Time.Minute")
            let secs = Int(floor(((frac * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0))
            return .number(Double((secs % 3600) / 60))
        },

        MFunction(
            name: "Time.Second",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let frac = try timeFraction(from: args[0], function: "Time.Second")
            let totalSecs = ((frac * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0
            let wholeMinutes = floor(totalSecs / 60.0)
            let secs = ((totalSecs - wholeMinutes * 60.0) * 10_000_000.0).rounded() / 10_000_000.0
            return .number(secs)
        },

        MFunction(
            name: "Time.StartOfHour",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .time(let t):
                let hour = floor((((t * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0) / 3600.0)
                return .time(hour * 3600.0 / 86_400.0)
            case .dateTime(let d):
                let day = floor(d)
                let hour = floor(((((d - day) * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0) / 3600.0)
                return .dateTime(day + hour * 3600.0 / 86_400.0)
            case .dateTimeZone(let d, let offset):
                let day = floor(d)
                let hour = floor(((((d - day) * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0) / 3600.0)
                return .dateTimeZone(day + hour * 3600.0 / 86_400.0, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Time.StartOfHour: đối số 1 phải là time, datetime hoặc datetimezone, nhận \(args[0].kindName)",
                                           "Time.StartOfHour: argument 1 must be time, datetime, or datetimezone, got \(args[0].kindName)"))
            }
        },

        MFunction(
            name: "Time.EndOfHour",
            parameters: [MParameter(name: "dateTime")],
            observed: true
        ) { args in
            switch args[0] {
            case .null: return .null
            case .time(let t):
                let hour = floor((((t * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0) / 3600.0)
                return .time((hour * 3600.0 + endOfHourOffsetSeconds) / 86_400.0)
            case .dateTime(let d):
                let day = floor(d)
                let hour = floor(((((d - day) * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0) / 3600.0)
                return .dateTime(day + (hour * 3600.0 + endOfHourOffsetSeconds) / 86_400.0)
            case .dateTimeZone(let d, let offset):
                let day = floor(d)
                let hour = floor(((((d - day) * 86_400.0) * 10_000_000.0).rounded() / 10_000_000.0) / 3600.0)
                return .dateTimeZone(day + (hour * 3600.0 + endOfHourOffsetSeconds) / 86_400.0, offsetMinutes: offset)
            default:
                throw MError.expression(lt("Time.EndOfHour: đối số 1 phải là time, datetime hoặc datetimezone, nhận \(args[0].kindName)",
                                           "Time.EndOfHour: argument 1 must be time, datetime, or datetimezone, got \(args[0].kindName)"))
            }
        },

        // MARK: - Duration.*

        MFunction(
            name: "Duration.From",
            parameters: [MParameter(name: "value")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let conv = ColumnTypeFormats.converter(for: .duration, locale: nil)
            guard let result = conv(args[0]) else {
                throw MError.expression(ColumnTypeFormats.conversionError(.duration))
            }
            return result
        },

        MFunction(
            name: "Duration.Days",
            parameters: [MParameter(name: "duration")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            guard case .duration(let d) = args[0] else {
                throw MError.expression(lt("Duration.Days: đối số 1 phải là duration, nhận \(args[0].kindName)",
                                           "Duration.Days: argument 1 must be duration, got \(args[0].kindName)"))
            }
            return .number(Double(durationParts(d).days))
        },

        MFunction(
            name: "Duration.Hours",
            parameters: [MParameter(name: "duration")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            guard case .duration(let d) = args[0] else {
                throw MError.expression(lt("Duration.Hours: đối số 1 phải là duration, nhận \(args[0].kindName)",
                                           "Duration.Hours: argument 1 must be duration, got \(args[0].kindName)"))
            }
            return .number(Double(durationParts(d).hours))
        },

        MFunction(
            name: "Duration.Minutes",
            parameters: [MParameter(name: "duration")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            guard case .duration(let d) = args[0] else {
                throw MError.expression(lt("Duration.Minutes: đối số 1 phải là duration, nhận \(args[0].kindName)",
                                           "Duration.Minutes: argument 1 must be duration, got \(args[0].kindName)"))
            }
            return .number(Double(durationParts(d).minutes))
        },

        MFunction(
            name: "Duration.Seconds",
            parameters: [MParameter(name: "duration")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            guard case .duration(let d) = args[0] else {
                throw MError.expression(lt("Duration.Seconds: đối số 1 phải là duration, nhận \(args[0].kindName)",
                                           "Duration.Seconds: argument 1 must be duration, got \(args[0].kindName)"))
            }
            return .number(durationParts(d).seconds)
        },

        MFunction(
            name: "Duration.TotalDays",
            parameters: [MParameter(name: "duration")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            guard case .duration(let d) = args[0] else {
                throw MError.expression(lt("Duration.TotalDays: đối số 1 phải là duration, nhận \(args[0].kindName)",
                                           "Duration.TotalDays: argument 1 must be duration, got \(args[0].kindName)"))
            }
            return .number(d)
        },

        MFunction(
            name: "Duration.TotalHours",
            parameters: [MParameter(name: "duration")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            guard case .duration(let d) = args[0] else {
                throw MError.expression(lt("Duration.TotalHours: đối số 1 phải là duration, nhận \(args[0].kindName)",
                                           "Duration.TotalHours: argument 1 must be duration, got \(args[0].kindName)"))
            }
            return .number(((d * 24.0) * 1e10).rounded() / 1e10)
        },

        MFunction(
            name: "Duration.TotalMinutes",
            parameters: [MParameter(name: "duration")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            guard case .duration(let d) = args[0] else {
                throw MError.expression(lt("Duration.TotalMinutes: đối số 1 phải là duration, nhận \(args[0].kindName)",
                                           "Duration.TotalMinutes: argument 1 must be duration, got \(args[0].kindName)"))
            }
            return .number(((d * 1440.0) * 1e9).rounded() / 1e9)
        },

        MFunction(
            name: "Duration.TotalSeconds",
            parameters: [MParameter(name: "duration")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            guard case .duration(let d) = args[0] else {
                throw MError.expression(lt("Duration.TotalSeconds: đối số 1 phải là duration, nhận \(args[0].kindName)",
                                           "Duration.TotalSeconds: argument 1 must be duration, got \(args[0].kindName)"))
            }
            return .number(((d * 86_400.0) * 1e7).rounded() / 1e7)
        },
    ]
}
