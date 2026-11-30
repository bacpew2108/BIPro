// Phase K5-03: Table.FuzzyNestedJoin và Table.FuzzyJoin (REA: Microsoft.MashupEngine.dll + Microsoft.DataIntegration.FuzzyMatching.dll).
// [SUY ĐOÁN phạm vi khớp]: Desktop dùng thêm trọng số TF-IDF/token cluster trên tập lớn; BI Pro dùng bản xác định thuần Swift
// kết hợp Jaccard trên từ, Jaccard n-gram 3 ký tự, Levenshtein chuẩn hoá và chế độ gộp khoảng trắng (`IgnoreSpace`).

import ColumnStore
import Foundation
import PBIXKit

public enum FuzzyMatcher {
    /// Tính độ tương đồng mờ trong đoạn `0.0...1.0` giữa hai chuỗi theo tuỳ chọn `IgnoreCase` và `IgnoreSpace`.
    public static func similarity(_ lhs: String, _ rhs: String, ignoreCase: Bool, ignoreSpace: Bool) -> Double {
        let a = normalize(lhs, ignoreCase: ignoreCase)
        let b = normalize(rhs, ignoreCase: ignoreCase)
        if a == b { return 1.0 }
        if a.isEmpty || b.isEmpty { return 0.0 }

        var best = scorePair(a, b)
        if ignoreSpace {
            let ca = stripWhitespace(a)
            let cb = stripWhitespace(b)
            if ca == cb { return 1.0 }
            if !ca.isEmpty && !cb.isEmpty {
                best = max(best, scorePair(ca, cb))
            }
        }
        return best
    }

    private static func normalize(_ text: String, ignoreCase: Bool) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return ignoreCase ? trimmed.lowercased() : trimmed
    }

    private static func stripWhitespace(_ text: String) -> String {
        String(text.unicodeScalars.filter { !$0.properties.isWhitespace })
    }

    private static func scorePair(_ a: String, _ b: String) -> Double {
        let wordScore = jaccard(wordTokens(a), wordTokens(b))
        let gramScore = jaccard(charNGrams(a, n: 3), charNGrams(b, n: 3))
        let editScore = normalizedLevenshtein(a, b)
        // Jaccard từ mạnh cho cụm nhiều từ đổi thứ tự; edit + n-gram mạnh cho lỗi chính tả trong từ đơn.
        return max(wordScore, max(editScore, gramScore))
    }

    private static func wordTokens(_ text: String) -> Set<String> {
        var tokens: Set<String> = []
        var current = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if scalar.properties.isAlphabetic || (48...57).contains(scalar.value) {
                current.append(scalar)
            } else if !current.isEmpty {
                tokens.insert(String(current))
                current.removeAll(keepingCapacity: true)
            }
        }
        if !current.isEmpty { tokens.insert(String(current)) }
        return tokens
    }

    private static func charNGrams(_ text: String, n: Int) -> Set<String> {
        let chars = Array(text)
        guard chars.count >= n else { return chars.isEmpty ? [] : [text] }
        var grams: Set<String> = []
        for i in 0...(chars.count - n) {
            grams.insert(String(chars[i..<(i + n)]))
        }
        return grams
    }

    private static func jaccard(_ a: Set<String>, _ b: Set<String>) -> Double {
        guard !a.isEmpty || !b.isEmpty else { return 0.0 }
        let inter = a.intersection(b).count
        let union = a.union(b).count
        return union == 0 ? 0.0 : Double(inter) / Double(union)
    }

    private static func normalizedLevenshtein(_ a: String, _ b: String) -> Double {
        let sa = Array(a), sb = Array(b)
        let m = sa.count, n = sb.count
        let maxLen = max(m, n)
        guard maxLen > 0 else { return 1.0 }
        // Giới hạn đường chéo dài để không tốn O(m*n) trên chuỗi quá dài.
        if maxLen > 256 { return 0.0 }
        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)
        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = sa[i - 1] == sb[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, min(curr[j - 1] + 1, prev[j - 1] + cost))
            }
            swap(&prev, &curr)
        }
        return max(0.0, 1.0 - Double(prev[n]) / Double(maxLen))
    }
}

