// Phase F: Thư viện hàm M nhóm Replacer, Splitter, Combiner.
import PBIXKit
import Foundation
import ColumnStore

enum ValueReplacerSplitter {
    private static func characterPredicate(_ value: MValue) throws -> @Sendable (String) throws -> Bool {
        switch value {
        case .list(let values):
            let characters = Set(try values.map { value -> String in
                guard case .text(let text) = value, text.count == 1 else {
                    throw MError.expression(lt("Danh sách chuyển tiếp phải chứa các ký tự đơn.",
                                               "A transition list must contain single characters."))
                }
                return text
            })
            return { characters.contains($0) }
        case .function(let function):
            return { character in
                guard case .logical(let matches) = try function.call([.text(character)]) else {
                    throw MError.expression(lt("Điều kiện chuyển tiếp phải trả true hoặc false.",
                                               "A transition predicate must return true or false."))
                }
                return matches
            }
        default:
            throw MError.expression(lt("Điều kiện chuyển tiếp phải là danh sách ký tự hoặc hàm.",
                                       "A transition criterion must be a list of characters or a function."))
        }
    }

    static func splitCsv(input: String, delimiter: String) -> [String] {
        guard !delimiter.isEmpty else { return [input] }
        var result: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(input)
        let delimChars = Array(delimiter)
        var i = 0
        while i < chars.count {
            if chars[i] == "\"" {
                if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                    current.append("\"")
                    i += 2
                    continue
                }
                inQuotes.toggle()
                i += 1
            } else if !inQuotes && chars[i...].starts(with: delimChars) {
                result.append(current)
                current = ""
                i += delimChars.count
            } else {
                current.append(chars[i])
                i += 1
            }
        }
        result.append(current)
        return result
    }

    /// Tách văn bản một lần theo dấu phân cách (trái nhất khi `fromEnd == false`, phải nhất khi `fromEnd == true`).
    static func splitEachDelimiter(input: String, delimiters: [String], quoteStyle: Int, fromEnd: Bool) -> [String] {
        guard let delim = delimiters.first, !delim.isEmpty else { return [input] }
        if quoteStyle == 1 {
            // Quét ranh giới phân cách ngoài cặp nháy kép (QuoteStyle.Csv).
            let chars = Array(input)
            let delimChars = Array(delim)
            var inQuotes = false
            var positions: [Int] = []
            var i = 0
            while i < chars.count {
                if chars[i] == "\"" {
                    if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                        i += 2
                        continue
                    }
                    inQuotes.toggle()
                    i += 1
                } else if !inQuotes && chars[i...].starts(with: delimChars) {
                    positions.append(i)
                    i += delimChars.count
                } else {
                    i += 1
                }
            }
            func unquoteCsv(_ slice: ArraySlice<Character>) -> String {
                var out = ""
                var q = false
                var k = slice.startIndex
                while k < slice.endIndex {
                    if slice[k] == "\"" {
                        if q && k + 1 < slice.endIndex && slice[k + 1] == "\"" {
                            out.append("\"")
                            k += 2
                            continue
                        }
                        q.toggle()
                        k += 1
                    } else {
                        out.append(slice[k])
                        k += 1
                    }
                }
                return out
            }
            guard let splitPos = fromEnd ? positions.last : positions.first else {
                return [unquoteCsv(chars[...])]
            }
            let left = unquoteCsv(chars[..<splitPos])
            let rightStart = splitPos + delimChars.count
            let right = unquoteCsv(chars[rightStart...])
            return [left, right]
        } else {
            let range = fromEnd
                ? input.range(of: delim, options: .backwards)
                : input.range(of: delim)
            guard let range else { return [input] }
            return [String(input[..<range.lowerBound]), String(input[range.upperBound...])]
        }
    }

    static let functions: [MFunction] = [
        MFunction(
            name: "Replacer.ReplaceText",
            parameters: [MParameter(name: "text"), MParameter(name: "old"), MParameter(name: "new")],
            observed: true
        ) { args in
            if case .null = args[0] { return .null }
            let s = try args.text(0, "Replacer.ReplaceText")
            let old = try args.text(1, "Replacer.ReplaceText")
            let new = try args.text(2, "Replacer.ReplaceText")
            return .text(s.replacingOccurrences(of: old, with: new))
        },

        // [SUY ĐOÁN]
        MFunction(
            name: "Replacer.ReplaceValue",
            parameters: [MParameter(name: "value"), MParameter(name: "old"), MParameter(name: "new")],
            observed: false
        ) { args in
            let val = args[0]
            let old = args[1]
            let new = args[2]
            return MOperators.equals(val, old) ? new : val
        },

        MFunction(
            name: "Splitter.SplitTextByDelimiter",
            parameters: [MParameter(name: "delimiter"), MParameter(name: "quoteStyle", isOptional: true)],
            observed: true
        ) { args in
            let delimiter = try args.text(0, "Splitter.SplitTextByDelimiter")
            let quoteStyle = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("Splitter.SplitTextByDelimiter: quoteStyle phải là số", "Splitter.SplitTextByDelimiter: quoteStyle must be a number")) }
                return try MInt.from(n, "Splitter.SplitTextByDelimiter")
            } ?? 1

            let inner = MFunction(
                name: "Splitter.SplitTextByDelimiter_inner",
                parameters: [MParameter(name: "text")],
                observed: true
            ) { innerArgs in
                // Desktop 2.160 (probe Đợt 2): null → {}.
                if case .null = innerArgs[0] { return .list([]) }
                let text = try innerArgs.text(0, "Splitter")
                let parts: [String]
                if quoteStyle == 1 { // QuoteStyle.Csv
                    parts = splitCsv(input: text, delimiter: delimiter)
                } else {
                    parts = delimiter.isEmpty ? [text] : text.components(separatedBy: delimiter)
                }
                return .list(parts.map { .text($0) })
            }
            return .function(inner)
        },

        // Phase K3-05 (Desktop 2.160, probe Đợt 2): tách theo dấu phân cách trái nhất / phải nhất.
        MFunction(
            name: "Splitter.SplitTextByEachDelimiter",
            parameters: [
                MParameter(name: "delimiters"),
                MParameter(name: "quoteStyle", isOptional: true),
                MParameter(name: "startAtEnd", isOptional: true),
            ],
            observed: true
        ) { args in
            let delimList = try args.list(0, "Splitter.SplitTextByEachDelimiter")
            let delimiters = try delimList.map { item -> String in
                guard case .text(let s) = item else {
                    throw MError.expression(lt("Splitter.SplitTextByEachDelimiter: dấu phân cách phải là text", "Splitter.SplitTextByEachDelimiter: delimiters must be text"))
                }
                return s
            }
            let quoteStyle = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else {
                    throw MError.expression(lt("Splitter.SplitTextByEachDelimiter: quoteStyle phải là số", "Splitter.SplitTextByEachDelimiter: quoteStyle must be a number"))
                }
                return try MInt.from(n, "Splitter.SplitTextByEachDelimiter")
            } ?? 1
            let startAtEnd: Bool = {
                if case .logical(let b)? = args.optional(2) { return b }
                return false
            }()
            let inner = MFunction(
                name: "Splitter.SplitTextByEachDelimiter_inner",
                parameters: [MParameter(name: "text")],
                observed: true
            ) { innerArgs in
                if case .null = innerArgs[0] { return .list([]) }
                let text = try innerArgs.text(0, "Splitter.SplitTextByEachDelimiter")
                let parts = splitEachDelimiter(input: text, delimiters: delimiters, quoteStyle: quoteStyle, fromEnd: startAtEnd)
                return .list(parts.map { .text($0) })
            }
            return .function(inner)
        },

        // Wave 3C (T021): Splitter theo số ký tự lặp lại và theo danh sách vị trí
        MFunction(
            name: "Splitter.SplitTextByRepeatedLengths",
            parameters: [MParameter(name: "length")],
            observed: false
        ) { args in
            let length = try MInt.from(args.number(0, "Splitter.SplitTextByRepeatedLengths"), "Splitter.SplitTextByRepeatedLengths")
            guard length > 0 else { throw MError.expression(lt("Splitter.SplitTextByRepeatedLengths: length phải > 0", "Splitter.SplitTextByRepeatedLengths: length must be > 0")) }
            let inner = MFunction(
                name: "Splitter.SplitTextByRepeatedLengths_inner",
                parameters: [MParameter(name: "text")],
                observed: false
            ) { innerArgs in
                if case .null = innerArgs[0] { return .null }
                let text = try innerArgs.text(0, "Splitter.SplitTextByRepeatedLengths")
                if text.isEmpty { return .list([.text("")]) }
                let chars = Array(text)
                var parts: [MValue] = []
                var i = 0
                while i < chars.count {
                    let end = min(i + length, chars.count)
                    parts.append(.text(String(chars[i..<end])))
                    i = end
                }
                return .list(parts)
            }
            return .function(inner)
        },

        MFunction(
            name: "Splitter.SplitTextByPositions",
            parameters: [MParameter(name: "positions"), MParameter(name: "startAtEnd", isOptional: true)],
            observed: false
        ) { args in
            let posList = try args.list(0, "Splitter.SplitTextByPositions")
            let positions = try posList.map { v -> Int in
                guard let n = MOperators.number(v) else { throw MError.expression(lt("Splitter.SplitTextByPositions: vị trí phải là số", "Splitter.SplitTextByPositions: positions must be numbers")) }
                return try MInt.from(n, "Splitter.SplitTextByPositions")
            }.sorted()
            let inner = MFunction(
                name: "Splitter.SplitTextByPositions_inner",
                parameters: [MParameter(name: "text")],
                observed: false
            ) { innerArgs in
                if case .null = innerArgs[0] { return .null }
                let text = try innerArgs.text(0, "Splitter.SplitTextByPositions")
                let chars = Array(text)
                guard !positions.isEmpty else { return .list([.text(text)]) }
                var parts: [MValue] = []
                for idx in positions.indices {
                    let s = min(max(positions[idx], 0), chars.count)
                    let e = idx + 1 < positions.count ? min(max(positions[idx + 1], s), chars.count) : chars.count
                    parts.append(.text(String(chars[s..<e])))
                }
                return .list(parts)
            }
            return .function(inner)
        },

        MFunction(
            name: "Splitter.SplitTextByCharacterTransition",
            parameters: [MParameter(name: "before"), MParameter(name: "after")],
            observed: false
        ) { args in
            let before = try characterPredicate(args[0])
            let after = try characterPredicate(args[1])
            return .function(MFunction(
                name: "Splitter.SplitTextByCharacterTransition_inner",
                parameters: [MParameter(name: "text")],
                observed: false
            ) { args in
                if case .null = args[0] { return .null }
                let text = try args.text(0, "Splitter.SplitTextByCharacterTransition")
                guard !text.isEmpty else { return .list([.text("")]) }
                var segment = text.startIndex
                var previous = text.startIndex
                var parts: [MValue] = []
                for current in text.indices.dropFirst() {
                    if try before(String(text[previous])) && after(String(text[current])) {
                        parts.append(.text(String(text[segment..<current])))
                        segment = current
                    }
                    previous = current
                }
                parts.append(.text(String(text[segment...])))
                return .list(parts)
            })
        },

        // Phase K3-02 (Desktop 2.160, probe Đợt 2): null giữ vị trí (thành ""), lan truyền lỗi, hỗ trợ QuoteStyle.
        MFunction(
            name: "Combiner.CombineTextByDelimiter",
            parameters: [MParameter(name: "delimiter"), MParameter(name: "quoteStyle", isOptional: true)],
            observed: true
        ) { args in
            let delimiter = try args.text(0, "Combiner.CombineTextByDelimiter")
            let quoteStyle = try args.optional(1).map { v -> Int in
                guard let n = MOperators.number(v) else {
                    throw MError.expression(lt("Combiner.CombineTextByDelimiter: quoteStyle phải là số", "Combiner.CombineTextByDelimiter: quoteStyle must be a number"))
                }
                return try MInt.from(n, "Combiner.CombineTextByDelimiter")
            } ?? 1
            let inner = MFunction(
                name: "Combiner.CombineTextByDelimiter_inner",
                parameters: [MParameter(name: "list")],
                observed: true
            ) { innerArgs in
                let list = try innerArgs.list(0, "Combiner")
                var parts: [String] = []
                parts.reserveCapacity(list.count)
                for item in list {
                    switch item {
                    case .null:
                        parts.append("")
                    case .text(let s):
                        if quoteStyle == 1 && (s.contains("\"") || (!delimiter.isEmpty && s.contains(delimiter)) || s.contains("\n") || s.contains("\r")) {
                            parts.append("\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"")
                        } else {
                            parts.append(s)
                        }
                    case .error(let error):
                        throw error
                    default:
                        throw MError.expression(lt("Combiner: phần tử danh sách phải là text hoặc null, nhận \(item.kindName)", "Combiner: a list item must be text or null, got \(item.kindName)"))
                    }
                }
                return .text(parts.joined(separator: delimiter))
            }
            return .function(inner)
        }
    ]
}
