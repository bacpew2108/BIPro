import AppKit

/// Tiêu điểm ô nhập của cửa sổ Power Query (U-1). Khi sheet hiện, AppKit tự đưa bàn phím vào ô công thức, nên Delete, ⌘C, ⌘Z
/// không tới được editor. Ô nhập chỉ giữ bàn phím sau khi người dùng đã bấm chuột hoặc gõ phím trong cửa sổ.
@MainActor
public final class QueryEditorTextFocus {
    public nonisolated init() {}

    weak var window: NSWindow? {
        didSet {
            guard window !== oldValue else { return }
            observation = userHasInteracted ? nil : window?.observe(\.firstResponder, options: [.initial]) { [weak self] _, _ in
                // Chờ AppKit đổi tiêu điểm xong mới trả lại.
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.releaseAutomaticFocus() } }
            }
        }
    }
    private var userHasInteracted = false
    private var observation: NSKeyValueObservation?

    func userDidInteract() {
        userHasInteracted = true
        observation = nil
    }

    /// Trả bàn phím cho editor khi người dùng sang lưới, khung bên hay Ribbon. Chữ đang gõ được ghi ngay, như nhấn Return: nếu
    /// chỉ nhả bàn phím, `onCommit` của ô chữ chạy sau, lúc bước hay truy vấn đang chọn có thể đã đổi. Cú bấm nằm trong chính
    /// ô đang gõ thì ô giữ bàn phím.
    func endEditing(clickedAt point: NSPoint? = nil) {
        guard let window, let text = window.firstResponder as? NSText else { return }
        if let point = point ?? Self.currentClick(in: window), text.visibleRect.contains(text.convert(point, from: nil)) { return }
        // Ô nhiều dòng thì Return chỉ xuống dòng.
        if (text as? NSTextView)?.isFieldEditor == true { text.doCommand(by: #selector(NSResponder.insertNewline(_:))) }
        window.makeFirstResponder(nil)
    }

    private func releaseAutomaticFocus() {
        guard !userHasInteracted, window?.firstResponder is NSText else { return }
        window?.makeFirstResponder(nil)
    }

    private static func currentClick(in window: NSWindow) -> NSPoint? {
        guard let event = NSApp.currentEvent, event.window === window else { return nil }
        switch event.type {
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp: return event.locationInWindow
        default: return nil
        }
    }
}
