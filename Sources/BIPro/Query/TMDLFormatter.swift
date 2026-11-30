import Foundation

/// Bộ định dạng mã TMDL thuần Swift (Đợt 1 — L1-06):
/// - Chuẩn hoá xuống dòng về LF (`\n`).
/// - Chuyển thụt lề khoảng trắng đầu dòng sang tab (`\t`, 4 hoặc 2 khoảng trắng → 1 tab) theo quy ước TMDL.
/// - Xoá khoảng trắng thừa cuối dòng.
/// - Giữ nguyên nguyên văn các khối biểu thức nhiều dòng trong dấu ```` ``` ```` (DAX/M).
/// - Gộp nhiều dòng trống liên tiếp thành tối đa 1 dòng trống.
enum TMDLFormatter {
    static func format(_ input: String) -> String {
        guard !input.isEmpty else { return "" }
        let normalized = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized.components(separatedBy: "\n")
        var output: [String] = []
        var inCodeFence = false
        var consecutiveBlanks = 0

        for line in rawLines {
            let trimmedRight = trimTrailingWhitespace(line)
            let stripped = trimmedRight.trimmingCharacters(in: .whitespaces)

            if stripped.hasPrefix("```") {
                output.append(normalizeLeadingIndent(trimmedRight))
                inCodeFence.toggle()
                consecutiveBlanks = 0
                continue
            }

            if inCodeFence {
                output.append(trimmedRight)
                consecutiveBlanks = 0
                continue
            }

            if stripped.isEmpty {
                consecutiveBlanks += 1
                if consecutiveBlanks <= 1 && !output.isEmpty {
                    output.append("")
                }
                continue
            }

            consecutiveBlanks = 0
            output.append(normalizeLeadingIndent(trimmedRight))
        }

        while output.last == "" {
            output.removeLast()
        }
        return output.isEmpty ? "" : output.joined(separator: "\n") + "\n"
    }

    private static func trimTrailingWhitespace(_ line: String) -> String {
        var end = line.endIndex
        while end > line.startIndex {
            let prev = line.index(before: end)
            let ch = line[prev]
            if ch == " " || ch == "\t" {
                end = prev
            } else {
                break
            }
        }
        return String(line[..<end])
    }

    private static func normalizeLeadingIndent(_ line: String) -> String {
        var idx = line.startIndex
        var tabs = 0
        var spaces = 0
        while idx < line.endIndex {
            let ch = line[idx]
            if ch == "\t" {
                tabs += 1
                idx = line.index(after: idx)
            } else if ch == " " {
                spaces += 1
                idx = line.index(after: idx)
            } else {
                break
            }
        }
        if spaces > 0 {
            let unit = spaces >= 4 ? 4 : 2
            tabs += max(1, (spaces + unit - 1) / unit)
        }
        let body = line[idx...]
        return String(repeating: "\t", count: tabs) + body
    }
}
