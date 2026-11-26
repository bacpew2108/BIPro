import Foundation
import Testing

/// Phase J (T043, SC-005, FR-010): mọi phần tử tự vẽ bấm được đều có hover. Quét mã nguồn app: chỗ dùng kiểu nút trơn, menu không
/// viền hay `onTapGesture` phải dùng `BIPlainButtonStyle` (`.biPlain`) hoặc `biHover` trong cùng biểu thức (cửa sổ 6 dòng), hoặc
/// ghi `// biHover-exempt: <lý do>` trên dòng đó. Điều khiển chuẩn macOS (nút bordered, Toggle, Picker) giữ giao diện hệ thống.
@Suite("PhaseJ — Mọi chỗ bấm được có hover")
struct HoverCoverageTests {
    private static let patterns = [".buttonStyle(.plain)", ".buttonStyle(.borderless)", ".buttonStyle(PlainButtonStyle())",
                                   ".menuStyle(.borderlessButton)", ".onTapGesture"]

    private static var sources: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/BIPro", isDirectory: true)
    }

    @Test("Không còn chỗ bấm được thiếu hover")
    func everyClickableHasHover() throws {
        let files = try #require(FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil))
        var missing: [String] = [], total = 0
        for case let url as URL in files where url.pathExtension == "swift" && url.lastPathComponent != "Hover.swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                guard !code.hasPrefix("//"), Self.patterns.contains(where: { code.contains($0) }) else { continue }
                total += 1
                if line.contains("biHover-exempt:") { continue }
                let window = lines[max(0, index - 3)...min(lines.count - 1, index + 3)].joined(separator: "\n")
                if window.contains("biHover(") || window.contains(".biPlain") || window.contains("BIPlainButtonStyle") { continue }
                missing.append("\(url.lastPathComponent):\(index + 1)  \(code)")
            }
        }
        #expect(total > 0, "không quét được mã nguồn")
        #expect(missing.isEmpty, "Thiếu hover (\(missing.count)/\(total)):\n\(missing.joined(separator: "\n"))")
    }
}
