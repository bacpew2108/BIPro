import CoreGraphics

/// Phase J (FR-005): Power Query Editor chiếm khoảng 97% mỗi chiều của cửa sổ BI Pro (người dùng yêu cầu gần phủ cửa sổ chính
/// sau khi dùng thử mức 90%).
enum QueryEditorSizing {
    static let fraction: CGFloat = 0.97
    /// 97% cỡ nhỏ nhất của cửa sổ chính (1100 × 680 ở `App.swift`), nên tỉ lệ luôn đúng kể cả ở cỡ nhỏ nhất.
    static let minimum = CGSize(width: 1067, height: 660)

    static func size(for window: CGSize) -> CGSize {
        CGSize(width: max(minimum.width, (window.width * fraction).rounded()),
               height: max(minimum.height, (window.height * fraction).rounded()))
    }
}
