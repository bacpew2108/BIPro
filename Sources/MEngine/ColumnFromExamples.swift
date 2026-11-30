// Phase K5-04: Column From Examples (REA: Microsoft.Mashup.DocumentServices.ByExample.TransformGenerators.*).
// Tập sinh biến đổi hữu hạn theo thứ tự ưu tiên từ đơn giản tới phức tạp: tham chiếu, đổi chữ, phần của ngày, cắt chuỗi,
// tách theo dấu phân cách, tiền tố/hậu tố, ghép cột. Kiểm bằng chính `MEvaluator` trên mọi ví dụ; trả `nil` khi không tìm được
// hoặc mơ hồ trên các dòng xem trước còn lại.

import ColumnStore
import Foundation

public struct ColumnExampleInput: Sendable, Equatable {
    public let row: Int
    public let result: MLiteral

    public init(row: Int, result: MLiteral) {
        self.row = row
        self.result = result
    }
}

public enum ColumnFromExamplesSynthesizer {
    private static let commonDelimiters = [" ", "-", "_", "/", ",", ":", ".", "@", "|", ";"]
    private static let bracketPairs: [(String, String)] = [("(", ")"), ("[", "]"), ("{", "}"), ("<", ">"), ("\"", "\"")]
    private static let combineDelimiters = [" ", ", ", "-", " - ", "_", "/", ":", ""]

    /// Tìm một biểu thức M trên một dòng (dùng cho `Table.AddColumn(..., each <expr>)`) khớp toàn bộ `examples`.
    /// Trả `nil` nếu không có ứng viên khớp hoặc có hai ứng viên cùng bậc ưu tiên cho kết quả khác nhau trên dữ liệu xem trước.
    public static func synthesize(
        in table: TableData,
        columns: [String],
        examples: [ColumnExampleInput]
    ) async -> String? {
        guard !examples.isEmpty, table.rowCount > 0 else { return nil }
        let targetCols = columns.isEmpty ? table.columns.map(\.name) : columns.filter { table.index(ofColumn: $0) != nil }
        guard !targetCols.isEmpty else { return nil }
        for ex in examples where ex.row < 0 || ex.row >= table.rowCount { return nil }

        // Kiểm tra theo từng nhóm ưu tiên (đơn giản trước); chỉ xét các nhóm kế tiếp nếu nhóm hiện tại không có ứng viên khớp.
        let tiers: [[String]] = [
            tier1DirectAndCase(table: table, columns: targetCols),
            tier2DateParts(table: table, columns: targetCols),
            tier3Substrings(table: table, columns: targetCols, examples: examples),
            tier4Delimiters(table: table, columns: targetCols, examples: examples),
            tier5AffixesAndCombine(table: table, columns: targetCols, examples: examples),
        ]

        let sampleRows = Array(0..<min(table.rowCount, 20))
        for tier in tiers {
            if Task.isCancelled { return nil }
            var matches: [(formula: String, outputs: [MValue])] = []
            var seenFormulas = Set<String>()
            for formula in tier {
                if Task.isCancelled { return nil }
                guard seenFormulas.insert(formula).inserted else { continue }
                guard let expr = try? MParser.parse("each \(formula)") else { continue }
                guard await matchesAll(expr: expr, table: table, examples: examples) else { continue }
                let previewOuts = await evaluateSample(expr: expr, table: table, rows: sampleRows)
                // Bỏ qua ứng viên trùng hệt đầu ra với ứng viên đã giữ trong cùng bậc.
                if !matches.contains(where: { $0.outputs == previewOuts }) {
                    matches.append((formula, previewOuts))
                }
                if matches.count > 1 { break }
            }
            if matches.count == 1 {
                return matches[0].formula
            }
            if matches.count > 1 {
                // Mơ hồ ở cùng bậc ưu tiên: không đoán bừa.
                return nil
            }
        }
        return nil
    }

    // MARK: - Candidate Tiers

    private static func tier1DirectAndCase(table: TableData, columns: [String]) -> [String] {
        var out: [String] = []
        for col in columns {
            let f = StepFactory.fieldSelector(col)
            out.append(f)
            if isTextColumn(table, col) {
                out.append("Text.Upper(\(f))")
                out.append("Text.Lower(\(f))")
                out.append("Text.Proper(\(f))")
                out.append("Text.Trim(\(f))")
                out.append("Text.Length(\(f))")
            }
        }
        return out
    }

