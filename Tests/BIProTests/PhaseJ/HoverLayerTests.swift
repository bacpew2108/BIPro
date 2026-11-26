import AppKit
import SwiftUI
import Testing
@testable import BIPro

/// Phase J (review 2026-11-26, FR-010): nền hover phải thấy được cả trên phần tử đã có nền đặc.
@Suite("PhaseJ — Lớp hover", .serialized)
@MainActor struct HoverLayerTests {
    /// Độ sáng điểm giữa của một ô trắng đặc sau khi gắn lớp hover.
    private func brightness(style: HoverStyle, active: Bool) throws -> CGFloat {
        let view = Color.white.frame(width: 20, height: 20).background(Color.white)
            .modifier(HoverLayer(style: style, active: active))
            .environment(\.colorScheme, .light)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let color = try #require(bitmap.colorAt(x: image.width / 2, y: image.height / 2)?.usingColorSpace(.sRGB))
        return color.brightnessComponent
    }

    @Test("Phần tử nền đặc vẫn đổi màu khi rê, với kiểu nền và kiểu dòng", arguments: [HoverStyle.fill(radius: 0), .row])
    func visibleOverOpaqueBackground(style: HoverStyle) throws {
        #expect(try brightness(style: style, active: false) > 0.99)
        #expect(try brightness(style: style, active: true) < 0.97)
    }
}
