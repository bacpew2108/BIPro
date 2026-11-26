import AppKit
import Vision
import XCTest

extension BIProTestCase {
    /// Chữ của tooltip (nhãn `help`) của một phần tử, hoặc `nil` nếu tooltip không hiện.
    ///
    /// - XCUITest chỉ cho thấy tooltip là phần tử `HelpTag` có khung, **không có `label`/`value`/`title`** (đã đo
    ///   2026-11-24, `research.md` R14), nên chữ được nhận dạng từ ảnh chụp tooltip bằng Vision (framework của Apple).
    /// - Tooltip của macOS cần vài sự kiện di chuột *bên trong* phần tử và một khoảng chờ; vì vậy rời khỏi phần tử
    ///   trước, rồi vào hai điểm khác nhau trong phần tử.
    /// - Kết quả là chữ nhận dạng được: so khớp bằng `TooltipText.matches`, không so bằng `==`.
    func tooltip(of element: XCUIElement, timeout: TimeInterval = Timeouts.dialog) -> String? {
        // Tooltip của macOS đôi lúc không hiện ở lần rê đầu (khoảng 1/30 ô): thử lại một lần.
        if let text = tooltipOnce(of: element, timeout: timeout), !text.isEmpty { return text }
        return tooltipOnce(of: element, timeout: timeout)
    }

    private func tooltipOnce(of element: XCUIElement, timeout: TimeInterval) -> String? {
        let window = app.windows.firstMatch
        // Rời hẳn khỏi cửa sổ để macOS reset trạng thái tooltip (rời sang một phần tử khác trong cửa sổ thì tooltip thứ hai
        // không hiện: đã đo 2026-11-24).
        window.coordinate(withNormalizedOffset: CGVector(dx: -0.15, dy: 0.5)).hover()
        _ = app.helpTags.firstMatch.waitUntilGone(Timeouts.quick)
        // macOS cần khoảng 1 s ngoài cửa sổ mới đặt lại tooltip (trước đây `waitUntilGone` vô tình chờ đủ 1 s; khi nó trả về ngay,
        // tooltip kế tiếp đôi lúc không hiện: đo 2026-11-26 ở --audit).
        _ = waitFor(1) { false }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).hover()
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).hover()
        let tip = app.helpTags.firstMatch
        guard tip.waitUntilExists(timeout) else { return nil }
        // Tooltip vừa xuất hiện còn đang hiện dần: ảnh chụp ngay có thể trống. Chụp lại tới khi đọc được chữ (tối đa 2 s).
        var text = ""
        _ = waitFor(Timeouts.quick) {
            guard tip.exists else { return false }
            text = TooltipText.recognize(tip.screenshot().image)
            return !text.isEmpty
        }
        return text
    }
}

enum TooltipText {
    /// Nhận dạng chữ trong ảnh tooltip.
    static func recognize(_ image: NSImage) -> String {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    /// So khớp mờ: bỏ khoảng trắng, dấu câu và phân biệt hoa/thường, vì chữ nhận dạng có thể lệch ký tự nhỏ.
    static func matches(_ recognized: String, _ phrase: String) -> Bool {
        // Nhận dạng chữ hay lẫn `I`/`l`/`1` ("BI" → "Bl") và `O`/`0`: gộp các nhóm này khi so.
        func norm(_ s: String) -> String {
            String(s.lowercased().filter { $0.isLetter || $0.isNumber }.map { "l1|".contains($0) ? "i" : ($0 == "0" ? "o" : $0) })
        }
        return norm(recognized).contains(norm(phrase))
    }

    /// Như `matches`, nhưng bỏ qua phím tắt `⌘X`/`⇧⌘X` trong câu chờ: nhận dạng chữ đọc ký hiệu ⌘ thành chữ cái
    /// ("Use ⌘C inside" ra "Use HC inside"). Các đoạn chữ hai bên phím tắt phải có đủ, theo đúng thứ tự.
    static func matchesIgnoringShortcuts(_ recognized: String, _ phrase: String) -> Bool {
        let pieces = phrase.replacingOccurrences(of: #"[⇧⌥⌃]*⌘\S"#, with: "\u{0}", options: .regularExpression)
            .split(separator: "\u{0}").map(String.init).filter { $0.contains { $0.isLetter || $0.isNumber } }   // ")" còn lại sau "(⌘K)": chuẩn hoá ra rỗng
        guard phrase.contains("⌘"), !pieces.isEmpty else { return matches(recognized, phrase) }
        return pieces.allSatisfy { matches(recognized, $0) }
    }
}
