// Phase L Đợt 5 (L5-02): Bộ đánh giá Visual Calculations trên ma trận kết quả visual (11 hàm cửa sổ & phân cấp).
import DAXEngine
import Foundation
import PBIXKit

/// Định nghĩa một Visual Calculation lưu trực tiếp trên visual (không sửa mô hình dữ liệu).
public struct VisualCalculationSpec: Identifiable, Codable, Hashable, Sendable {
    public static let pbirObjectName = "visualCalculations"
    public static let annotationName = "BIPro_VisualCalculations"

    public var id: String
    public var name: String
    public var expression: String
    public var isHidden: Bool

    public init(id: String = UUID().uuidString.lowercased(), name: String, expression: String, isHidden: Bool = false) {
        self.id = id
        self.name = name
        self.expression = expression
        self.isHidden = isHidden
    }

    /// Đọc danh sách Visual Calculation từ `visual.annotations["BIPro_VisualCalculations"]` (chuẩn `visualContainer_2.15.0`), fallback `visual.objects`.
    public static func loadAll(from visual: ReportVisual) -> [VisualCalculationSpec] {
        if let raw = visual.annotations[annotationName],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([VisualCalculationSpec].self, from: data) {
            return decoded
        }
        return loadAll(from: visual.objects)
    }

    /// Mã hoá danh sách Visual Calculation sang JSON chuẩn cho `visual.annotations["BIPro_VisualCalculations"]`.
    public static func encodeAnnotationJSON(_ specs: [VisualCalculationSpec]) -> String? {
        guard !specs.isEmpty,
              let data = try? JSONEncoder().encode(specs),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }

    public static func loadAll(from objects: ObjectProperties) -> [VisualCalculationSpec] {
        guard case .array(let entries)? = objects.json[pbirObjectName] else { return [] }
        return entries.compactMap { entry in
            guard let raw = entry["properties"]?["spec"]?["expr"]?["Literal"]?["Value"]?.string else { return nil }
            var s = raw
            if s.hasPrefix("'"), s.hasSuffix("'"), s.count >= 2 {
                s = String(s.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
            }
            guard let data = s.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(VisualCalculationSpec.self, from: data)
        }
    }

    public static func encodePBIRArrayJSON(_ specs: [VisualCalculationSpec]) -> String? {
        guard !specs.isEmpty else { return nil }
        let entries: [[String: Any]] = specs.compactMap { spec in
            guard let data = try? JSONEncoder().encode(spec),
                  let json = String(data: data, encoding: .utf8) else { return nil }
            let escaped = json.replacingOccurrences(of: "'", with: "''")
            return [
                "properties": [
                    "spec": ["expr": ["Literal": ["Value": "'\(escaped)'"]]],
                ],
                "selector": ["id": spec.id],
            ]
        }
        guard !entries.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: entries, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }
}

/// Dữ liệu ma trận chuẩn hoá cho `VisualCalculationEvaluator`.
public struct VisualCalculationMatrix: Sendable, Equatable {
    /// Tên các cột số liệu (ví dụ `["Sales", "Cost"]`).
    public var columns: [String]
    /// Giá trị từng hàng theo thứ tự `columns` (`nil` = `BLANK`).
    public var rows: [[Double?]]
    /// Tên các cấp phân cấp (từ gốc 0 trở xuống, ví dụ `["Year", "Quarter", "Month"]`).
    public var levelNames: [String]
    /// Chỉ số cấp phân cấp của từng hàng (mặc định 0 nếu phẳng).
    public var rowLevels: [Int]
    /// Chỉ số hàng cha của từng hàng trong phân cấp (`nil` = hàng gốc).
    public var parentIndices: [Int?]

    public init(
        columns: [String],
        rows: [[Double?]],
        levelNames: [String] = [],
        rowLevels: [Int] = [],
        parentIndices: [Int?] = []
    ) {
        self.columns = columns
        self.rows = rows
        self.levelNames = levelNames
        self.rowLevels = rowLevels.isEmpty ? Array(repeating: 0, count: rows.count) : rowLevels
        self.parentIndices = parentIndices.isEmpty ? Array(repeating: nil, count: rows.count) : parentIndices
    }

