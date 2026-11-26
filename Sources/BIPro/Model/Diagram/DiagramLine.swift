import PBIXKit
import SwiftUI

/// Đường nối một quan hệ trên sơ đồ Model kiểu dbdiagram.io (Phase J, US5): gấp khúc bo góc 4 pt, đầu "một" vạch `|`, đầu "nhiều"
/// chân chim `o<`, nét đứt khi không hoạt động, huy hiệu `⇄` khi lọc hai chiều; rê chuột hay chọn thì đậm màu nhấn kèm nhãn.
struct DiagramLine: View {
    /// `highlighted`: đang rê chuột lên một thẻ của quan hệ (tô đậm, không nhãn); `hovered`: đang rê chính đường này.
    enum Emphasis { case normal, related, highlighted, hovered, selected }

    let relationship: ModelMetadata.Relationship
    /// Đường đi từ đầu `to` (một) tới đầu `from` (nhiều) trong toạ độ sơ đồ.
    let points: [CGPoint]
    /// Phía ra khỏi thẻ của đầu đầu tiên và đầu cuối (`1` phải, `-1` trái).
    let sides: (CGFloat, CGFloat)
    let emphasis: Emphasis
    var onSelect: () -> Void = {}
    var onHandleHover: (Bool) -> Void = { _ in }

    private var style: DiagramLineStyle { DiagramLineStyle(relationship) }
    private var strong: Bool { emphasis == .highlighted || emphasis == .hovered || emphasis == .selected }
    private var showsLabels: Bool { emphasis == .hovered || emphasis == .selected }

    private var color: Color {
        switch emphasis {
        case .normal: Color.dynamic(light: 0x9A9AA0, dark: 0x8E8E93)
        case .related: DS.Palette.accent.opacity(0.6)
        case .highlighted, .hovered, .selected: DS.Palette.accent
        }
    }

    var body: some View {
        let path = Self.rounded(points)
        ZStack(alignment: .topLeading) {
            path.stroke(color, style: StrokeStyle(lineWidth: strong ? 2 : 1, lineCap: .round, dash: style.dashed ? [6, 4] : []))
                .contentShape(path.strokedPath(StrokeStyle(lineWidth: 12)))
                .onTapGesture(perform: onSelect)   // biHover-exempt: đường nối đã tô đậm và hiện nhãn khi rê
            if let first = points.first, let last = points.last {
                marker(style.to, at: first, side: sides.0)
                marker(style.from, at: last, side: sides.1)
                if showsLabels {
                    label(style.to.label, at: first, side: sides.0)
                    label(style.from.label, at: last, side: sides.1)
                }
            }
            let middle = DiagramRoute.midpoint(points)
            // Điểm giữa đường: huy hiệu lọc hai chiều, và phần tử trợ năng/bấm của quan hệ.
            Group {
                if style.bidirectional {
                    Text("⇄")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(color)
                        .frame(width: 18, height: 14)
                        .background(RoundedRectangle(cornerRadius: 7).fill(DS.Palette.canvas))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(color, lineWidth: 1))
                } else {
                    Color.clear.frame(width: 14, height: 14)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)   // biHover-exempt: điểm giữa đường đã báo rê chuột cho đường nối
            .onHover(perform: onHandleHover)
            .help(description)
            .accessibilityElement()
            .accessibilityLabel(description)
            .accessibilityAddTraits(emphasis == .selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, onSelect)
            .axID(AXID.modelLine(from: relationship.fromTable, fromColumn: relationship.fromColumn,
                                 to: relationship.toTable, toColumn: relationship.toColumn))
            .position(middle)
        }
    }

    /// "Fact[k] *:1 Dim[k] · lọc một chiều".
    private var description: String {
        let cardinality = relationship.cardinality.replacingOccurrences(of: "M", with: "*")
        let direction = style.bidirectional ? bi("lọc hai chiều", "filters both directions") : bi("lọc một chiều", "single filter direction")
        let state = style.dashed ? bi(", không hoạt động", ", inactive") : ""
        return "\(relationship.fromTable)[\(relationship.fromColumn)] \(cardinality) \(relationship.toTable)[\(relationship.toColumn)] · \(direction)\(state)"
    }

    private func marker(_ kind: DiagramEndMarker, at point: CGPoint, side: CGFloat) -> some View {
        Path { p in
            switch kind {
            case .one:
                p.move(to: CGPoint(x: point.x + side * 8, y: point.y - 5))
                p.addLine(to: CGPoint(x: point.x + side * 8, y: point.y + 5))
            case .many:
                let join = CGPoint(x: point.x + side * 9, y: point.y)
                for dy in [-5.0, 0, 5] {
                    p.move(to: join)
                    p.addLine(to: CGPoint(x: point.x, y: point.y + dy))
                }
                p.addEllipse(in: CGRect(x: point.x + side * 13 - 3.5, y: point.y - 3.5, width: 7, height: 7))
            }
        }
        .stroke(color, lineWidth: strong ? 1.6 : 1)
        .allowsHitTesting(false)
    }

    private func label(_ text: String, at point: CGPoint, side: CGFloat) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(DS.Palette.label)
            .fixedSize()
            .allowsHitTesting(false)
            .position(x: point.x + side * 14, y: point.y - 11)
    }

    /// Đường gấp khúc bo góc bán kính 4 pt (đoạn ngắn thì bo nhỏ lại).
    static func rounded(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for index in points.indices.dropFirst() {
            let corner = points[index]
            guard index + 1 < points.count else { path.addLine(to: corner); break }
            let next = points[index + 1], previous = points[index - 1]
            let radius = min(4, hypot(corner.x - previous.x, corner.y - previous.y) / 2, hypot(next.x - corner.x, next.y - corner.y) / 2)
            path.addArc(tangent1End: corner, tangent2End: next, radius: radius)
        }
        return path
    }
}
