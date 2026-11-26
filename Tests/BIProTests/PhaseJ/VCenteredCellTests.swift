import AppKit
import Testing
@testable import BIPro

/// Phase J (T026, FR-009, SC-004): chữ trong ô lưới Table view nằm giữa dòng theo chiều dọc, căn ngang giữ nguyên.
@Suite("PhaseJ — Ô lưới căn giữa dọc")
@MainActor struct VCenteredCellTests {
    private func cell(_ text: String, alignment: NSTextAlignment = .left) -> VCenteredTextFieldCell {
        let cell = VCenteredTextFieldCell()
        cell.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        cell.alignment = alignment
        cell.textColor = .black
        cell.lineBreakMode = .byTruncatingTail
        cell.stringValue = text
        return cell
    }

    @Test("Khung chữ cách đều mép trên và dưới", arguments: [CGFloat(22), 24, 30])
    func titleRectCentered(height: CGFloat) {
        for text in ["1234", "Đồng hồ", ""] {
            let bounds = NSRect(x: 0, y: 0, width: 120, height: height)
            let title = cell(text).titleRect(forBounds: bounds)
            let top = title.minY - bounds.minY, bottom = bounds.maxY - title.maxY
            #expect(abs(top - bottom) <= 1, "cao \(height), \"\(text)\": trên \(top), dưới \(bottom)")
            #expect(title.height >= 11 && title.height <= 18, "cao khung chữ \(title.height)")
        }
    }

    @Test("Chữ số vẽ ra nằm giữa ô (đo điểm ảnh), căn ngang giữ như cấu hình", arguments: [NSTextAlignment.left, .right])
    func inkCentered(alignment: NSTextAlignment) throws {
        let size = NSSize(width: 120, height: 24), scale = 2
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 120 * scale, pixelsHigh: 24 * scale, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        let view = FlippedView(frame: NSRect(origin: .zero, size: size))
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        // Lưới `NSTableView` vẽ trong hệ toạ độ lật; dựng ngữ cảnh lật tương tự.
        let transform = NSAffineTransform()
        transform.translateX(by: 0, yBy: size.height)
        transform.scaleX(by: 1, yBy: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
        transform.concat()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        cell("1234567", alignment: alignment).draw(withFrame: view.bounds, in: view)
        NSGraphicsContext.restoreGraphicsState()

        var rows: [Int] = [], columns: [Int] = []
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide where (rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB)?.redComponent ?? 1) < 0.5 {
                rows.append(y); columns.append(x)
            }
        }
        let top = try #require(rows.min()), bottom = rep.pixelsHigh - 1 - (try #require(rows.max()))
        #expect(abs(top - bottom) <= 3, "khoảng trên \(top) px, dưới \(bottom) px (@2x)")
        let left = try #require(columns.min()), right = rep.pixelsWide - 1 - (try #require(columns.max()))
        if alignment == .left { #expect(left < right) } else { #expect(right < left) }
    }

    private final class FlippedView: NSView { override var isFlipped: Bool { true } }
}
