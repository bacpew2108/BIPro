import AppKit
import SwiftUI
import Testing
@testable import BIPro

/// Phase J (T004): bộ hover dùng chung (`contracts/ui-contracts.md` §2) và màu hover thích ứng Sáng/Tối.
@Suite("PhaseJ — Hover dùng chung")
struct HoverStyleTests {
    private func resolved(_ color: Color, _ name: NSAppearance.Name) -> NSColor {
        var out = NSColor.clear
        NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
            out = NSColor(color).usingColorSpace(.sRGB) ?? .clear
        }
        return out
    }

    @Test("Ba kiểu hover: tô nền bo góc, khung, dòng")
    func styles() {
        let styles: [HoverStyle] = [.fill(radius: 4), .outline, .row]
        #expect(styles.count == 3)
        #expect(HoverStyle.fill(radius: 4) != HoverStyle.outline)
        #expect(HoverStyle.standard == .fill(radius: 4))
    }

    @Test("Màu hover khác nhau giữa Sáng và Tối, và nhìn thấy được (alpha > 0)")
    func paletteAdapts() {
        for color in [DS.Palette.hoverFill, DS.Palette.hoverStroke, DS.Palette.diagramHeader] {
            let light = resolved(color, .aqua), dark = resolved(color, .darkAqua)
            #expect(light != dark)
            #expect(light.alphaComponent > 0 && dark.alphaComponent > 0)
        }
    }

    @Test("Nút vô hiệu không hover")
    func disabledNoHover() {
        #expect(HoverStyle.isActive(hovering: true, enabled: true))
        #expect(!HoverStyle.isActive(hovering: true, enabled: false))
        #expect(!HoverStyle.isActive(hovering: false, enabled: true))
    }
}
