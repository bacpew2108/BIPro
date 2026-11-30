// Phase K7-01: Token hóa M cho tô màu cú pháp và danh mục gợi ý tự hoàn tất
// (REA `IntellisenseLanguageHelpers`, `ev_5a630a82dfa75aa8`).
// Bất biến: mọi ký tự UTF-16 trong `source` đều được phủ kín không mất ký tự, không sập khi đang gõ dở chuỗi/chú thích.

import Foundation

public enum MSyntaxTokenKind: Sendable, Equatable {
    case identifier, quotedIdentifier, keyword, number, text, symbol, comment, whitespace, invalid
}

public struct MSyntaxToken: Sendable, Equatable {
    public let kind: MSyntaxTokenKind
    public let utf16Range: Range<Int>

    public init(kind: MSyntaxTokenKind, utf16Range: Range<Int>) {
        self.kind = kind
        self.utf16Range = utf16Range
    }
}

public enum MCompletionKind: Sendable, Equatable {
    case function, parameter, step, column
}

public struct MCompletionItem: Sendable, Equatable, Identifiable {
    public var id: String { "\(kind)-\(label)-\(insertText)" }
    public let label: String
    public let insertText: String
    public let detail: String?
    public let kind: MCompletionKind

    public init(label: String, insertText: String, detail: String? = nil, kind: MCompletionKind) {
        self.label = label
        self.insertText = insertText
        self.detail = detail
        self.kind = kind
    }
}

public enum MSyntaxHighlighter {
    private static let keywords: Set<String> = [
        "and", "as", "each", "else", "error", "false", "if", "in", "is", "let", "meta",
        "not", "null", "optional", "or", "otherwise", "section", "shared", "then", "true", "try", "type",
    ]

    private static let hashKeywords: Set<String> = [
        "#binary", "#date", "#datetime", "#datetimezone", "#duration",
        "#infinity", "#nan", "#sections", "#shared", "#table", "#time",
    ]

