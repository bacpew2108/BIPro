// Phase P Hướng A (P1-03): Bộ trích bảng HTML `<table>` thuần Swift cho hàm M `Web.Page(Web.Contents(...))`.
import ColumnStore
import Foundation

public struct HTMLTable: Sendable, Equatable {
    public let caption: String?
    public let headers: [String]
    public let rows: [[String]]

    public init(caption: String?, headers: [String], rows: [[String]]) {
        self.caption = caption
        self.headers = headers
        self.rows = rows
    }
}

public enum HTMLTableParser {
    /// Trích mọi bảng `<table>...</table>` (không lồng phức tạp) từ tài liệu HTML UTF-8/ISO-8859-1.
    public static func parseTables(from data: Data) -> [HTMLTable] {
        let html = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? String(decoding: data, as: UTF8.self)
        let stripped = stripBlocks(html, tags: ["script", "style"])
        let tableBodies = extractTagBlocks(in: stripped, tag: "table")
        var result: [HTMLTable] = []
        for body in tableBodies {
            let caption = extractTagBlocks(in: body, tag: "caption").first.map { cleanText($0) }
            let rowBlocks = extractTagBlocks(in: body, tag: "tr")
            var headers: [String] = []
            var rows: [[String]] = []
            for rowHTML in rowBlocks {
                let thCells = extractCells(in: rowHTML, tag: "th")
                let tdCells = extractCells(in: rowHTML, tag: "td")
                if !thCells.isEmpty && tdCells.isEmpty && headers.isEmpty {
                    headers = thCells
                } else {
                    let combined = !tdCells.isEmpty ? tdCells : thCells
                    if !combined.isEmpty {
                        rows.append(combined)
                    }
                }
            }
            if headers.isEmpty && !rows.isEmpty {
                let colCount = rows.map(\.count).max() ?? 0
                headers = (1...max(1, colCount)).map { "Column\($0)" }
            }
            if !headers.isEmpty || !rows.isEmpty {
                result.append(HTMLTable(caption: caption, headers: headers, rows: rows))
            }
        }
        return result
    }

    public static func toTableData(_ table: HTMLTable) throws -> TableData {
        let colCount = max(table.headers.count, table.rows.map(\.count).max() ?? 0)
        guard colCount > 0 else {
            return try TableData(columns: [TableColumn(name: "Column1", data: ColumnBuilder.strings([]))])
        }
        var names: [String] = []
        var used = Set<String>()
        for c in 0..<colCount {
            let base = (c < table.headers.count && !table.headers[c].isEmpty) ? table.headers[c] : "Column\(c + 1)"
            var unique = base
            var suffix = 2
            while !used.insert(unique).inserted {
                unique = "\(base)_\(suffix)"
                suffix += 1
            }
            names.append(unique)
        }
        var columns: [TableColumn] = []
        for c in 0..<colCount {
            let values: [String?] = table.rows.map { r in
                guard c < r.count else { return nil }
                return r[c].isEmpty ? nil : r[c]
            }
            columns.append(TableColumn(name: names[c], data: ColumnBuilder.strings(values)))
        }
        return try TableData(columns: columns)
    }

    private static func stripBlocks(_ html: String, tags: [String]) -> String {
        var out = html
        for tag in tags {
            let pattern = "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>"
            if let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                out = re.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "")
            }
        }
        return out
    }

    private static func extractTagBlocks(in html: String, tag: String) -> [String] {
        let pattern = "<\(tag)\\b[^>]*>([\\s\\S]*?)</\(tag)>"
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return re.matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap { m in
            guard let r = Range(m.range(at: 1), in: html) else { return nil }
            return String(html[r])
        }
    }

    private static func extractCells(in rowHTML: String, tag: String) -> [String] {
        let pattern = "<\(tag)\\b([^>]*)>([\\s\\S]*?)</\(tag)>"
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        var cells: [String] = []
        for m in re.matches(in: rowHTML, range: NSRange(rowHTML.startIndex..., in: rowHTML)) {
            guard let attrR = Range(m.range(at: 1), in: rowHTML),
                  let bodyR = Range(m.range(at: 2), in: rowHTML) else { continue }
            let attrs = String(rowHTML[attrR])
            let text = cleanText(String(rowHTML[bodyR]))
            let span = extractColspan(attrs)
            cells.append(text)
            if span > 1 {
                for _ in 1..<min(span, 32) { cells.append("") }
            }
        }
        return cells
    }

    private static func extractColspan(_ attrs: String) -> Int {
        let pattern = #"colspan\s*=\s*["']?(\d+)["']?"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: attrs, range: NSRange(attrs.startIndex..., in: attrs)),
              let r = Range(m.range(at: 1), in: attrs) else { return 1 }
        return max(1, Int(attrs[r]) ?? 1)
    }

    public static func cleanText(_ raw: String) -> String {
        var s = raw
        if let re = try? NSRegularExpression(pattern: "<[^>]+>") {
            s = re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        }
        s = decodeEntities(s)
        let components = s.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        return components.joined(separator: " ")
    }

    private static func decodeEntities(_ s: String) -> String {
        var out = s
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
        // Numeric entities &#123; và &#x1F;
        if let re = try? NSRegularExpression(pattern: #"&#(x[0-9A-Fa-f]+|\d+);"#) {
            let matches = re.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed()
            for m in matches {
                guard let fullR = Range(m.range(at: 0), in: out),
                      let numR = Range(m.range(at: 1), in: out) else { continue }
                let token = String(out[numR])
                let code: UInt32? = token.hasPrefix("x") || token.hasPrefix("X")
                    ? UInt32(token.dropFirst(), radix: 16)
                    : UInt32(token, radix: 10)
                if let code, let scalar = UnicodeScalar(code) {
                    out.replaceSubrange(fullR, with: String(scalar))
                }
            }
        }
        return out
    }
}
