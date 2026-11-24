import Foundation
import Testing
@testable import BIPro

/// Phase I (T015): mã định danh trong `AXID` khớp bảng ở `contracts/accessibility-identifiers.md`, và bản sao phía UI test
/// (`UITests/BIProUITests/Support/IDs.swift`) có cùng tập mã với `AccessibilityID.swift`.
@Suite("PhaseI — Hợp đồng mã định danh")
struct AXIDContractTests {
    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Các mẫu mã trong bảng hợp đồng, chuyển thành regex.
    private static func contractPatterns() throws -> [NSRegularExpression] {
        let path = repoRoot.appendingPathComponent("specs/017-i-ui-test-xcode/contracts/accessibility-identifiers.md")
        let text = try String(contentsOf: path, encoding: .utf8)
        var patterns: [NSRegularExpression] = []
        for line in text.split(separator: "\n") where line.hasPrefix("| `bipro.") {
            // Cột đầu: tới dấu `|` không đứng sau `\`.
            var cell = ""
            var prev: Character = " "
            for ch in line.dropFirst(2) {
                if ch == "|" && prev != "\\" { break }
                cell.append(ch); prev = ch
            }
            var lastFull = ""
            for token in backticked(cell) {
                var code = token.replacingOccurrences(of: "\\|", with: "|")
                if code.hasPrefix("."), let dot = lastFull.lastIndex(of: ".") {
                    code = String(lastFull[..<dot]) + code      // `.undo` kế thừa tiền tố của mã trước
                } else {
                    lastFull = code
                }
                patterns.append(try NSRegularExpression(pattern: "^" + regex(for: code) + "$"))
            }
        }
        return patterns
    }

    private static func backticked(_ s: String) -> [String] {
        var out: [String] = [], cur = "", inside = false
        for ch in s {
            if ch == "`" { if inside { out.append(cur); cur = "" }; inside.toggle() } else if inside { cur.append(ch) }
        }
        return out
    }

    /// `<a|b|c>` → `(?:a|b|c)`; `<tên>` → `.+`; còn lại thoát ký tự đặc biệt.
    private static func regex(for code: String) -> String {
        var out = "", i = code.startIndex
        while i < code.endIndex {
            if code[i] == "<", let end = code[i...].firstIndex(of: ">") {
                let inner = String(code[code.index(after: i)..<end])
                out += inner.contains("|") ? "(?:" + inner.split(separator: "|").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "|") + ")" : ".+"
                i = code.index(after: end)
            } else {
                out += NSRegularExpression.escapedPattern(for: String(code[i])); i = code.index(after: i)
            }
        }
        return out
    }

    @Test("Mọi mã trong AXID.examples khớp một dòng của bảng hợp đồng")
    func examplesMatchContract() throws {
        let patterns = try Self.contractPatterns()
        #expect(patterns.count > 30)
        for id in AXID.examples {
            let range = NSRange(id.startIndex..., in: id)
            #expect(patterns.contains { $0.firstMatch(in: id, range: range) != nil }, "Mã `\(id)` không có trong contracts/accessibility-identifiers.md")
        }
    }

    @Test("Mã không trùng nhau và đều bắt đầu bằng bipro.")
    func examplesAreUniqueAndPrefixed() {
        #expect(Set(AXID.examples).count == AXID.examples.count)
        #expect(AXID.examples.allSatisfy { $0.hasPrefix("bipro.") && !$0.contains(" ") })
    }

    @Test("IDs.swift (UI test) và AccessibilityID.swift có cùng tập mã")
    func uiTestCopyMatchesApp() throws {
        func literals(_ rel: String) throws -> Set<String> {
            let text = try String(contentsOf: Self.repoRoot.appendingPathComponent(rel), encoding: .utf8)
            let re = try NSRegularExpression(pattern: "\"(bipro\\.[^\"]*)\"")
            return Set(re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
                Range($0.range(at: 1), in: text).map { String(text[$0]) }
            })
        }
        let app = try literals("Sources/BIPro/DesignSystem/AccessibilityID.swift")
        let ui = try literals("UITests/BIProUITests/Support/IDs.swift")
        #expect(app == ui, "Khác nhau: \(app.symmetricDifference(ui).sorted())")
    }
}
