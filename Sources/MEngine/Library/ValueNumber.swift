// Phase F: Thư viện hàm M nhóm Number.
import PBIXKit
import Foundation
import ColumnStore

enum ValueNumber {
    static let functions: [MFunction] = [
        MFunction(
            name: "Number.From",
            parameters: [MParameter(name: "value"), MParameter(name: "culture", isOptional: true)],
            observed: true
        ) { args in
            switch args[0] {
            case .null:
                return .null
            case .number(let n):
                return .number(n)
            case .currency(let c):
                return .number(Double(c) / 10_000)
            case .logical(let b):
                return .number(b ? 1 : 0)
            case .text(let s):
                // Văn hoá en-US: dấu phẩy ',' là phân cách nghìn (như quan sát Desktop: "1,5" -> 15).
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty { return .null }
                let cleaned = trimmed.replacingOccurrences(of: ",", with: "")
                guard let val = Double(cleaned) else {
                    throw MError.expression("DataFormat.Error: We couldn't convert to Number. Details: \(s)")
                }
                return .number(val)
            default:
                throw MError.expression("DataFormat.Error: We couldn't convert to Number. Details: \(args[0].kindName)")
            }
        },

        // Desktop 2.159 (2026-11-17): mặc định RoundingMode.ToEven, làm tròn theo giá trị thập phân (`MRounding`).
        MFunction(
            name: "Number.Round",
            parameters: [MParameter(name: "number"), MParameter(name: "digits", isOptional: true), MParameter(name: "roundingMode", isOptional: true)],
            observed: false
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Round")
            let digits = try args.optional(1).map { v -> Int in
                guard let d = MOperators.number(v) else { throw MError.expression(lt("Number.Round: digits phải là số", "Number.Round: digits must be a number")) }
                return try MInt.from(d, "Number.Round")
            } ?? 0
            let mode = try args.optional(2).map { v -> Int in
                guard let m = MOperators.number(v), (0...4).contains(m) else { throw MError.expression(lt("Number.Round: roundingMode không hợp lệ", "Number.Round: invalid roundingMode")) }
                return Int(m)
            } ?? 4
            return .number(MRounding.round(n, digits: digits, mode: mode))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Number.Abs",
            parameters: [MParameter(name: "number")],
            observed: false
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Abs")
            return .number(abs(n))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Number.RoundDown",
            parameters: [MParameter(name: "number"), MParameter(name: "digits", isOptional: true)],
            observed: false
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.RoundDown")
            let digits = try args.optional(1).map { v -> Int in
                guard let d = MOperators.number(v) else { throw MError.expression(lt("Number.RoundDown: digits phải là số", "Number.RoundDown: digits must be a number")) }
                return try MInt.from(d, "Number.RoundDown")
            } ?? 0
            let factor = pow(10.0, Double(digits))
            let down = floor(n * factor) / factor
            return .number(down)
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Number.RoundUp",
            parameters: [MParameter(name: "number"), MParameter(name: "digits", isOptional: true)],
            observed: false
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.RoundUp")
            let digits = try args.optional(1).map { v -> Int in
                guard let d = MOperators.number(v) else { throw MError.expression(lt("Number.RoundUp: digits phải là số", "Number.RoundUp: digits must be a number")) }
                return try MInt.from(d, "Number.RoundUp")
            } ?? 0
            let factor = pow(10.0, Double(digits))
            let up = ceil(n * factor) / factor
            return .number(up)
        },

        // Desktop 2.160 (probe Đợt 2): Number.Mod(x, 0) → NaN, Number.Mod(-2.5, 2) → -0.5.
        MFunction(
            name: "Number.Mod",
            parameters: [MParameter(name: "number"), MParameter(name: "divisor")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            if case .null = args[1] { return .null }
            let n = try args.number(0, "Number.Mod")
            let d = try args.number(1, "Number.Mod")
            if d == 0 { return .number(.nan) }
            return .number(n.truncatingRemainder(dividingBy: d))
        },

        // Desktop 2.160 (probe Đợt 2): Number.IntegerDivide(x, 0) → NaN; trunc(x / d).
        MFunction(
            name: "Number.IntegerDivide",
            parameters: [MParameter(name: "number"), MParameter(name: "divisor")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            if case .null = args[1] { return .null }
            let n = try args.number(0, "Number.IntegerDivide")
            let d = try args.number(1, "Number.IntegerDivide")
            if d == 0 { return .number(.nan) }
            return .number(trunc(n / d))
        },

        // Phase K4-03 (Desktop 2.160, probe Đợt 2): Scientific, Trigonometry, Information.
        MFunction(
            name: "Number.Power",
            parameters: [MParameter(name: "number"), MParameter(name: "power")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            if case .null = args[1] { return .null }
            let n = try args.number(0, "Number.Power")
            let p = try args.number(1, "Number.Power")
            return .number(pow(n, p))
        },

        MFunction(
            name: "Number.Sqrt",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Sqrt")
            return .number(n < 0 ? .nan : sqrt(n))
        },

        MFunction(
            name: "Number.Exp",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Exp")
            return .number(exp(n))
        },

        MFunction(
            name: "Number.Ln",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Ln")
            if n < 0 { return .number(.nan) }
            if n == 0 { return .number(-.infinity) }
            return .number(log(n))
        },

        MFunction(
            name: "Number.Log10",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Log10")
            if n < 0 { return .number(.nan) }
            if n == 0 { return .number(-.infinity) }
            return .number(log10(n))
        },

        MFunction(
            name: "Number.Log",
            parameters: [MParameter(name: "number"), MParameter(name: "base", isOptional: true)],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Log")
            guard let baseVal = args.optional(1) else {
                if n < 0 { return .number(.nan) }
                if n == 0 { return .number(-.infinity) }
                return .number(log(n))
            }
            guard let base = MOperators.number(baseVal) else {
                throw MError.expression(lt("Number.Log: cơ số phải là số", "Number.Log: base must be a number"))
            }
            if n < 0 || base <= 0 || base == 1 { return .number(.nan) }
            if n == 0 { return .number(base > 1 ? -.infinity : .infinity) }
            return .number(log(n) / log(base))
        },

        // Desktop 2.160 (probe Đợt 2): âm báo lỗi Unsigned, số lẻ báo lỗi out of range of 64-bit integer, 0 → 1, null → null.
        MFunction(
            name: "Number.Factorial",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Factorial")
            if n < 0 {
                throw MError.expression(lt("Number.Factorial chỉ nhận số không âm, nhận \(n).",
                                           "This function operates only on Unsigned values, but value \(n) doesn't match the Unsigned pattern."))
            }
            guard n.isFinite, n == n.rounded(), n <= Double(Int64.max) else {
                throw MError.expression(lt("Số nằm ngoài phạm vi số nguyên 64 bit.",
                                           "The number is out of range of a 64 bit integer value."))
            }
            let k = Int(n)
            if k > 170 { return .number(.infinity) }
            var acc = 1.0
            if k >= 2 {
                for i in 2...k { acc *= Double(i) }
            }
            return .number(acc)
        },

        MFunction(
            name: "Number.Sin",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            return .number(sin(try args.number(0, "Number.Sin")))
        },

        MFunction(
            name: "Number.Cos",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            return .number(cos(try args.number(0, "Number.Cos")))
        },

        MFunction(
            name: "Number.Tan",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            return .number(tan(try args.number(0, "Number.Tan")))
        },

        MFunction(
            name: "Number.Asin",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Asin")
            return .number((-1...1).contains(n) ? asin(n) : .nan)
        },

        MFunction(
            name: "Number.Acos",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Acos")
            return .number((-1...1).contains(n) ? acos(n) : .nan)
        },

        MFunction(
            name: "Number.Atan",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            return .number(atan(try args.number(0, "Number.Atan")))
        },

        // Desktop 2.160 (probe Đợt 2): null báo lỗi kiểu; 2.5 → true (floor=2), -2.5 → false (floor=-3).
        MFunction(
            name: "Number.IsEven",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] {
                throw MError.expression(lt("Không thể chuyển đổi giá trị null sang kiểu Number.",
                                           "We cannot convert the value null to type Number."))
            }
            let n = try args.number(0, "Number.IsEven")
            let floored = floor(n)
            guard floored.isFinite, let intVal = Int64(exactly: floored) else {
                return .logical(floored.truncatingRemainder(dividingBy: 2) == 0)
            }
            return .logical(intVal % 2 == 0)
        },

        MFunction(
            name: "Number.IsOdd",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] {
                throw MError.expression(lt("Không thể chuyển đổi giá trị null sang kiểu Number.",
                                           "We cannot convert the value null to type Number."))
            }
            let n = try args.number(0, "Number.IsOdd")
            let floored = floor(n)
            guard floored.isFinite, let intVal = Int64(exactly: floored) else {
                return .logical(floored.truncatingRemainder(dividingBy: 2) != 0)
            }
            return .logical(intVal % 2 != 0)
        },

        MFunction(
            name: "Number.Sign",
            parameters: [MParameter(name: "number")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let n = try args.number(0, "Number.Sign")
            if n.isNaN { return .number(.nan) }
            if n > 0 { return .number(1) }
            if n < 0 { return .number(-1) }
            return .number(0)
        }
    ]
}

/// Làm tròn như `Number.Round` của Power Query (quan sát Desktop 2.159, 2026-11-17): trên giá trị thập phân của số (chuỗi ngắn nhất của
/// Double: 2.675 là 2,675 chứ không phải 2,67499…), chế độ chỉ quyết điểm giữa: Up 0 (về +∞), Down 1 (về −∞), AwayFromZero 2,
/// TowardZero 3, ToEven 4 (mặc định).
enum MRounding {
    static func round(_ n: Double, digits: Int, mode: Int) -> Double {
        guard n.isFinite, digits <= 20 else { return n }
        if digits < -20 { return 0 }
        guard var value = Decimal(string: "\(n)") else { return n }
        let scale = pow(Decimal(10), abs(digits))
        value = digits >= 0 ? value * scale : value / scale
        var floorValue = Decimal()
        NSDecimalRound(&floorValue, &value, 0, .down)
        let fraction = value - floorValue
        let half = Decimal(string: "0.5")!
        let up: Bool
        if fraction > half { up = true } else if fraction < half { up = false } else {
            switch mode {
            case 0: up = true
            case 1: up = false
            case 2: up = value > 0
            case 3: up = value < 0
            default:
                var two = floorValue / 2, whole = Decimal()
                NSDecimalRound(&whole, &two, 0, .down)
                up = whole * 2 != floorValue   // phần nguyên lẻ thì lên số chẵn
            }
        }
        var result = up ? floorValue + 1 : floorValue
        result = digits >= 0 ? result / scale : result * scale
        return NSDecimalNumber(decimal: result).doubleValue
    }
}
