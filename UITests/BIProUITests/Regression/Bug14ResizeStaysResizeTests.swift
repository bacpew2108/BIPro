import XCTest

/// UI-REG-007 (NB-014): kéo góc để đổi cỡ một biểu đồ nặng phải luôn là **đổi cỡ**. Trước khi sửa, khi app chậm, cử chỉ của canvas
/// dò tay nắm theo khung đang co dở, trượt tay nắm và biến cú kéo thành di chuyển (visual dời chỗ, cỡ không đổi như đã kéo).
final class Bug14ResizeStaysResizeTests: BIProTestCase {
    func testRepeatedCornerDragsResizeAndNeverMove() throws {
        let chart = try openComboChart()
        let before = stableFrame(of: chart)
        let corner = CGVector(dx: 1, dy: 1)
        for round in 1...4 {
            EventDriver.drag(chart, dx: -120, dy: -60, from: corner)
            let small = stableFrame(of: chart)
            XCTAssertEqual(small.width, before.width - 120, accuracy: 12, "Lượt \(round), kéo góc vào: sai bề rộng")
            XCTAssertEqual(small.minX, before.minX, accuracy: 2, "Lượt \(round), kéo góc vào mà visual bị dời")
            XCTAssertEqual(small.minY, before.minY, accuracy: 2, "Lượt \(round), kéo góc vào mà visual bị dời")
            EventDriver.drag(chart, dx: 120, dy: 60, from: corner)
            let restored = stableFrame(of: chart)
            XCTAssertEqual(restored.width, before.width, accuracy: 12, "Lượt \(round), kéo góc ra: sai bề rộng")
            XCTAssertEqual(restored.minX, before.minX, accuracy: 2, "Lượt \(round), kéo góc ra mà visual bị dời")
            XCTAssertEqual(restored.minY, before.minY, accuracy: 2, "Lượt \(round), kéo góc ra mà visual bị dời")
        }
    }
}