extension JoinGroupLibrary {
    private struct ParsedFuzzyOptions {
        var threshold: Double = 0.8
        var ignoreCase: Bool = true
        var ignoreSpace: Bool = true
        var numberOfMatches: Int? = nil
        var transformMap: [String: String] = [:]
    }

    /// `Table.FuzzyNestedJoin(table1, key1, table2, key2, newColumnName, joinKind?, joinOptions?)`
    static let fuzzyNestedJoin = MFunction(
        name: "Table.FuzzyNestedJoin",
        parameters: [
            MParameter(name: "table1"), MParameter(name: "key1"),
            MParameter(name: "table2"), MParameter(name: "key2"),
            MParameter(name: "newColumnName"),
            MParameter(name: "joinKind", isOptional: true),
            MParameter(name: "joinOptions", isOptional: true),
        ],
        observed: false
    ) { args in
        let fn = "Table.FuzzyNestedJoin"
        let left = try args.table(0, fn), right = try args.table(2, fn)
        let leftKey = try fuzzyColumnIndices(left, args[1], function: fn)
        let rightKey = try fuzzyColumnIndices(right, args[3], function: fn)
        guard leftKey.count == rightKey.count else {
            throw MError.expression(lt("\(fn): số cột khoá hai bảng phải bằng nhau", "\(fn): both tables must have the same number of key columns"))
        }
        let newName = try args.text(4, fn)
        if left.index(ofColumn: newName) != nil {
            throw MError.expression(lt("\(fn): cột '\(newName)' đã có", "\(fn): column '\(newName)' already exists"))
        }
        let kind = try fuzzyJoinKind(args.optional(5), function: fn, default: 1)
        let opts = try parseFuzzyOptions(args.optional(6), function: fn)
        let pairs = try fuzzyMatches(left: left, leftKey: leftKey, right: right, rightKey: rightKey, kind: kind, options: opts, function: fn)

        var leftRows: [Int?] = [], groups: [[Int]] = []
        for (l, r) in pairs {
            if let l, let r {
                if leftRows.last.flatMap({ $0 }) == l { groups[groups.count - 1].append(r) } else { leftRows.append(l); groups.append([r]) }
            } else if let l {
                leftRows.append(l); groups.append([])
            } else if let r {
                leftRows.append(nil); groups.append([r])
            }
        }
        var names: [String] = [], types: [MType?] = [], columns: [[MValue]] = []
        for (index, column) in left.columns.enumerated() {
            names.append(column.name)
            types.append(MTables.type(of: column))
            columns.append(leftRows.map { row in row.map { MTables.cell(left, row: $0, column: index) } ?? .null })
        }
        names.append(newName)
        types.append(MType(.text, isNullable: true))
        columns.append(Array(repeating: .null, count: leftRows.count))
        let nestedTables = try groups.map { try TableRowsHelper.sliceRows(table: right, rowIndices: $0) }
        return .table(try MTables.build(names: names, types: types, columns: columns, nested: [left.columns.count: nestedTables]))
    }

