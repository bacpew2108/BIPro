import XCTest

/// Phím ở ngữ cảnh không hợp lệ và khi ô nhập chữ đang giữ focus (Phase I, US6, T061, T063). Mã ca `UI-KEY-INV-nnn`, `UI-KEY-TEXT-001`.
final class KeyContextTests: BIProTestCase {
    private func visualCount() -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.visual.'")).count
    }

    /// UI-KEY-INV-001: khi chưa chọn gì, ⌘G ⇧⌘G ⌘D ⌘X ⌘Z ⇧⌘Z ⌫ không có tác dụng phụ và app không sập.
    func testKeysWithNothingSelectedAreHarmless() throws {
        try openNhom6()
        let card = try XCTUnwrap(visual(labelPrefix: "Card: Tổng khách hàng"))
        let frame = stableFrame(of: card)
        let count = visualCount()
        app.typeKey("g", modifierFlags: .command)
        app.typeKey("g", modifierFlags: [.command, .shift])
        app.typeKey("d", modifierFlags: .command)
        app.typeKey("x", modifierFlags: .command)
        app.typeKey("z", modifierFlags: .command)
        app.typeKey("z", modifierFlags: [.command, .shift])
        app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        _ = waitFor(Timeouts.quick) { false }
        XCTAssertEqual(app.state, .runningForeground, "App không còn chạy sau các phím ở ngữ cảnh không hợp lệ")
        XCTAssertEqual(visualCount(), count, "Phím khi chưa chọn gì làm đổi số visual")
        XCTAssertEqual(card.frame.minX, frame.minX, accuracy: 1, "Phím khi chưa chọn gì làm dời visual")
    }

    /// UI-KEY-INV-002: ⌘↩ ở workspace Report (không có trình soạn) không làm gì.
    func testCommandReturnInReportIsHarmless() throws {
        try openNhom6()
        let count = visualCount()
        app.typeKey(.return, modifierFlags: .command)
        _ = waitFor(Timeouts.quick) { false }
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertEqual(visualCount(), count)
    }

    /// UI-KEY-TEXT-001: gõ vào ô tìm của Data pane rồi ⌘Z hoàn tác chữ (không hoàn tác lần kéo visual); bấm ra ngoài rồi ⌘Z mới hoàn tác lần kéo.
    func testCommandZPrefersFocusedTextField() throws {
        try openNhom6()
        let card = try XCTUnwrap(visual(labelPrefix: "Card: Tổng khách hàng"))
        card.click()
        let start = stableFrame(of: card)
        EventDriver.drag(card, dx: 60, dy: 60)
        XCTAssertTrue(waitFor(Timeouts.quick) { abs(card.frame.minX - start.minX) > 20 }, "Kéo không có tác dụng")
        let moved = card.frame

        let search = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Search'")).firstMatch
        XCTAssertTrue(search.waitUntilExists(Timeouts.ui), "Không thấy ô tìm của Data pane")
        search.click()
        app.typeText("abc")
        XCTAssertEqual(search.value as? String, "abc")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor(Timeouts.quick) { (search.value as? String) != "abc" }, "⌘Z khi ô nhập giữ focus không hoàn tác chữ")
        XCTAssertEqual(card.frame.minX, moved.minX, accuracy: 4, "⌘Z khi ô nhập giữ focus lại hoàn tác lần kéo visual")

        element(IDs.canvasPage).coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.01)).click()   // rời ô nhập
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { abs(card.frame.minX - start.minX) <= 4 }, "⌘Z sau khi rời ô nhập không hoàn tác lần kéo")
    }
}
