import SwiftUI

/// Phase J (US4, `specs/018-j-chinh-giao-dien/contracts/ui-contracts.md` §2): phản hồi khi rê chuột, một kiểu cho cùng loại phần tử.
///
/// Quan sát Power BI (`docs/phase-j-evidence/vm-j/`): nút Ribbon = nền xám nhạt bo góc; ô visual = khung vuông xám 1 px;
/// mục danh sách = nền cả dòng. Phần tử vô hiệu không hover (chỉ tooltip).
enum HoverStyle: Equatable, Sendable {
    /// Nền `hoverFill` bo góc (nút Ribbon, Rail, thanh tiêu đề, thanh đáy, tab).
    case fill(radius: CGFloat)
    /// Khung `hoverStroke` 1 px (ô visual, thẻ).
    case outline
    /// Nền `hoverFill` cả dòng, không bo (mục cây, danh sách).
    case row

    static let standard = HoverStyle.fill(radius: 4)

    /// Hover chỉ hiện khi đang rê và phần tử đang bật.
    static func isActive(hovering: Bool, enabled: Bool) -> Bool { hovering && enabled }
}

/// Phần vẽ của hiệu ứng hover. Nền luôn **đè lên** nội dung (màu trong suốt, không chắn chuột) để thấy được cả trên nút nền đặc.
struct HoverLayer: ViewModifier {
    let style: HoverStyle
    let active: Bool

    func body(content: Content) -> some View {
        content
            .overlay { fill.allowsHitTesting(false) }
            .overlay {
                if case .outline = style, active {
                    Rectangle().strokeBorder(DS.Palette.hoverStroke, lineWidth: 1).allowsHitTesting(false)
                }
            }
    }

    @ViewBuilder private var fill: some View {
        switch style {
        case .fill(let radius):
            RoundedRectangle(cornerRadius: radius).fill(active ? DS.Palette.hoverFill : .clear)
        case .row:
            Rectangle().fill(active ? DS.Palette.hoverFill : .clear)
        case .outline:
            EmptyView()
        }
    }
}

private struct HoverHighlight: ViewModifier {
    let style: HoverStyle
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    @ViewBuilder func body(content: Content) -> some View {
        // Phần tử vô hiệu giữ nguyên: `onHover` trên nút vô hiệu trong sheet làm tooltip lý do không hiện (đo 2026-11-26).
        // Nút tắt giữa lúc đang rê không giữ hiệu ứng khi bật lại (đã kiểm: UI-J-053).
        if isEnabled {
            content
                .modifier(HoverLayer(style: style, active: HoverStyle.isActive(hovering: hovering, enabled: isEnabled)))
                .onHover { hovering = $0 }
        } else {
            content
        }
    }
}

extension View {
    /// Phản hồi khi rê chuột (Phase J). Dùng cho phần tử tự vẽ bấm được; nút đã dùng `BIPlainButtonStyle` thì không cần thêm.
    func biHover(_ style: HoverStyle = .standard) -> some View {
        modifier(HoverHighlight(style: style))
    }
}

/// Thay `.buttonStyle(.plain)` / `.borderless` cho phần tử tự vẽ: giống `.plain` (không viền, không nền) cộng hover và mờ đi khi nhấn.
struct BIPlainButtonStyle: ButtonStyle {
    var hover: HoverStyle = .standard

    init(hover: HoverStyle = .standard) { self.hover = hover }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .biHover(hover)
    }
}

extension ButtonStyle where Self == BIPlainButtonStyle {
    /// `.buttonStyle(.biPlain)`: kiểu mặc định (nền bo 4 pt khi rê).
    static var biPlain: BIPlainButtonStyle { BIPlainButtonStyle() }
    static func biPlain(_ hover: HoverStyle) -> BIPlainButtonStyle { BIPlainButtonStyle(hover: hover) }
}
