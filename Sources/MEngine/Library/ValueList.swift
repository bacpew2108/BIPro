// Phase F: Thư viện hàm M nhóm List.
import PBIXKit
import Foundation
import ColumnStore

enum ValueList {
    static let functions: [MFunction] = [
        // Phase O (O4-02): List.Generate(initial, condition, next, optional selector) — phân trang REST API & sinh chuỗi M chuẩn.
        MFunction(
            name: "List.Generate",
            parameters: [
                MParameter(name: "initial"),
                MParameter(name: "condition"),
                MParameter(name: "next"),
                MParameter(name: "selector", isOptional: true),
            ],
            observed: true
        ) { args in
            guard case .function(let initialFn) = args[0] else {
                throw MError.expression(lt("List.Generate: tham số initial phải là hàm", "List.Generate: initial must be a function"))
            }
            guard case .function(let conditionFn) = args[1] else {
                throw MError.expression(lt("List.Generate: tham số condition phải là hàm", "List.Generate: condition must be a function"))
            }
            guard case .function(let nextFn) = args[2] else {
                throw MError.expression(lt("List.Generate: tham số next phải là hàm", "List.Generate: next must be a function"))
            }
            let selectorFn: MFunction?
            if args.count >= 4, case .function(let fn) = args[3] {
                selectorFn = fn
            } else if args.count >= 4, case .null = args[3] {
                selectorFn = nil
            } else if args.count >= 4 {
                throw MError.expression(lt("List.Generate: tham số selector phải là hàm", "List.Generate: selector must be a function"))
            } else {
                selectorFn = nil
            }

            let maxIterations = 100_000
            var results: [MValue] = []
            var state = try initialFn.call([])
            var count = 0
            while true {
                let condVal = try conditionFn.call([state])
                guard case .logical(let keepGoing) = condVal else {
                    throw MError.expression(lt("List.Generate: hàm condition phải trả về logic (true/false)", "List.Generate: condition must return a logical value"))
                }
                if !keepGoing { break }
                if count >= maxIterations {
                    throw MError.expression(lt("List.Generate: vượt quá giới hạn an toàn \(maxIterations) phần tử (kiểm tra điều kiện dừng)", "List.Generate: exceeded safety limit of \(maxIterations) items (check stop condition)"))
                }
                if let selectorFn {
                    results.append(try selectorFn.call([state]))
                } else {
                    results.append(state)
                }
                state = try nextFn.call([state])
                count += 1
            }
            return .list(results)
        },

        // Desktop 2.159 (VM-F4, probe p1..p5): nối các danh sách theo thứ tự.
        MFunction(name: "List.Combine", parameters: [MParameter(name: "lists")], observed: true) { args in
            var out: [MValue] = []
            for item in try args.list(0, "List.Combine") {
                switch item {
                case .list(let inner): out.append(contentsOf: inner)
                case .error(let error): throw error
                default: throw MError.expression(lt("List.Combine: phần tử phải là danh sách, nhận \(item.kindName)", "List.Combine: an item must be a list, got \(item.kindName)"))
                }
            }
            return .list(out)
        },

        // Group By "Median" và K4-02/K4-06 (hỗ trợ cả số và duration).
        MFunction(name: "List.Median", parameters: [MParameter(name: "list"), MParameter(name: "comparisonCriteria", isOptional: true)], observed: true) { args in
            var numbers: [Double] = []
            var durations: [Double] = []
            for item in try args.list(0, "List.Median") {
                switch item {
                case .null: continue
                case .number(let n): numbers.append(n)
                case .currency(let c): numbers.append(Double(c) / 10_000)
                case .duration(let d): durations.append(d)
                case .error(let error): throw error
                default: throw MError.expression(lt("List.Median: phần tử danh sách không phải số hoặc khoảng thời gian, nhận \(item.kindName)", "List.Median: a list item isn't a number or duration, got \(item.kindName)"))
                }
            }
            if !numbers.isEmpty && !durations.isEmpty {
                throw MError.expression(lt("List.Median: danh sách lẫn số và khoảng thời gian", "List.Median: list mixes numbers and durations"))
            }
            if !durations.isEmpty {
                durations.sort()
                let mid = durations.count / 2
                return .duration(durations.count % 2 == 1 ? durations[mid] : (durations[mid - 1] + durations[mid]) / 2)
            }
            guard !numbers.isEmpty else { return .null }
            numbers.sort()
            let mid = numbers.count / 2
            return .number(numbers.count % 2 == 1 ? numbers[mid] : (numbers[mid - 1] + numbers[mid]) / 2)
        },

        MFunction(
            name: "List.Sum",
            parameters: [MParameter(name: "list"), MParameter(name: "precision", isOptional: true)],
            observed: true
        ) { args in
            let list = try args.list(0, "List.Sum")
            var total: Double = 0
            var count = 0
            var isDuration: Bool?
            for item in list {
                switch item {
                case .null:
                    continue
                case .number(let n):
                    if isDuration == true { throw MError.expression(lt("List.Sum: danh sách lẫn số và khoảng thời gian", "List.Sum: list mixes numbers and durations")) }
                    isDuration = false
                    total += n
                    count += 1
                case .currency(let c):
                    if isDuration == true { throw MError.expression(lt("List.Sum: danh sách lẫn số và khoảng thời gian", "List.Sum: list mixes numbers and durations")) }
                    isDuration = false
                    total += Double(c) / 10_000
                    count += 1
                case .duration(let d):
                    if isDuration == false { throw MError.expression(lt("List.Sum: danh sách lẫn số và khoảng thời gian", "List.Sum: list mixes numbers and durations")) }
                    isDuration = true
                    total += d
                    count += 1
                case .error(let error):
                    throw error
                default:
                    throw MError.expression(lt("List.Sum: phần tử danh sách không phải số, nhận \(item.kindName)", "List.Sum: a list item isn't a number, got \(item.kindName)"))
                }
            }
            if count == 0 { return .null }
            return isDuration == true ? .duration(total) : .number(total)
        },

        // Đo trên Desktop: dòng toàn null cho null. [SUY ĐOÁN] bỏ qua null lẫn trong dòng, như List.Sum.
        MFunction(
            name: "List.Product",
            parameters: [MParameter(name: "numbersList"), MParameter(name: "precision", isOptional: true)],
            observed: false
        ) { args in
            var product: Double = 1
            var count = 0
            for item in try args.list(0, "List.Product") {
                if case .null = item { continue }
                if case .error(let error) = item { throw error }
                guard let number = MOperators.number(item) else {
                    throw MError.expression(lt("List.Product: phần tử danh sách không phải số, nhận \(item.kindName)", "List.Product: a list item isn't a number, got \(item.kindName)"))
                }
                product *= number
                count += 1
            }
            return count == 0 ? .null : .number(product)
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.Count",
            parameters: [MParameter(name: "list")],
            observed: false
        ) { args in
            let list = try args.list(0, "List.Count")
            return .number(Double(list.count))
        },

        MFunction(name: "List.NonNullCount", parameters: [MParameter(name: "list")], observed: false) { args in
            let list = try args.list(0, "List.NonNullCount")
            var count = 0
            for item in list {
                switch item {
                case .null: continue
                case .error(let error): throw error
                default: count += 1
                }
            }
            return .number(Double(count))
        },

        // Desktop 2.160 (probe Đợt 2): lan truyền lỗi phần tử.
        MFunction(
            name: "List.Distinct",
            parameters: [MParameter(name: "list"), MParameter(name: "equationCriteria", isOptional: true)],
            observed: true
        ) { args in
            let list = try args.list(0, "List.Distinct")
            var distinct: [MValue] = []
            for item in list {
                if case .error(let error) = item { throw error }
                if !distinct.contains(where: { MOperators.equals($0, item) }) {
                    distinct.append(item)
                }
            }
            return .list(distinct)
        },

        // Desktop 2.160 (probe Đợt 2): hỗ trợ số, ngày, giờ, duration; lan truyền lỗi.
        MFunction(
            name: "List.Max",
            parameters: [MParameter(name: "list"), MParameter(name: "default", isOptional: true), MParameter(name: "comparisonCriteria", isOptional: true), MParameter(name: "includeNulls", isOptional: true)],
            observed: true
        ) { args in
            let list = try args.list(0, "List.Max")
            let fallback = args.optional(1) ?? .null
            var nonNulls: [MValue] = []
            for item in list {
                if case .error(let error) = item { throw error }
                if case .null = item { continue }
                nonNulls.append(item)
            }
            guard var maxVal = nonNulls.first else { return fallback }
            for item in nonNulls.dropFirst() {
                if let cmp = MOperators.compare(item, maxVal), cmp > 0 {
                    maxVal = item
                }
            }
            return maxVal
        },

        // Desktop 2.160 (probe Đợt 2): hỗ trợ số, ngày, giờ, duration; lan truyền lỗi.
        MFunction(
            name: "List.Min",
            parameters: [MParameter(name: "list"), MParameter(name: "default", isOptional: true), MParameter(name: "comparisonCriteria", isOptional: true), MParameter(name: "includeNulls", isOptional: true)],
            observed: true
        ) { args in
            let list = try args.list(0, "List.Min")
            let fallback = args.optional(1) ?? .null
            var nonNulls: [MValue] = []
            for item in list {
                if case .error(let error) = item { throw error }
                if case .null = item { continue }
                nonNulls.append(item)
            }
            guard var minVal = nonNulls.first else { return fallback }
            for item in nonNulls.dropFirst() {
                if let cmp = MOperators.compare(item, minVal), cmp < 0 {
                    minVal = item
                }
            }
            return minVal
        },

        // Desktop 2.160 (probe Đợt 2): hỗ trợ số và duration; lan truyền lỗi.
        MFunction(
            name: "List.Average",
            parameters: [MParameter(name: "list"), MParameter(name: "precision", isOptional: true)],
            observed: true
        ) { args in
            let list = try args.list(0, "List.Average")
            var total: Double = 0
            var count = 0
            var isDuration: Bool?
            for item in list {
                switch item {
                case .null:
                    continue
                case .number(let n):
                    if isDuration == true { throw MError.expression(lt("List.Average: danh sách lẫn số và khoảng thời gian", "List.Average: list mixes numbers and durations")) }
                    isDuration = false
                    total += n
                    count += 1
                case .currency(let c):
                    if isDuration == true { throw MError.expression(lt("List.Average: danh sách lẫn số và khoảng thời gian", "List.Average: list mixes numbers and durations")) }
                    isDuration = false
                    total += Double(c) / 10_000
                    count += 1
                case .duration(let d):
                    if isDuration == false { throw MError.expression(lt("List.Average: danh sách lẫn số và khoảng thời gian", "List.Average: list mixes numbers and durations")) }
                    isDuration = true
                    total += d
                    count += 1
                case .error(let error):
                    throw error
                default:
                    throw MError.expression(lt("List.Average: phần tử không phải số, nhận \(item.kindName)", "List.Average: an item isn't a number, got \(item.kindName)"))
                }
            }
            if count == 0 { return .null }
            return isDuration == true ? .duration(total / Double(count)) : .number(total / Double(count))
        },

        // Phase K4-02 (Desktop 2.160, probe Đợt 2): độ lệch chuẩn mẫu (chia n-1); 1 phần tử → 0; rỗng/toàn null → null.
        MFunction(
            name: "List.StandardDeviation",
            parameters: [MParameter(name: "numbersList")],
            observed: true
        ) { args in
            let list = try args.list(0, "List.StandardDeviation")
            var numbers: [Double] = []
            for item in list {
                switch item {
                case .null: continue
                case .number(let n): numbers.append(n)
                case .currency(let c): numbers.append(Double(c) / 10_000)
                case .error(let error): throw error
                default:
                    throw MError.expression(lt("List.StandardDeviation: phần tử không phải số, nhận \(item.kindName)", "List.StandardDeviation: an item isn't a number, got \(item.kindName)"))
                }
            }
            guard !numbers.isEmpty else { return .null }
            if numbers.count == 1 { return .number(0) }
            let mean = numbers.reduce(0, +) / Double(numbers.count)
            let variance = numbers.reduce(0.0) { $0 + ($1 - mean) * ($1 - mean) } / Double(numbers.count - 1)
            return .number(sqrt(variance))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.Sort",
            parameters: [MParameter(name: "list"), MParameter(name: "comparisonCriteria", isOptional: true)],
            observed: false
        ) { args in
            let list = try args.list(0, "List.Sort")
            var descending = false
            if let crit = args.optional(1) {
                if case .number(let order) = crit, order == 1 {
                    descending = true
                }
            }
            // Sắp xếp ổn định (stable sort)
            let sorted = list.enumerated().sorted { (a, b) -> Bool in
                let (i1, v1) = a
                let (i2, v2) = b
                switch (v1, v2) {
                case (.null, .null):
                    return i1 < i2
                case (.null, _):
                    return !descending // Ascending: null xếp trước; Descending: null xếp sau
                case (_, .null):
                    return descending
                default:
                    if let cmp = MOperators.compare(v1, v2) {
                        if cmp == 0 { return i1 < i2 }
                        return descending ? (cmp > 0) : (cmp < 0)
                    }
                    return i1 < i2
                }
            }.map(\.element)
            return .list(sorted)
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.Transform",
            parameters: [MParameter(name: "list"), MParameter(name: "transform")],
            observed: false
        ) { args in
            let list = try args.list(0, "List.Transform")
            let f = try args.function(1, "List.Transform")
            var transformed: [MValue] = []
            transformed.reserveCapacity(list.count)
            for item in list {
                // M tính phần tử của danh sách lười: lỗi của một phần tử nằm lại trong danh sách, chỉ ném khi truy cập (Desktop, probe p3).
                do { transformed.append(try f.call([item])) } catch let error as MError { transformed.append(.error(error)) }
            }
            return .list(transformed)
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.Select",
            parameters: [MParameter(name: "list"), MParameter(name: "selection")],
            observed: false
        ) { args in
            let list = try args.list(0, "List.Select")
            let f = try args.function(1, "List.Select")
            var selected: [MValue] = []
            for item in list {
                let keep = try f.call([item])
                guard case .logical(let b) = keep else {
                    throw MError.expression(lt("List.Select: vị từ phải trả logic, nhận \(keep.kindName)", "List.Select: the predicate must return a logical value, got \(keep.kindName)"))
                }
                if b { selected.append(item) }
            }
            return .list(selected)
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.Contains",
            parameters: [MParameter(name: "list"), MParameter(name: "value"), MParameter(name: "equationCriteria", isOptional: true)],
            observed: false
        ) { args in
            let list = try args.list(0, "List.Contains")
            let target = args[1]
            let found = list.contains { MOperators.equals($0, target) }
            return .logical(found)
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.First",
            parameters: [MParameter(name: "list"), MParameter(name: "default", isOptional: true)],
            observed: false
        ) { args in
            let list = try args.list(0, "List.First")
            if let first = list.first { return first }
            return args.optional(1) ?? .null
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.Last",
            parameters: [MParameter(name: "list"), MParameter(name: "default", isOptional: true)],
            observed: false
        ) { args in
            let list = try args.list(0, "List.Last")
            if let last = list.last { return last }
            return args.optional(1) ?? .null
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.Numbers",
            parameters: [MParameter(name: "start"), MParameter(name: "count", isOptional: true), MParameter(name: "increment", isOptional: true)],
            observed: false
        ) { args in
            let start = try args.number(0, "List.Numbers")
            let count = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("List.Numbers: count phải là số", "List.Numbers: count must be a number")) }
                return try MInt.from(n, "List.Numbers")
            } ?? 1
            guard count >= 0 else { throw MError.expression(lt("List.Numbers: count không được âm", "List.Numbers: count can't be negative")) }
            let increment = try args.optional(2).map { v -> Double in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("List.Numbers: increment phải là số", "List.Numbers: increment must be a number")) }
                return n
            } ?? 1.0
            var numbers: [MValue] = []
            numbers.reserveCapacity(count)
            for i in 0..<count {
                numbers.append(.number(start + Double(i) * increment))
            }
            return .list(numbers)
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "List.Reverse",
            parameters: [MParameter(name: "list")],
            observed: false
        ) { args in
            let list = try args.list(0, "List.Reverse")
            return .list(Array(list.reversed()))
        }
    ]
}
