import CoreGraphics
import PBIXKit

/// Ký hiệu một đầu đường nối (Phase J): "một" = vạch `|`, "nhiều" = vòng tròn và chân chim `o<`, như dbdiagram.io.
enum DiagramEndMarker: Equatable, Sendable {
    case one, many
    /// Nhãn hiện ở đầu đường khi rê chuột hay chọn.
    var label: String { self == .one ? "1" : "0..*" }
}

/// Cách vẽ một quan hệ trên sơ đồ.
struct DiagramLineStyle: Equatable, Sendable {
    let from: DiagramEndMarker
    let to: DiagramEndMarker
    /// Lọc hai chiều: huy hiệu `⇄` giữa đường (dbdiagram không có khái niệm này).
    let bidirectional: Bool
    /// Quan hệ không hoạt động: nét đứt.
    let dashed: Bool

    init(_ relationship: ModelMetadata.Relationship) {
        from = relationship.cardinality.hasPrefix("M") ? .many : .one
        to = relationship.cardinality.hasSuffix("M") ? .many : .one
        bidirectional = relationship.crossFilteringBehavior == 2
        dashed = !relationship.isActive
    }
}

/// Số đo thẻ bảng của sơ đồ (Phase J): đầu thẻ 32 pt, mỗi dòng 28 pt, đệm trên dưới 4 pt.
enum DiagramMetrics {
    static let header: CGFloat = 32
    static let row: CGFloat = 28
    static let padding: CGFloat = 4
    static let maxRows = 11

    /// Tâm dòng `index` tính từ mép trên thẻ.
    static func rowCenter(_ index: Int) -> CGFloat { header + padding + CGFloat(index) * row + row / 2 }

    /// Điểm gắn đường nối của dòng `index`, tính từ mép trên thẻ cao `cardHeight` đang cuộn `scroll`: dòng khuất thì dừng ở mép
    /// vùng cuộn.
    static func rowOffset(_ index: Int, cardHeight: CGFloat, scroll: CGFloat) -> CGFloat {
        let top = header + 8
        return min(max(rowCenter(index) - scroll, top), max(top, cardHeight - 8))
    }

    /// Chiều cao thẻ khi BI Pro tự xếp bố cục (quá 11 dòng thì cuộn trong thẻ).
    static func cardHeight(rows: Int) -> CGFloat { header + 2 * padding + CGFloat(min(rows, maxRows)) * row }
}
