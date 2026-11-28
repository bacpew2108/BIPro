import AppKit
import SwiftUI

/// Bắt cú nhấn chuột trái lên tiêu đề cột (U-3). Tiêu đề kéo được để đổi thứ tự cột, nên `onTapGesture` trên nó chỉ chạy vài
/// trăm mili giây sau cú bấm: Shift đã nhả và phím bấm ngay sau (⌘C, Delete) đã đi qua. View này chỉ nghe, không chặn: kéo,
/// bấm đúp và menu chuột phải vẫn tới SwiftUI.
struct ColumnHeaderPress: NSViewRepresentable {
    let column: String
    /// Tắt khi có hộp đang phủ lên lưới hoặc khi đang đổi tên cột này.
    var isEnabled: Bool
    let onPress: @MainActor (NSEvent.ModifierFlags) -> Void

    func makeNSView(context: Context) -> ColumnHeaderPressView { ColumnHeaderPressView() }

    func updateNSView(_ view: ColumnHeaderPressView, context: Context) {
        view.identifier = NSUserInterfaceItemIdentifier("pq-header-\(column)")
        view.isEnabled = isEnabled
        view.onPress = onPress
    }

    static func dismantleNSView(_ view: ColumnHeaderPressView, coordinator: ()) {
        view.stop()
    }
}

final class ColumnHeaderPressView: NSView {
    var isEnabled = true
    var onPress: (@MainActor (NSEvent.ModifierFlags) -> Void)?
    private nonisolated(unsafe) var monitor: Any?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }

    private func handle(_ event: NSEvent) {
        // Control + bấm là mở menu chuột phải. `bounds` giới hạn trong tiêu đề này (`visibleRect` của view không cắt viền có thể
        // rộng hơn nó); `visibleRect` loại phần đã cuộn khuất.
        let point = convert(event.locationInWindow, from: nil)
        guard isEnabled, event.window === window, !event.modifierFlags.contains(.control),
              bounds.contains(point), visibleRect.contains(point) else { return }
        let modifiers = event.modifierFlags
        // Chạy sau mọi bộ nghe của cùng cú nhấn: bộ nghe của cửa sổ bỏ tiêu điểm cột trước, rồi tiêu đề đặt lại.
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.onPress?(modifiers) }
        }
    }
}