    /// Quét toàn bộ chuỗi `source` thành danh sách token UTF-16 liên tiếp phủ kín `0..<source.utf16.count`.
    public static func tokens(in source: String) -> [MSyntaxToken] {
        let units = Array(source.utf16)
        let count = units.count
        guard count > 0 else { return [] }

        var result: [MSyntaxToken] = []
        result.reserveCapacity(count / 3 + 4)
        var i = 0

        func isSpace(_ u: UInt16) -> Bool {
            u == 0x20 || u == 0x09 || u == 0x0A || u == 0x0D || u == 0x0B || u == 0x0C || u == 0xA0
        }
        func isDigit(_ u: UInt16) -> Bool { u >= 0x30 && u <= 0x39 }
        func isHexDigit(_ u: UInt16) -> Bool {
            isDigit(u) || (u >= 0x41 && u <= 0x46) || (u >= 0x61 && u <= 0x66)
        }
        func isIdentStart(_ u: UInt16) -> Bool {
            (u >= 0x41 && u <= 0x5A) || (u >= 0x61 && u <= 0x7A) || u == 0x5F || u >= 0x80
        }
        func isIdentContinue(_ u: UInt16) -> Bool {
            isIdentStart(u) || isDigit(u)
        }
        func isSymbol(_ u: UInt16) -> Bool {
            switch u {
            case 0x28, 0x29, 0x5B, 0x5D, 0x7B, 0x7D, // ( ) [ ] { }
                 0x2C, 0x3B, 0x3A, 0x2E, 0x3F, 0x40, // , ; : . ? @
                 0x2B, 0x2D, 0x2A, 0x2F, 0x3D, 0x3C, 0x3E, 0x26, 0x21: // + - * / = < > & !
                return true
            default:
                return false
            }
        }

        while i < count {
            let start = i
            let u = units[i]

            // 1. Khoảng trắng
            if isSpace(u) {
                i += 1
                while i < count && isSpace(units[i]) { i += 1 }
                result.append(MSyntaxToken(kind: .whitespace, utf16Range: start..<i))
                continue
            }

            // 2. Chú thích dòng `// ...`
            if u == 0x2F && i + 1 < count && units[i + 1] == 0x2F {
                i += 2
                while i < count && units[i] != 0x0A && units[i] != 0x0D { i += 1 }
                result.append(MSyntaxToken(kind: .comment, utf16Range: start..<i))
                continue
            }

            // 3. Chú thích khối `/* ... */` (an toàn cả khi chưa đóng)
            if u == 0x2F && i + 1 < count && units[i + 1] == 0x2A {
                i += 2
                while i < count {
                    if units[i] == 0x2A && i + 1 < count && units[i + 1] == 0x2F {
                        i += 2
                        break
                    }
                    i += 1
                }
                result.append(MSyntaxToken(kind: .comment, utf16Range: start..<i))
                continue
            }

            // 4. Chuỗi văn bản `"..."` với escape `""` (an toàn khi chưa đóng)
            if u == 0x22 {
                i += 1
                while i < count {
                    if units[i] == 0x22 {
                        i += 1
                        if i < count && units[i] == 0x22 {
                            i += 1 // escape ""
                            continue
                        }
                        break
                    }
                    i += 1
                }
                result.append(MSyntaxToken(kind: .text, utf16Range: start..<i))
                continue
            }

            // 5. Định danh trích dẫn `#"..."` hoặc từ khoá `#date`, `#table`, …
            if u == 0x23 {
                if i + 1 < count && units[i + 1] == 0x22 {
                    i += 2
                    while i < count {
                        if units[i] == 0x22 {
                            i += 1
                            if i < count && units[i] == 0x22 {
                                i += 1
                                continue
                            }
                            break
                        }
                        i += 1
                    }
                    result.append(MSyntaxToken(kind: .quotedIdentifier, utf16Range: start..<i))
                    continue
                }
                var j = i + 1
                while j < count && isIdentContinue(units[j]) { j += 1 }
                if j > i + 1 {
                    let word = String(decoding: units[start..<j], as: UTF16.self)
                    let kind: MSyntaxTokenKind = hashKeywords.contains(word) ? .keyword : .identifier
                    i = j
                    result.append(MSyntaxToken(kind: kind, utf16Range: start..<i))
                    continue
                }
                i += 1
                result.append(MSyntaxToken(kind: .symbol, utf16Range: start..<i))
                continue
            }

            // 6. Số (thập phân, khoa học, thập lục phân 0x...)
            if isDigit(u) || (u == 0x2E && i + 1 < count && isDigit(units[i + 1])) {
                if u == 0x30 && i + 1 < count && (units[i + 1] == 0x78 || units[i + 1] == 0x58) {
                    i += 2
                    while i < count && isHexDigit(units[i]) { i += 1 }
                } else {
                    while i < count && isDigit(units[i]) { i += 1 }
                    if i < count && units[i] == 0x2E && i + 1 < count && isDigit(units[i + 1]) {
                        i += 1
                        while i < count && isDigit(units[i]) { i += 1 }
                    }
                    if i < count && (units[i] == 0x65 || units[i] == 0x45) {
                        var expIdx = i + 1
                        if expIdx < count && (units[expIdx] == 0x2B || units[expIdx] == 0x2D) { expIdx += 1 }
                        if expIdx < count && isDigit(units[expIdx]) {
                            i = expIdx + 1
                            while i < count && isDigit(units[i]) { i += 1 }
                        }
                    }
                }
                result.append(MSyntaxToken(kind: .number, utf16Range: start..<i))
                continue
            }

            // 7. Định danh hoặc từ khoá (hỗ trợ tên thư viện dạng `Table.AddColumn`)
            if isIdentStart(u) {
                i += 1
                while i < count && isIdentContinue(units[i]) { i += 1 }
                let firstWord = String(decoding: units[start..<i], as: UTF16.self)
                if keywords.contains(firstWord) {
                    result.append(MSyntaxToken(kind: .keyword, utf16Range: start..<i))
                    continue
                }
                // Mở rộng chuỗi dấu chấm (ví dụ `Table.AddColumn`, `Int64.Type`) miễn không phải `..`
                while i + 1 < count && units[i] == 0x2E && isIdentStart(units[i + 1]) {
                    i += 1
                    while i < count && isIdentContinue(units[i]) { i += 1 }
                }
                result.append(MSyntaxToken(kind: .identifier, utf16Range: start..<i))
                continue
            }

            // 8. Ký hiệu / toán tử
            if isSymbol(u) {
                // Gom toán tử 2–3 ký tự: `=>`, `<>`, `<=`, `>=`, `...`, `..`, `??`
                if u == 0x2E && i + 2 < count && units[i + 1] == 0x2E && units[i + 2] == 0x2E {
                    i += 3
                } else if i + 1 < count && (
                    (u == 0x3D && units[i + 1] == 0x3E) ||
                    (u == 0x3C && (units[i + 1] == 0x3E || units[i + 1] == 0x3D)) ||
                    (u == 0x3E && units[i + 1] == 0x3D) ||
                    (u == 0x2E && units[i + 1] == 0x2E) ||
                    (u == 0x3F && units[i + 1] == 0x3F)
                ) {
                    i += 2
                } else {
                    i += 1
                }
                result.append(MSyntaxToken(kind: .symbol, utf16Range: start..<i))
                continue
            }

            // 9. Ký tự không hợp lệ
            i += 1
            result.append(MSyntaxToken(kind: .invalid, utf16Range: start..<i))
        }

        return result
    }
}
