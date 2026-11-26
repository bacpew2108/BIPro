import AppKit
import SwiftUI

/// Vùng đổi cỡ nới thêm phía trong viền cửa sổ chính (Phase J, FR-017; người dùng chọn 2026-11-26). macOS tự bắt chuột chỉ trong
/// dải khoảng ±3 pt quanh viền (research R8) nên khó trúng. Toạ độ AppKit: gốc ở góc dưới trái.
enum WindowEdgeZone: CaseIterable {
    case top, bottom, left, right, topLeft, topRight, bottomLeft, bottomRight

    /// Bề dày dải bắt chuột tính từ viền vào trong.
    static let band: CGFloat = 6
    /// Chiều dài mỗi cạnh của vùng góc (hình chữ L dày `band`).
    static let corner: CGFloat = 14

    static func zone(at point: CGPoint, in size: CGSize) -> WindowEdgeZone? {
        let fromLeft = point.x, fromRight = size.width - point.x
        let fromBottom = point.y, fromTop = size.height - point.y
        let nearest = min(fromLeft, fromRight, fromBottom, fromTop)
        guard nearest >= 0, nearest < band else { return nil }
        let left = fromLeft < corner, right = fromRight < corner
        let bottom = fromBottom < corner, top = fromTop < corner
        if top && left { return .topLeft }
        if top && right { return .topRight }
        if bottom && left { return .bottomLeft }
        if bottom && right { return .bottomRight }
        if fromLeft < band { return .left }
        if fromRight < band { return .right }
        return fromBottom < band ? .bottom : .top
    }

    private var movesLeft: Bool { self == .left || self == .topLeft || self == .bottomLeft }
    private var movesRight: Bool { self == .right || self == .topRight || self == .bottomRight }
    private var movesTop: Bool { self == .top || self == .topLeft || self == .topRight }
    private var movesBottom: Bool { self == .bottom || self == .bottomLeft || self == .bottomRight }

    /// Khung mới khi chuột đã đi `delta` kể từ lúc bấm: viền đối diện đứng yên, cỡ kẹp trong `minSize`…`maxSize`.
    func frame(from start: CGRect, delta: CGSize, minSize: CGSize, maxSize: CGSize) -> CGRect {
        var result = start
        if movesLeft || movesRight {
            let wanted = start.width + (movesLeft ? -delta.width : delta.width)
            result.size.width = min(max(wanted, minSize.width), maxSize.width)
            if movesLeft { result.origin.x = start.maxX - result.width }
        }
        if movesTop || movesBottom {
            let wanted = start.height + (movesBottom ? -delta.height : delta.height)
            result.size.height = min(max(wanted, minSize.height), maxSize.height)
            if movesBottom { result.origin.y = start.maxY - result.height }
        }
        return result
    }

    /// Các hình chữ nhật con trỏ của vùng này trong cửa sổ cỡ `size`.
    func rects(in size: CGSize) -> [CGRect] {
        let band = Self.band, corner = Self.corner
        let width = size.width, height = size.height
        let midWidth = max(0, width - 2 * corner), midHeight = max(0, height - 2 * corner)
        /// Góc: một đoạn ngang dài `corner` và phần còn lại của đoạn dọc.
        func elbow(x: CGFloat, atRight: Bool, atTop: Bool) -> [CGRect] {
            [CGRect(x: atRight ? width - corner : 0, y: atTop ? height - band : 0, width: corner, height: band),
             CGRect(x: x, y: atTop ? height - corner : band, width: band, height: corner - band)]
        }
        switch self {
        case .left: return [CGRect(x: 0, y: corner, width: band, height: midHeight)]
        case .right: return [CGRect(x: width - band, y: corner, width: band, height: midHeight)]
        case .bottom: return [CGRect(x: corner, y: 0, width: midWidth, height: band)]
        case .top: return [CGRect(x: corner, y: height - band, width: midWidth, height: band)]
        case .topLeft: return elbow(x: 0, atRight: false, atTop: true)
        case .topRight: return elbow(x: width - band, atRight: true, atTop: true)
        case .bottomLeft: return elbow(x: 0, atRight: false, atTop: false)
        case .bottomRight: return elbow(x: width - band, atRight: true, atTop: false)
        }
    }