    func columnIndex(named name: String) -> Int? {
        columns.firstIndex { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    func levelIndex(named name: String) -> Int? {
        levelNames.firstIndex { $0.caseInsensitiveCompare(name) == .orderedSame }
    }
}

public enum VisualCalcError: Error, LocalizedError, Equatable {
    case syntax(String)
    case unknownField(String)
    case unsupportedFunction(String)
    case arity(String)

    public var errorDescription: String? {
        switch self {
        case .syntax(let m), .unknownField(let m), .unsupportedFunction(let m), .arity(let m): return m
        }
    }
}

/// Bộ phân tích & đánh giá 11 hàm cửa sổ/phân cấp Visual Calculations (`RUNNINGSUM`, `MOVINGAVERAGE`, `PREVIOUS`, `NEXT`,
/// `FIRST`, `LAST`, `INDEX`, `RANGE`, `COLLAPSE`, `EXPAND`, `ISATLEVEL`) kèm toán tử số học, `IF`, `DIVIDE`, `BLANK`, `ISBLANK`.
public enum VisualCalculationEvaluator {
    public static let supportedWindowFunctions: [String] = [
        "RUNNINGSUM", "MOVINGAVERAGE", "PREVIOUS", "NEXT", "FIRST", "LAST",
        "INDEX", "RANGE", "COLLAPSE", "EXPAND", "ISATLEVEL",
    ]

    public static func evaluate(_ spec: VisualCalculationSpec, on matrix: VisualCalculationMatrix) throws -> [Double?] {
        let tokens = try tokenize(spec.expression)
        var parser = Parser(tokens: tokens)
        let ast = try parser.parseExpression()
        if parser.peek() != nil {
            throw VisualCalcError.syntax("Unexpected token '\(parser.peek() ?? "")'")
        }
        var results: [Double?] = []
        results.reserveCapacity(matrix.rows.count)
        for row in 0..<matrix.rows.count {
            results.append(try eval(ast, row: row, matrix: matrix))
        }
        return results
    }

    /// Chuyển đổi `DataView` của visual hiện tại sang `VisualCalculationMatrix` và đánh giá.
    static func evaluate(_ spec: VisualCalculationSpec, on dataView: DataView) throws -> [Double?] {
        let matrix = matrixFrom(dataView: dataView)
        return try evaluate(spec, on: matrix)
    }

    static func matrixFrom(dataView: DataView) -> VisualCalculationMatrix {
        switch dataView {
        case .categorical(let cat):
            let cols = cat.measures.map(\.displayName)
            var rows: [[Double?]] = []
            for cIdx in cat.categories.indices {
                var r: [Double?] = []
                for mIdx in cat.measures.indices {
                    r.append(NumberDisplay.numericValue(cat.cell(measure: mIdx, series: 0, category: cIdx).value))
                }
                rows.append(r)
            }
            return VisualCalculationMatrix(columns: cols, rows: rows, levelNames: cat.categoryLevels.map(\.displayName))
        case .table(let tbl):
            let numericCols = tbl.columns.enumerated().filter { $0.element.isMeasure || tbl.rows.contains(where: { $0.count > $0.count ? false : true }) }
            let colIndices = tbl.columns.indices.filter { idx in
                tbl.columns[idx].isMeasure || tbl.rows.contains { idx < $0.count && NumberDisplay.numericValue($0[idx].value) != nil }
            }
            let cols = colIndices.map { tbl.columns[$0].displayName }
            let rows: [[Double?]] = tbl.rows.map { row in
                colIndices.map { idx in idx < row.count ? NumberDisplay.numericValue(row[idx].value) : nil }
            }
            _ = numericCols
            return VisualCalculationMatrix(columns: cols, rows: rows, levelNames: tbl.columns.filter { !$0.isMeasure }.map(\.displayName))
        case .matrix(let mat):
            let cols = mat.measures.map(\.displayName)
            var rows: [[Double?]] = []
            var levels: [Int] = []
            var parents: [Int?] = []
            var lastAtLevel: [Int: Int] = [:]
            for rIdx in mat.rows.indices {
                let header = mat.rows[rIdx]
                let lvl = header.level
                levels.append(lvl)
                parents.append(lvl > 0 ? lastAtLevel[lvl - 1] : nil)
                lastAtLevel[lvl] = rIdx
                var rowVals: [Double?] = []
                for mIdx in mat.measures.indices {
                    let cell = mat.cell(row: rIdx, column: 0, measure: mIdx)
                    rowVals.append(NumberDisplay.numericValue(cell.value))
                }
                rows.append(rowVals)
            }
            return VisualCalculationMatrix(
                columns: cols,
                rows: rows,
                levelNames: mat.rowLevels.map(\.displayName),
                rowLevels: levels,
                parentIndices: parents
            )
        default:
            return VisualCalculationMatrix(columns: [], rows: [])
        }
    }

    // MARK: - AST & Tokenizer

    private indirect enum Node {
        case number(Double)
        case bool(Bool)
        case field(String)
        case ident(String)
        case unary(String, Node)
        case binary(String, Node, Node)
        case call(String, [Node])
    }

    private static func tokenize(_ source: String) throws -> [String] {
        var out: [String] = []
        let chars = Array(source)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace { i += 1; continue }
            if c == "[" {
                var j = i + 1
                var name = ""
                while j < chars.count {
                    if chars[j] == "]" {
                        if j + 1 < chars.count && chars[j + 1] == "]" {
                            name.append("]"); j += 2; continue
                        }
                        break
                    }
                    name.append(chars[j]); j += 1
                }
                guard j < chars.count && chars[j] == "]" else {
                    throw VisualCalcError.syntax("Unclosed '[' field reference")
                }
                out.append("[\(name)]")
                i = j + 1
                continue
            }
            if c.isNumber || (c == "." && i + 1 < chars.count && chars[i + 1].isNumber) {
                var j = i
                while j < chars.count && (chars[j].isNumber || chars[j] == ".") { j += 1 }
                out.append(String(chars[i..<j]))
                i = j
                continue
            }
            if c.isLetter || c == "_" {
                var j = i
                while j < chars.count && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_" || chars[j] == ".") { j += 1 }
                out.append(String(chars[i..<j]))
                i = j
                continue
            }
            if i + 1 < chars.count {
                let pair = String(chars[i...i + 1])
                if ["<>", "<=", ">=", "&&", "||"].contains(pair) {
                    out.append(pair); i += 2; continue
                }
            }
            if "+-*/(),=<>".contains(c) {
                out.append(String(c)); i += 1; continue
            }
            throw VisualCalcError.syntax("Unexpected character '\(c)'")
        }
        return out
    }

    private struct Parser {
        let tokens: [String]
        var idx = 0

        func peek() -> String? { idx < tokens.count ? tokens[idx] : nil }
        mutating func consume() -> String? {
            guard idx < tokens.count else { return nil }
            defer { idx += 1 }
            return tokens[idx]
        }

        mutating func parseExpression() throws -> Node { try parseComparison() }

        mutating func parseComparison() throws -> Node {
            var left = try parseAdditive()
            while let op = peek(), ["=", "<>", "<", "<=", ">", ">="].contains(op) {
                _ = consume()
                let right = try parseAdditive()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseAdditive() throws -> Node {
            var left = try parseMultiplicative()
            while let op = peek(), op == "+" || op == "-" {
                _ = consume()
                let right = try parseMultiplicative()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseMultiplicative() throws -> Node {
            var left = try parseUnary()
            while let op = peek(), op == "*" || op == "/" {
                _ = consume()
                let right = try parseUnary()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseUnary() throws -> Node {
            if let op = peek(), op == "-" || op == "+" {
                _ = consume()
                return .unary(op, try parseUnary())
            }
            return try parsePrimary()
        }

        mutating func parsePrimary() throws -> Node {
            guard let tok = consume() else {
                throw VisualCalcError.syntax("Unexpected end of expression")
            }
            if tok == "(" {
                let inner = try parseExpression()
                guard consume() == ")" else { throw VisualCalcError.syntax("Expected ')'") }
                return inner
            }
            if tok.hasPrefix("["), tok.hasSuffix("]") {
                return .field(String(tok.dropFirst().dropLast()))
            }
            if let num = Double(tok) {
                return .number(num)
            }
            let upper = tok.uppercased()
            if upper == "TRUE" { return .bool(true) }
            if upper == "FALSE" { return .bool(false) }
            if peek() == "(" {
                _ = consume()
                var args: [Node] = []
                if peek() != ")" {
                    while true {
                        args.append(try parseExpression())
                        if peek() == "," { _ = consume(); continue }
                        break
                    }
                }
                guard consume() == ")" else { throw VisualCalcError.syntax("Expected ')' after arguments of \(tok)") }
                return .call(upper, args)
            }
            return .ident(tok)
        }
    }

    // MARK: - Evaluation

    private static func eval(_ node: Node, row: Int, matrix: VisualCalculationMatrix) throws -> Double? {
        switch node {
        case .number(let n): return n
        case .bool(let b): return b ? 1.0 : 0.0
        case .field(let name):
            guard let colIdx = matrix.columnIndex(named: name) else {
                throw VisualCalcError.unknownField("Unknown field '[\(name)]'")
            }
            guard row >= 0, row < matrix.rows.count, colIdx < matrix.rows[row].count else { return nil }
            return matrix.rows[row][colIdx]
        case .ident(let word):
            if word.uppercased() == "ROWS" || word.uppercased() == "COLUMNS" { return 0 }
            throw VisualCalcError.unknownField("Unknown identifier '\(word)'")
        case .unary(let op, let sub):
            guard let v = try eval(sub, row: row, matrix: matrix) else { return nil }
            return op == "-" ? -v : v
        case .binary(let op, let lhs, let rhs):
            let a = try eval(lhs, row: row, matrix: matrix)
            let b = try eval(rhs, row: row, matrix: matrix)
            switch op {
            case "+": return (a == nil && b == nil) ? nil : (a ?? 0) + (b ?? 0)
            case "-": return (a == nil && b == nil) ? nil : (a ?? 0) - (b ?? 0)
            case "*":
                guard let a, let b else { return nil }
                return a * b
            case "/":
                guard let a, let b, abs(b) > 1e-15 else { return nil }
                return a / b
            case "=": return (a == b) ? 1.0 : 0.0
            case "<>": return (a != b) ? 1.0 : 0.0
            case "<": return ((a ?? 0) < (b ?? 0)) ? 1.0 : 0.0
            case "<=": return ((a ?? 0) <= (b ?? 0)) ? 1.0 : 0.0
            case ">": return ((a ?? 0) > (b ?? 0)) ? 1.0 : 0.0
            case ">=": return ((a ?? 0) >= (b ?? 0)) ? 1.0 : 0.0
            default: throw VisualCalcError.syntax("Unsupported operator '\(op)'")
            }
        case .call(let fn, let args):
            return try evalCall(fn, args: args, row: row, matrix: matrix)
        }
    }

    private static func evalCall(_ fn: String, args: [Node], row: Int, matrix: VisualCalculationMatrix) throws -> Double? {
        let count = matrix.rows.count
        switch fn {
        case "BLANK":
            return nil
        case "ISBLANK":
            guard args.count == 1 else { throw VisualCalcError.arity("ISBLANK expects 1 argument") }
            return (try eval(args[0], row: row, matrix: matrix) == nil) ? 1.0 : 0.0
        case "ABS":
            guard args.count == 1 else { throw VisualCalcError.arity("ABS expects 1 argument") }
            return try eval(args[0], row: row, matrix: matrix).map(abs)
        case "ROUND":
            guard args.count == 2 else { throw VisualCalcError.arity("ROUND expects 2 arguments") }
            guard let v = try eval(args[0], row: row, matrix: matrix) else { return nil }
            let digits = Int((try eval(args[1], row: row, matrix: matrix) ?? 0).rounded())
            let scale = pow(10.0, Double(digits))
            return (v * scale).rounded() / scale
        case "DIVIDE":
            guard args.count >= 2 && args.count <= 3 else { throw VisualCalcError.arity("DIVIDE expects 2 or 3 arguments") }
            let num = try eval(args[0], row: row, matrix: matrix)
            let den = try eval(args[1], row: row, matrix: matrix)
            let alt = args.count == 3 ? try eval(args[2], row: row, matrix: matrix) : nil
            guard let den, abs(den) > 1e-15 else { return alt }
            guard let num else { return nil }
            return num / den
        case "IF":
            guard args.count >= 2 && args.count <= 3 else { throw VisualCalcError.arity("IF expects 2 or 3 arguments") }
            let cond = (try eval(args[0], row: row, matrix: matrix) ?? 0) != 0
            if cond { return try eval(args[1], row: row, matrix: matrix) }
            return args.count == 3 ? try eval(args[2], row: row, matrix: matrix) : nil

        // MARK: 11 hàm cửa sổ & phân cấp Visual Calculations

        case "RUNNINGSUM":
            guard args.count >= 1 else { throw VisualCalcError.arity("RUNNINGSUM expects at least 1 argument") }
            var sum = 0.0
            var any = false
            for r in 0...row {
                if let v = try eval(args[0], row: r, matrix: matrix) {
                    sum += v
                    any = true
                }
            }
            return any ? sum : nil

        case "MOVINGAVERAGE":
            guard args.count >= 2 else { throw VisualCalcError.arity("MOVINGAVERAGE expects (expr, windowSize[, includeCurrent])") }
            let winSize = max(1, Int((try eval(args[1], row: row, matrix: matrix) ?? 1).rounded()))
            let includeCurrent = args.count >= 3 ? ((try eval(args[2], row: row, matrix: matrix) ?? 1) != 0) : true
            let endRow = includeCurrent ? row : (row - 1)
            guard endRow >= 0 else { return nil }
            let startRow = max(0, endRow - winSize + 1)
            var sum = 0.0
            var n = 0
            for r in startRow...endRow {
                if let v = try eval(args[0], row: r, matrix: matrix) {
                    sum += v
                    n += 1
                }
            }
            return n > 0 ? sum / Double(n) : nil

        case "PREVIOUS":
            guard args.count >= 1 else { throw VisualCalcError.arity("PREVIOUS expects (expr[, steps])") }
            let steps = args.count >= 2 ? Int((try eval(args[1], row: row, matrix: matrix) ?? 1).rounded()) : 1
            let target = row - steps
            guard target >= 0 && target < count else { return nil }
            return try eval(args[0], row: target, matrix: matrix)

        case "NEXT":
            guard args.count >= 1 else { throw VisualCalcError.arity("NEXT expects (expr[, steps])") }
            let steps = args.count >= 2 ? Int((try eval(args[1], row: row, matrix: matrix) ?? 1).rounded()) : 1
            let target = row + steps
            guard target >= 0 && target < count else { return nil }
            return try eval(args[0], row: target, matrix: matrix)

        case "FIRST":
            guard args.count >= 1 else { throw VisualCalcError.arity("FIRST expects 1 argument") }
            guard count > 0 else { return nil }
            return try eval(args[0], row: 0, matrix: matrix)

        case "LAST":
            guard args.count >= 1 else { throw VisualCalcError.arity("LAST expects 1 argument") }
            guard count > 0 else { return nil }
            return try eval(args[0], row: count - 1, matrix: matrix)

        case "INDEX":
            guard args.count >= 2 else { throw VisualCalcError.arity("INDEX expects (expr, position)") }
            let pos = Int((try eval(args[1], row: row, matrix: matrix) ?? 1).rounded())
            let target: Int
            if pos > 0 { target = pos - 1 }
            else if pos < 0 { target = count + pos }
            else { return nil }
            guard target >= 0 && target < count else { return nil }
            return try eval(args[0], row: target, matrix: matrix)

        case "RANGE":
            guard args.count >= 2 else { throw VisualCalcError.arity("RANGE expects (expr, steps)") }
            let steps = Int((try eval(args[1], row: row, matrix: matrix) ?? 0).rounded())
            let lo = max(0, min(row, row - steps))
            let hi = min(count - 1, max(row, row - steps))
            var sum = 0.0
            var any = false
            for r in lo...hi {
                if let v = try eval(args[0], row: r, matrix: matrix) {
                    sum += v
                    any = true
                }
            }
            return any ? sum : nil

        case "COLLAPSE":
            guard args.count >= 1 else { throw VisualCalcError.arity("COLLAPSE expects (expr[, axis])") }
            let curParent = row < matrix.parentIndices.count ? matrix.parentIndices[row] : nil
            let curLevel = row < matrix.rowLevels.count ? matrix.rowLevels[row] : 0
            // Tổng tất cả anh em cùng cha (hoặc tổng toàn bảng ở cấp gốc).
            var sum = 0.0
            var any = false
            for r in 0..<count {
                let p = r < matrix.parentIndices.count ? matrix.parentIndices[r] : nil
                let lvl = r < matrix.rowLevels.count ? matrix.rowLevels[r] : 0
                if lvl == curLevel && p == curParent {
                    if let v = try eval(args[0], row: r, matrix: matrix) {
                        sum += v
                        any = true
                    }
                }
            }
            return any ? sum : nil

        case "EXPAND":
            guard args.count >= 1 else { throw VisualCalcError.arity("EXPAND expects (expr[, axis])") }
            // Tổng các dòng con trực tiếp của dòng hiện tại; nếu là lá thì trả chính giá trị hiện tại.
            let children = (0..<count).filter { r in
                r < matrix.parentIndices.count && matrix.parentIndices[r] == row
            }
            if children.isEmpty {
                return try eval(args[0], row: row, matrix: matrix)
            }
            var sum = 0.0
            var any = false
            for c in children {
                if let v = try eval(args[0], row: c, matrix: matrix) {
                    sum += v
                    any = true
                }
            }
            return any ? sum : nil

        case "ISATLEVEL":
            guard args.count == 1 else { throw VisualCalcError.arity("ISATLEVEL expects 1 field argument") }
            let fieldName: String
            switch args[0] {
            case .field(let n), .ident(let n): fieldName = n
            default: throw VisualCalcError.syntax("ISATLEVEL expects a level field name")
            }
            guard let targetLevel = matrix.levelIndex(named: fieldName) else { return 0.0 }
            let curLevel = row < matrix.rowLevels.count ? matrix.rowLevels[row] : 0
            return curLevel == targetLevel ? 1.0 : 0.0

        default:
            throw VisualCalcError.unsupportedFunction("Unsupported visual calculation function '\(fn)'")
        }
    }
}