    /// `Table.FuzzyJoin(table1, key1, table2, key2, joinKind?, joinOptions?)`
    static let fuzzyJoin = MFunction(
        name: "Table.FuzzyJoin",
        parameters: [
            MParameter(name: "table1"), MParameter(name: "key1"),
            MParameter(name: "table2"), MParameter(name: "key2"),
            MParameter(name: "joinKind", isOptional: true),
            MParameter(name: "joinOptions", isOptional: true),
        ],
        observed: false
    ) { args in
        let fn = "Table.FuzzyJoin"
        let left = try args.table(0, fn), right = try args.table(2, fn)
        let leftKey = try fuzzyColumnIndices(left, args[1], function: fn)
        let rightKey = try fuzzyColumnIndices(right, args[3], function: fn)
        guard leftKey.count == rightKey.count else {
            throw MError.expression(lt("\(fn): số cột khoá hai bảng phải bằng nhau", "\(fn): both tables must have the same number of key columns"))
        }
        let kind = try fuzzyJoinKind(args.optional(4), function: fn, default: 0)
        let opts = try parseFuzzyOptions(args.optional(5), function: fn)
        let leftSet = Set(left.columns.map(\.name))
        if let clash = right.columns.first(where: { leftSet.contains($0.name) }) {
            throw MError.expression(lt("\(fn): trùng tên cột '\(clash.name)' giữa hai bảng", "\(fn): duplicate column name '\(clash.name)' between tables"))
        }
        let pairs = try fuzzyMatches(left: left, leftKey: leftKey, right: right, rightKey: rightKey, kind: kind, options: opts, function: fn)
        var names: [String] = [], types: [MType?] = [], columns: [[MValue]] = []
        for (i, col) in left.columns.enumerated() {
            names.append(col.name); types.append(MTables.type(of: col))
            columns.append(pairs.map { $0.0.map { MTables.cell(left, row: $0, column: i) } ?? .null })
        }
        for (i, col) in right.columns.enumerated() {
            names.append(col.name); types.append(MTables.type(of: col))
            columns.append(pairs.map { $0.1.map { MTables.cell(right, row: $0, column: i) } ?? .null })
        }
        return .table(try MTables.build(names: names, types: types, columns: columns))
    }

    private static func fuzzyColumnIndices(_ table: TableData, _ value: MValue, function: String) throws -> [Int] {
        try TableRowsHelper.extractColumnNames(value, functionName: function).map { name in
            guard let index = table.index(ofColumn: name) else {
                throw MError.expression(lt("\(function): không tìm thấy cột '\(name)'", "\(function): column '\(name)' not found"))
            }
            return index
        }
    }

    private static func fuzzyJoinKind(_ value: MValue?, function: String, default fallback: Int) throws -> Int {
        guard let value else { return fallback }
        guard let n = MOperators.number(value), (0...5).contains(n), n == n.rounded() else {
            throw MError.expression(lt("\(function): kiểu join không hợp lệ", "\(function): invalid join kind"))
        }
        return Int(n)
    }

    private static func parseFuzzyOptions(_ value: MValue?, function: String) throws -> ParsedFuzzyOptions {
        var opts = ParsedFuzzyOptions()
        guard let value else { return opts }
        guard case .record(let fields) = value else {
            throw MError.expression(lt("\(function): joinOptions phải là bản ghi", "\(function): joinOptions must be a record"))
        }
        for field in fields {
            let k = field.name
            let v = field.value
            switch k {
            case "Threshold":
                guard let n = MOperators.number(v), n.isFinite, (0.0...1.0).contains(n) else {
                    throw MError.expression(lt("\(function): Threshold phải nằm trong 0...1", "\(function): Threshold must be within 0...1"))
                }
                opts.threshold = n
            case "IgnoreCase":
                if case .logical(let b) = v { opts.ignoreCase = b }
            case "IgnoreSpace":
                if case .logical(let b) = v { opts.ignoreSpace = b }
            case "NumberOfMatches":
                if case .null = v { opts.numberOfMatches = nil }
                else if let n = MOperators.number(v), n >= 0, n == n.rounded() { opts.numberOfMatches = Int(n) }
            case "TransformationTable":
                if case .table(let t) = v,
                   let fromIdx = t.index(ofColumn: "From"),
                   let toIdx = t.index(ofColumn: "To") {
                    for r in 0..<t.rowCount {
                        if case .string(let fromStr) = t.value(row: r, column: fromIdx),
                           case .string(let toStr) = t.value(row: r, column: toIdx) {
                            let key = opts.ignoreCase ? fromStr.lowercased() : fromStr
                            opts.transformMap[key] = toStr
                        }
                    }
                }
            default:
                break
            }
        }
        return opts
    }

