import CoreGraphics
import Testing
@testable import BIPro

/// Phase J (T016, T056, FR-005, SC-002): Power Query Editor chiếm 97% mỗi chiều của cửa sổ BI Pro (người dùng yêu cầu phóng to hơn
/// mức 90% ban đầu). Sàn = 97% cỡ nhỏ nhất của cửa sổ chính (1100 × 680), nên tỉ lệ luôn đúng kể cả ở cỡ nhỏ nhất.
@Suite("PhaseJ — Cỡ Power Query Editor")
struct QueryEditorSizeTests {
    @Test("97% mỗi chiều", arguments: [
        (CGSize(width: 1100, height: 680), CGSize(width: 1067, height: 660)),
        (CGSize(width: 1600, height: 1000), CGSize(width: 1552, height: 970)),
        (CGSize(width: 2560, height: 1440), CGSize(width: 2483, height: 1397)),
    ])
    func nearlyFullWindow(window: CGSize, expected: CGSize) {
        #expect(QueryEditorSizing.size(for: window) == expected)
    }

    @Test("Chưa đo được cửa sổ hoặc cửa sổ quá nhỏ thì dùng sàn")
    func floor() {
        #expect(QueryEditorSizing.size(for: .zero) == CGSize(width: 1067, height: 660))
        #expect(QueryEditorSizing.size(for: CGSize(width: 400, height: 300)) == CGSize(width: 1067, height: 660))
    }
}