    private static func tier2DateParts(table: TableData, columns: [String]) -> [String] {
        var out: [String] = []
        for col in columns where isDateColumn(table, col) {
            let f = StepFactory.fieldSelector(col)
            for kind in DateExtractKind.exampleKinds {
                out.append("\(kind.functionName)(\(f))")
            }
        }
        return out
    }

    private static func tier3Substrings(table: TableData, columns: [String], examples: [ColumnExampleInput]) -> [String] {
        guard let first = examples.first, case .text(let target) = first.result, !target.isEmpty else { return [] }
        var out: [String] = []
        for col in columns where isTextColumn(table, col) {
            guard let src = stringCell(table, row: first.row, column: col), !src.isEmpty else { continue }
            let f = StepFactory.fieldSelector(col)
            let tLen = target.count
            if src.hasPrefix(target) && tLen < src.count {
                out.append("Text.Start(\(f), \(tLen))")
            }
            if src.hasSuffix(target) && tLen < src.count {
                out.append("Text.End(\(f), \(tLen))")
            }
            if let range = src.range(of: target) {
                let offset = src.distance(from: src.startIndex, to: range.lowerBound)
                if offset > 0 && offset + tLen < src.count {
                    out.append("Text.Range(\(f), \(offset), \(tLen))")
                }
            }
        }
        return out
    }

    private static func tier4Delimiters(table: TableData, columns: [String], examples: [ColumnExampleInput]) -> [String] {
        guard let first = examples.first, case .text(let target) = first.result, !target.isEmpty else { return [] }
        var out: [String] = []
        for col in columns where isTextColumn(table, col) {
            guard let src = stringCell(table, row: first.row, column: col), !src.isEmpty else { continue }
            let f = StepFactory.fieldSelector(col)
            for d in commonDelimiters where src.contains(d) {
                let qd = StepFactory.quote(d)
                if src.hasPrefix(target + d) {
                    out.append("Text.BeforeDelimiter(\(f), \(qd))")
                }
                if src.hasSuffix(d + target) || src.components(separatedBy: d).dropFirst().joined(separator: d) == target {
                    out.append("Text.AfterDelimiter(\(f), \(qd))")
                }
                if src.contains(d + target + d) {
                    out.append("Text.BetweenDelimiters(\(f), \(qd), \(qd))")
                }
            }
            for (open, close) in bracketPairs where src.contains(open + target + close) {
                out.append("Text.BetweenDelimiters(\(f), \(StepFactory.quote(open)), \(StepFactory.quote(close)))")
            }
        }
        return out
    }

    private static func tier5AffixesAndCombine(table: TableData, columns: [String], examples: [ColumnExampleInput]) -> [String] {
        guard let first = examples.first, case .text(let target) = first.result, !target.isEmpty else { return [] }
        var out: [String] = []
        // 1. Tiền tố / hậu tố đơn trên một cột
        for col in columns {
            guard let src = displayStringCell(table, row: first.row, column: col), !src.isEmpty else { continue }
            let f = textExpr(table, col)
            if target != src, let range = target.range(of: src) {
                let prefix = String(target[..<range.lowerBound])
                let suffix = String(target[range.upperBound...])
                if !prefix.isEmpty && suffix.isEmpty {
                    out.append("\(StepFactory.quote(prefix)) & \(f)")
                } else if prefix.isEmpty && !suffix.isEmpty {
                    out.append("\(f) & \(StepFactory.quote(suffix))")
                } else if !prefix.isEmpty && !suffix.isEmpty {
                    out.append("\(StepFactory.quote(prefix)) & \(f) & \(StepFactory.quote(suffix))")
                }
            }
        }
        // 2. Ghép 2 cột (cả 2 thứ tự) và 3 cột với dấu phân cách phổ biến
        let maxCombineCols = min(columns.count, 8)
        let subset = Array(columns.prefix(maxCombineCols))
        for i in 0..<subset.count {
            for j in 0..<subset.count where i != j {
                let c1 = subset[i], c2 = subset[j]
                guard let v1 = displayStringCell(table, row: first.row, column: c1),
                      let v2 = displayStringCell(table, row: first.row, column: c2) else { continue }
                for delim in combineDelimiters where v1 + delim + v2 == target {
                    let e1 = textExpr(table, c1), e2 = textExpr(table, c2)
                    out.append("Text.Combine({\(e1), \(e2)}, \(StepFactory.quote(delim)))")
                }
            }
        }
        if subset.count >= 3 && subset.count <= 5 {
            for i in 0..<subset.count {
                for j in 0..<subset.count where j != i {
                    for k in 0..<subset.count where k != i && k != j {
                        let c1 = subset[i], c2 = subset[j], c3 = subset[k]
                        guard let v1 = displayStringCell(table, row: first.row, column: c1),
                              let v2 = displayStringCell(table, row: first.row, column: c2),
                              let v3 = displayStringCell(table, row: first.row, column: c3) else { continue }
                        for delim in combineDelimiters where v1 + delim + v2 + delim + v3 == target {
                            let e1 = textExpr(table, c1), e2 = textExpr(table, c2), e3 = textExpr(table, c3)
                            out.append("Text.Combine({\(e1), \(e2), \(e3)}, \(StepFactory.quote(delim)))")
                        }
                    }
                }
            }
        }
        return out
    }