    var cursor: NSCursor {
        let position: NSCursor.FrameResizePosition = switch self {
        case .top: .top
        case .bottom: .bottom
        case .left: .left
        case .right: .right
        case .topLeft: .topLeft
        case .topRight: .topRight
        case .bottomLeft: .bottomLeft
        case .bottomRight: .bottomRight
        }
        return NSCursor.frameResize(position: position, directions: .all)
    }
}

/// Lớp trong suốt phủ cửa sổ: chỉ nhận chuột ở dải viền, mọi chỗ khác đi thẳng tới nội dung bên dưới.
final class WindowEdgeResizeView: NSView {
    private var drag: (zone: WindowEdgeZone, mouse: NSPoint, frame: NSRect)?

    static func install(on window: NSWindow) {
        // Gắn vào khung cửa sổ (trên cả thanh tiêu đề), không vào nội dung: SwiftUI thêm view vào nội dung sau đó sẽ che mất.
        guard let frameView = window.contentView?.superview,
              !frameView.subviews.contains(where: { $0 is WindowEdgeResizeView }) else { return }
        let view = WindowEdgeResizeView(frame: frameView.bounds)
        view.autoresizingMask = [.width, .height]
        frameView.addSubview(view)
    }

    /// Toàn màn hình, cửa sổ cố định cỡ hay đang có sheet thì không đổi cỡ.
    static func isActive(styleMask: NSWindow.StyleMask, hasSheet: Bool) -> Bool {
        styleMask.contains(.resizable) && !styleMask.contains(.fullScreen) && !hasSheet
    }

    private var isActive: Bool {
        guard let window else { return false }
        return Self.isActive(styleMask: window.styleMask, hasSheet: window.attachedSheet != nil)
    }

    private func zone(at local: NSPoint) -> WindowEdgeZone? {
        isActive ? WindowEdgeZone.zone(at: local, in: bounds.size) : nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        zone(at: convert(point, from: superview)) == nil ? nil : self
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        guard isActive else { return }
        for zone in WindowEdgeZone.allCases {
            for rect in zone.rects(in: bounds.size) { addCursorRect(rect, cursor: zone.cursor) }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let window, let zone = zone(at: convert(event.locationInWindow, from: nil)) else { return }
        drag = (zone, window.convertPoint(toScreen: event.locationInWindow), window.frame)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let drag else { return }
        let mouse = NSEvent.mouseLocation
        // `setFrame` không tự kẹp cỡ như khi macOS đổi cỡ, nên lấy giới hạn của cả khung lẫn nội dung.
        let contentMin = window.frameRect(forContentRect: NSRect(origin: .zero, size: window.contentMinSize)).size
        let minSize = CGSize(width: max(window.minSize.width, contentMin.width), height: max(window.minSize.height, contentMin.height))
        window.setFrame(drag.zone.frame(from: drag.frame, delta: CGSize(width: mouse.x - drag.mouse.x, height: mouse.y - drag.mouse.y),
                                        minSize: minSize, maxSize: window.maxSize),
                        display: true)
    }

    override func mouseUp(with event: NSEvent) { drag = nil }
}

private struct WindowEdgeResizeInstaller: NSViewRepresentable {
    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Đợi lượt vòng lặp kế để cửa sổ dựng xong khung.
            DispatchQueue.main.async { [weak self] in
                if let window = self?.window { WindowEdgeResizeView.install(on: window) }
            }
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}
}

extension View {
    /// Cho cửa sổ chứa view này đổi cỡ được từ dải phía trong viền.
    func biWindowEdgeResize() -> some View { background(WindowEdgeResizeInstaller()) }
}
