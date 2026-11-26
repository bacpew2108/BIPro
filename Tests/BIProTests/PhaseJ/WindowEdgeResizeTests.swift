import AppKit
import Testing
@testable import BIPro

/// Phase J, US6, FR-017: BI Pro nới vùng bắt chuột đổi cỡ vào phía trong viền cửa sổ.
/// Toạ độ AppKit: gốc ở góc dưới trái.
@Suite("PhaseJ — Đổi cỡ từ viền cửa sổ", .serialized)
@MainActor struct WindowEdgeResizeTests {
    private let size = CGSize(width: 1200, height: 800)
    private let start = CGRect(x: 100, y: 100, width: 1200, height: 800)
    private let limits = (min: CGSize(width: 1100, height: 680), max: CGSize(width: 2000, height: 1200))

    @Test("Dải 6 pt phía trong bốn viền; sâu hơn thì không bắt", arguments: [
        (CGPoint(x: 5, y: 400), WindowEdgeZone.left), (CGPoint(x: 1195, y: 400), .right),
        (CGPoint(x: 600, y: 5), .bottom), (CGPoint(x: 600, y: 795), .top),
        (CGPoint(x: 3, y: 3), .bottomLeft), (CGPoint(x: 12, y: 3), .bottomLeft), (CGPoint(x: 3, y: 12), .bottomLeft),
        (CGPoint(x: 1197, y: 3), .bottomRight), (CGPoint(x: 3, y: 797), .topLeft), (CGPoint(x: 1188, y: 797), .topRight),
    ])
    func zone(point: CGPoint, expected: WindowEdgeZone) {
        #expect(WindowEdgeZone.zone(at: point, in: size) == expected)
    }

    @Test("Ngoài dải, ngoài cửa sổ, và trên nút đóng cửa sổ thì không bắt", arguments: [
        CGPoint(x: 600, y: 400), CGPoint(x: 7, y: 400), CGPoint(x: 600, y: 793), CGPoint(x: 10, y: 10),
        CGPoint(x: -1, y: 400), CGPoint(x: 600, y: 801),
        CGPoint(x: 8, y: 793), CGPoint(x: 14, y: 786),   // nút đỏ nằm khoảng x 7…21, cách mép trên ≥ 6 pt
    ])
    func noZone(point: CGPoint) {
        #expect(WindowEdgeZone.zone(at: point, in: size) == nil)
    }

    @Test("Hình chữ nhật con trỏ khớp vùng bắt chuột", arguments: WindowEdgeZone.allCases)
    func cursorRects(zone: WindowEdgeZone) {
        let rects = zone.rects(in: size)
        #expect(!rects.isEmpty)
        for rect in rects {
            // Bốn điểm sát trong góc và tâm đều phải thuộc đúng vùng.
            let inner = rect.insetBy(dx: 0.5, dy: 0.5)
            for point in [CGPoint(x: inner.minX, y: inner.minY), CGPoint(x: inner.maxX, y: inner.minY),
                          CGPoint(x: inner.minX, y: inner.maxY), CGPoint(x: inner.maxX, y: inner.maxY),
                          CGPoint(x: inner.midX, y: inner.midY)] {
                #expect(WindowEdgeZone.zone(at: point, in: size) == zone, "\(rect) điểm \(point)")
            }
        }
    }

    @Test("Kéo viền nào thì viền đối diện đứng yên", arguments: [
        (WindowEdgeZone.right, CGSize(width: 50, height: 30), CGRect(x: 100, y: 100, width: 1250, height: 800)),
        (.left, CGSize(width: 50, height: 30), CGRect(x: 150, y: 100, width: 1150, height: 800)),
        (.top, CGSize(width: 50, height: 30), CGRect(x: 100, y: 100, width: 1200, height: 830)),
        (.bottom, CGSize(width: 50, height: 30), CGRect(x: 100, y: 130, width: 1200, height: 770)),
        (.topLeft, CGSize(width: -50, height: 30), CGRect(x: 50, y: 100, width: 1250, height: 830)),
        (.bottomRight, CGSize(width: 50, height: -30), CGRect(x: 100, y: 70, width: 1250, height: 830)),
    ])
    func resize(zone: WindowEdgeZone, delta: CGSize, expected: CGRect) {
        #expect(zone.frame(from: start, delta: delta, minSize: limits.min, maxSize: limits.max) == expected)
    }

    @Test("Kẹp theo cỡ nhỏ nhất và lớn nhất, viền đối diện vẫn đứng yên")
    func clamp() {
        let shrink = WindowEdgeZone.bottomLeft.frame(from: start, delta: CGSize(width: 5000, height: 5000),
                                                     minSize: limits.min, maxSize: limits.max)
        #expect(shrink == CGRect(x: 200, y: 220, width: 1100, height: 680))
        let grow = WindowEdgeZone.topRight.frame(from: start, delta: CGSize(width: 5000, height: 5000),
                                                 minSize: limits.min, maxSize: limits.max)
        #expect(grow == CGRect(x: 100, y: 100, width: 2000, height: 1200))
    }

    private func window(_ style: NSWindow.StyleMask) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: style, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test("Cài vào cửa sổ đổi cỡ được: bắt chuột ở viền, bên trong vẫn tới nội dung; cài lại không nhân đôi")
    func installOnResizableWindow() throws {
        let window = window([.titled, .resizable, .fullSizeContentView])
        WindowEdgeResizeView.install(on: window)
        WindowEdgeResizeView.install(on: window)
        let frameView = try #require(window.contentView?.superview)
        #expect(frameView.subviews.filter { $0 is WindowEdgeResizeView }.count == 1)
        let middleY = frameView.bounds.midY
        #expect(frameView.hitTest(NSPoint(x: frameView.bounds.maxX - 4, y: middleY)) is WindowEdgeResizeView)
        #expect(!(frameView.hitTest(NSPoint(x: frameView.bounds.midX, y: middleY)) is WindowEdgeResizeView))
    }

    @Test("Cửa sổ không đổi cỡ được hoặc đang có sheet thì không bắt chuột; toàn màn hình cũng vậy")
    func inactive() throws {
        #expect(WindowEdgeResizeView.isActive(styleMask: [.titled, .resizable], hasSheet: false))
        #expect(!WindowEdgeResizeView.isActive(styleMask: [.titled], hasSheet: false))
        #expect(!WindowEdgeResizeView.isActive(styleMask: [.titled, .resizable, .fullScreen], hasSheet: false))
        #expect(!WindowEdgeResizeView.isActive(styleMask: [.titled, .resizable], hasSheet: true))
        let fixed = window([.titled])
        WindowEdgeResizeView.install(on: fixed)
        let frameView = try #require(fixed.contentView?.superview)
        #expect(!(frameView.hitTest(NSPoint(x: frameView.bounds.maxX - 4, y: frameView.bounds.midY)) is WindowEdgeResizeView))
    }
}