    // MARK: - Evaluation Helpers

    private static func matchesAll(expr: MExpression, table: TableData, examples: [ColumnExampleInput]) async -> Bool {
        let evaluator = MEvaluator(environment: MEnvironment())
        guard case .function(let fn)? = try? await evaluator.evaluate(expr) else { return false }
        for ex in examples {
            let record = rowRecord(table: table, row: ex.row)
            guard let actual = try? fn.call([record]) else { return false }
            if !valuesMatch(actual: actual, expected: ex.result) { return false }
        }
        return true
    }

    private static func evaluateSample(expr: MExpression, table: TableData, rows: [Int]) async -> [MValue] {
        let evaluator = MEvaluator(environment: MEnvironment())
        guard case .function(let fn)? = try? await evaluator.evaluate(expr) else { return [] }
        return rows.map { row in
            (try? fn.call([rowRecord(table: table, row: row)])) ?? .null
        }
    }

    private static func rowRecord(table: TableData, row: Int) -> MValue {
        var fields: [MField] = []
        fields.reserveCapacity(table.columns.count)
        for col in 0..<table.columns.count {
            fields.append(MField(name: table.columns[col].name, value: MTables.cell(table, row: row, column: col)))
        }
        return .record(fields)
    }

    private static func valuesMatch(actual: MValue, expected: MLiteral) -> Bool {
        switch (actual, expected) {
        case (.null, .null): return true
        case (.logical(let a), .logical(let b)): return a == b
        case (.text(let a), .text(let b)): return a == b
        case (.number(let a), .number(let b)): return abs(a - b) < 1e-9
        case (.currency(let a), .number(let b)): return abs(Double(a) / 10_000.0 - b) < 1e-9
        case (.date(let a), .date(let b)): return abs(a - b) < 1e-6
        case (.dateTime(let a), .dateTime(let b)): return abs(a - b) < 1e-6
        // Cho phép so số nguyên dạng text (ví dụ người dùng gõ "2024" cho Date.Year).
        case (.number(let a), .text(let b)):
            if a == a.rounded() && abs(a) < 1e15 { return String(Int64(a)) == b }
            return String(a) == b
        default: return false
        }
    }

    private static func isTextColumn(_ table: TableData, _ name: String) -> Bool {
        guard let idx = table.index(ofColumn: name) else { return false }
        return table.columns[idx].data.type == .string
    }

    private static func isDateColumn(_ table: TableData, _ name: String) -> Bool {
        guard let idx = table.index(ofColumn: name) else { return false }
        return table.columns[idx].data.type == .dateTime
    }

    private static func textExpr(_ table: TableData, _ name: String) -> String {
        let f = StepFactory.fieldSelector(name)
        return isTextColumn(table, name) ? f : "Text.From(\(f))"
    }

    private static func stringCell(_ table: TableData, row: Int, column: String) -> String? {
        guard let idx = table.index(ofColumn: column) else { return nil }
        if case .string(let s) = table.value(row: row, column: idx) { return s }
        return nil
    }

    private static func displayStringCell(_ table: TableData, row: Int, column: String) -> String? {
        guard let idx = table.index(ofColumn: column) else { return nil }
        switch table.value(row: row, column: idx) {
        case .blank: return nil
        case .string(let s): return s
        case .integer(let i): return String(i)
        case .double(let d): return d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d)
        case .currency(let c): return String(Double(c) / 10_000.0)
        case .boolean(let b): return b ? "true" : "false"
        case .dateTime: return nil
        }
    }
}
