import XCTest

/// UI-REG-005 (BUG-05, sửa ở `123d28a`): kéo thân visual phải di chuyển nó, và `⌘Z` đưa về vị trí cũ trong một bước.
/// Tìm visual theo nhãn trợ năng (không cần mã định danh) để ca vẫn chạy được trên bản cũ và đỏ đúng nguyên nhân hành vi.
final class Bug05MoveTests: BIProTestCase {
    func testDragMovesVisualAndUndoRestoresInOneStep() throws {
        let file = try Fixtures.nhom6(in: launcher.workDir)
        launchApp(LaunchOptions(openFile: file))
        guard let card = visual(labelPrefix: "Card: Tổng khách hàng") else { return XCTFail("Không thấy thẻ KPI nào trong Nhom6") }

        card.click()                               // chọn visual trước khi kéo; trang co lại khi pane mở nên đo sau khi ổn định
        let before = stableFrame(of: card)
        EventDriver.drag(card, dx: 60, dy: 60)

        let moved = waitFor(Timeouts.quick) { abs(card.frame.minX - before.minX) > 20 && abs(card.frame.minY - before.minY) > 20 }
        let after = card.frame
        XCTAssertTrue(moved, "Kéo +60/+60 điểm mà visual không dời: trước \(before), sau \(after)")
        // Canvas bám lưới/đường gióng nên không đòi đúng 60 điểm; chỉ đòi đúng hướng và cùng bậc với quãng kéo.
        XCTAssertTrue((30...110).contains(after.minX - before.minX), "Dời ngang \(after.minX - before.minX) không hợp quãng kéo +60")
        XCTAssertTrue((30...110).contains(after.minY - before.minY), "Dời dọc \(after.minY - before.minY) không hợp quãng kéo +60")
        XCTAssertEqual(after.width, before.width, accuracy: 4, "Kéo thân không được đổi cỡ")
        XCTAssertEqual(after.height, before.height, accuracy: 4, "Kéo thân không được đổi cỡ")

        app.typeKey("z", modifierFlags: .command)  // một lần hoàn tác phải đưa về đúng chỗ cũ
        let restored = waitFor(Timeouts.ui) { abs(card.frame.minX - before.minX) <= 4 && abs(card.frame.minY - before.minY) <= 4 }
        XCTAssertTrue(restored, "⌘Z một lần không đưa visual về vị trí cũ: trước \(before), sau hoàn tác \(card.frame)")
    }
}