    private static func fuzzyKeyText(_ value: StoredValue, options: ParsedFuzzyOptions) -> String? {
        let raw: String
        switch value {
        case .blank: return nil
        case .string(let s): raw = s
        case .integer(let i): raw = String(i)
        case .double(let d): raw = String(d)
        case .currency(let c): raw = String(Double(c) / 10_000)
        case .boolean(let b): raw = b ? "true" : "false"
        case .dateTime(let dt): raw = String(dt)
        }
        let lookup = options.ignoreCase ? raw.lowercased() : raw
        return options.transformMap[lookup] ?? raw
    }

    private static func fuzzyMatches(left: TableData, leftKey: [Int], right: TableData, rightKey: [Int],
                                     kind: Int, options: ParsedFuzzyOptions, function: String) throws -> [(Int?, Int?)] {
        for col in leftKey {
            if let (row, message) = left.errorMask[col]?.min(by: { $0.key < $1.key }) {
                throw MError.expression(lt("\(function): ô lỗi ở cột khoá '\(left.columns[col].name)' dòng \(row + 1): \(message)",
                                           "\(function): error cell in key column '\(left.columns[col].name)' row \(row + 1): \(message)"))
            }
        }
        for col in rightKey {
            if let (row, message) = right.errorMask[col]?.min(by: { $0.key < $1.key }) {
                throw MError.expression(lt("\(function): ô lỗi ở cột khoá '\(right.columns[col].name)' dòng \(row + 1): \(message)",
                                           "\(function): error cell in key column '\(right.columns[col].name)' row \(row + 1): \(message)"))
            }
        }

        let leftTexts: [[String?]] = (0..<left.rowCount).map { r in leftKey.map { fuzzyKeyText(left.value(row: r, column: $0), options: options) } }
        let rightTexts: [[String?]] = (0..<right.rowCount).map { r in rightKey.map { fuzzyKeyText(right.value(row: r, column: $0), options: options) } }

        var matchedRight = Set<Int>()
        var pairs: [(Int?, Int?)] = []

        for l in 0..<left.rowCount {
            let lRow = leftTexts[l]
            var scored: [(row: Int, score: Double)] = []
            for r in 0..<right.rowCount {
                let rRow = rightTexts[r]
                var allMatched = true
                var scoreSum = 0.0
                for k in 0..<leftKey.count {
                    let lv = lRow[k], rv = rRow[k]
                    let s: Double
                    if let lv, let rv {
                        s = FuzzyMatcher.similarity(lv, rv, ignoreCase: options.ignoreCase, ignoreSpace: options.ignoreSpace)
                    } else if lv == nil && rv == nil {
                        s = 1.0
                    } else {
                        s = 0.0
                    }
                    if s < options.threshold { allMatched = false; break }
                    scoreSum += s
                }
                if allMatched {
                    scored.append((r, scoreSum / Double(max(leftKey.count, 1))))
                }
            }
            if let limit = options.numberOfMatches {
                scored.sort { a, b in a.score != b.score ? a.score > b.score : a.row < b.row }
                if scored.count > limit { scored = Array(scored.prefix(limit)) }
            }
            if !scored.isEmpty {
                for m in scored { matchedRight.insert(m.row) }
                if kind == 0 || kind == 1 || kind == 2 || kind == 3 {
                    for m in scored { pairs.append((l, m.row)) }
                }
            } else if kind == 1 || kind == 3 || kind == 4 {
                pairs.append((l, nil))
            }
        }
        if kind == 2 || kind == 3 || kind == 5 {
            for r in 0..<right.rowCount where !matchedRight.contains(r) {
                pairs.append((nil, r))
            }
        }
        return pairs
    }
}
