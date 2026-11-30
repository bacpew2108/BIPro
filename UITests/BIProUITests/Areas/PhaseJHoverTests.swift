import AppKit
import XCTest

/// Phase J, US4 (`specs/018-j-chinh-giao-dien`): rê chuột lên chỗ bấm được thì hình đổi (nền hoặc viền), rời ra thì trở lại; nút
/// vô hiệu không đổi. Đo bằng điểm ảnh của ảnh chụp phần tử.
/// Mã ca (ledger: hover): UI-J-050 (Ribbon, Rail, ô visual), UI-J-051 (visual trên canvas), UI-J-052 (chế độ tối, nút vô hiệu),
/// UI-J-053 (nút tắt giữa lúc đang rê rồi bật lại không còn sáng).
final class PhaseJHoverTests: BIProTestCase {
    private func pixels(_ element: XCUIElement) throws -> (data: [UInt8], width: Int, height: Int) {
        let image = try XCTUnwrap(element.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (data, width, height)
    }

    /// Số điểm ảnh khác nhau rõ (lệch > 4/255 ở một kênh); `edgeOnly`: chỉ xét viền ngoài 3 px.
    private func difference(_ a: (data: [UInt8], width: Int, height: Int), _ b: (data: [UInt8], width: Int, height: Int),
                            edgeOnly: Bool = false) -> Int {
        guard a.width == b.width, a.height == b.height else { return Int.max }
        var count = 0
        for y in 0..<a.height {
            for x in 0..<a.width {
                if edgeOnly && x >= 3 && x < a.width - 3 && y >= 3 && y < a.height - 3 { continue }
                let i = (y * a.width + x) * 4
                if abs(Int(a.data[i]) - Int(b.data[i])) > 4 || abs(Int(a.data[i + 1]) - Int(b.data[i + 1])) > 4
                    || abs(Int(a.data[i + 2]) - Int(b.data[i + 2])) > 4 { count += 1 }
            }
        }
        return count
    }

    /// Đưa chuột ra xa (giữa thanh trạng thái bên phải) để không còn gì đang hover.
    private func moveAway() {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.995)).hover()
        _ = waitFor(0.4) { false }
    }

    private func assertHoverChanges(_ element: XCUIElement, _ name: String, edgeOnly: Bool = false, at offset: CGVector = CGVector(dx: 0.5, dy: 0.5)) throws {
        XCTAssertTrue(element.waitUntilExists(Timeouts.ui), "Không thấy \(name)")
        moveAway()
        let before = try pixels(element)
        element.coordinate(withNormalizedOffset: offset).hover()
        _ = waitFor(0.4) { false }
        let during = try pixels(element)
        XCTAssertGreaterThan(difference(before, during, edgeOnly: edgeOnly), 40, "Rê chuột lên \(name) mà hình không đổi")
        moveAway()
        let after = try pixels(element)
        XCTAssertLessThan(difference(before, after, edgeOnly: edgeOnly), 40, "Rời \(name) mà hiệu ứng còn lại")
    }

    private func ribbonButton(_ id: String) -> XCUIElement {
        element(IDs.ribbonPanel).descendants(matching: .any).matching(identifier: IDs.ribbonCommand(id)).firstMatch
    }

    /// UI-J-050
    func testRibbonRailAndGalleryHover() throws {
        try openNhom6()
        try assertHoverChanges(ribbonButton("enterData"), "nút Enter data", at: CGVector(dx: 0.2, dy: 0.2))
        try assertHoverChanges(element(IDs.rail("table")), "mục Table view ở Rail", at: CGVector(dx: 0.15, dy: 0.15))
        try assertHoverChanges(element(IDs.visualGallery("clusteredColumnChart")), "ô biểu đồ cột", edgeOnly: true)
        try assertHoverChanges(element(IDs.ribbonTab("insert")), "tab Insert", at: CGVector(dx: 0.1, dy: 0.2))
    }

    /// UI-J-051: visual chưa chọn trên canvas hiện viền mờ khi rê.
    func testCanvasVisualHoverBorder() throws {
        try openNhom6()
        let card = try XCTUnwrap(visual(labelPrefix: "Card: Tổng khách hàng"), "Không thấy thẻ KPI")
        try assertHoverChanges(card, "thẻ KPI trên canvas", edgeOnly: true)
    }

    /// UI-J-053: bấm Hoàn tác tới khi nút tắt ngay dưới chuột, làm lại bằng phím — nút bật lại không giữ hiệu ứng hover.
    func testHoverClearsWhenButtonDisabledUnderPointer() throws {
        try openNhom6()
        element(IDs.visualGallery("clusteredColumnChart")).click()
        let undo = element(IDs.titlebarUndo)
        XCTAssertTrue(undo.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Thêm visual mà Hoàn tác chưa bật")
        moveAway()
        let before = try pixels(undo)
        undo.hover()
        _ = waitFor(0.5) { false }
        XCTAssertGreaterThan(difference(before, try pixels(undo)), 40, "Rê lên Hoàn tác mà không có hover")
        undo.click()
        XCTAssertTrue(undo.waitUntil("isEnabled == false", timeout: Timeouts.ui), "Hoàn tác hết mà nút còn bật")
        moveAway()
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertTrue(undo.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Làm lại mà Hoàn tác chưa bật")
        _ = waitFor(0.4) { false }
        XCTAssertLessThan(difference(before, try pixels(undo)), 40, "Nút bật lại vẫn giữ hiệu ứng hover")
    }

    /// UI-J-052: chế độ tối cũng có hover; nút vô hiệu (Paste khi chưa sao chép) không đổi.
    func testDarkModeAndDisabled() throws {
        var options = LaunchOptions()
        options.appearance = "dark"
        try openNhom6(options)
        try assertHoverChanges(ribbonButton("enterData"), "nút Enter data (tối)", at: CGVector(dx: 0.2, dy: 0.2))
        let paste = ribbonButton("paste")
        XCTAssertTrue(paste.waitUntilExists(Timeouts.ui))
        XCTAssertFalse(paste.isEnabled, "Paste phải vô hiệu khi clipboard trống")
        moveAway()
        let before = try pixels(paste)
        paste.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.2)).hover()
        _ = waitFor(0.3) { false }   // trước khi tooltip kịp hiện
        XCTAssertLessThan(difference(before, try pixels(paste)), 40, "Nút vô hiệu đổi hình khi rê chuột")
    }
}
