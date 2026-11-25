import XCTest
import AppKit

/// Đo điểm ảnh của cửa sổ (Phase I): dùng để biết giao diện đang sáng hay tối.
enum Pixels {
    /// Độ sáng trung bình của dải bên trái cửa sổ báo cáo (Rail, không bị hộp Settings ở giữa che) < 0,45 coi là tối.
    static func isDark(_ window: XCUIElement) -> Bool {
        guard let cg = window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return false }
        let strip = CGRect(x: 0, y: CGFloat(cg.height) * 0.25, width: CGFloat(cg.width) * 0.04, height: CGFloat(cg.height) * 0.5)
        guard let part = cg.cropping(to: strip) else { return false }
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        ctx?.interpolationQuality = .medium
        ctx?.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let luma = (0.299 * Double(px[0]) + 0.587 * Double(px[1]) + 0.114 * Double(px[2])) / 255
        return luma < 0.45
    }
}
