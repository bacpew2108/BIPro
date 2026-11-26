import AppKit
import XCTest

/// Phase J, US6 (`specs/018-j-chinh-giao-dien`): ở cửa sổ nhỏ nhất, cỡ vừa và toàn màn hình, trong 5 không gian làm việc và hai
/// ngôn ngữ, nút Ribbon không đè nhau, không tràn khỏi bảng Ribbon, thanh tiêu đề không chồng. Ảnh chụp lưu để người dùng duyệt.
/// Mã ca: UI-J-040 (tiếng Anh), UI-J-041 (tiếng Việt) — ledger window-layout-sizes; UI-J-042 (kéo từ phía trong viền), UI-J-043
/// (hình con trỏ) — window-resize-cursor.
final class PhaseJWindowLayoutTests: BIProTestCase {
    private var window: XCUIElement { app.windows.firstMatch }

    private func overlaps(_ frames: [(String, CGRect)]) -> [String] {
        var found: [String] = []
        for i in frames.indices {
            for j in frames.indices where j > i {
                let common = frames[i].1.intersection(frames[j].1)
                if !common.isNull, common.width > 1.5, common.height > 1.5 { found.append("\(frames[i].0) × \(frames[j].0): \(common)") }
            }
        }
        return found
    }

    private func checkLayout(_ label: String) {
        let panel = element(IDs.ribbonPanel)
        XCTAssertTrue(panel.waitUntilExists(Timeouts.ui), "\(label): không thấy bảng Ribbon")
        let bounds = window.frame
        let items = panel.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.ribbon.cmd.'"))
            .allElementsBoundByIndex.map { ($0.identifier, $0.frame) }.filter { $0.1.width > 0 }
        XCTAssertFalse(items.isEmpty, "\(label): Ribbon không có nút nào")
        let outside = items.filter { $0.1.minX < bounds.minX - 1 || $0.1.maxX > bounds.maxX + 1 }.map(\.0)
        XCTAssertTrue(outside.isEmpty, "\(label): nút tràn khỏi cửa sổ \(bounds): \(outside)")
        XCTAssertTrue(overlaps(items).isEmpty, "\(label): nút đè nhau: \(overlaps(items).prefix(4))")
        let title = [IDs.titlebarSave, IDs.titlebarUndo, IDs.titlebarRedo, IDs.titlebarSettings, IDs.titlebarTheme]
            .map { ($0, element($0).frame) }
        var bar = title
        let search = app.textFields.firstMatch
        if search.exists, search.frame.midY < bounds.minY + 40 { bar.append(("search", search.frame)) }
        XCTAssertTrue(overlaps(bar).isEmpty, "\(label): thanh tiêu đề chồng: \(overlaps(bar))")
        let shot = XCTAttachment(screenshot: window.screenshot())
        shot.name = "layout-\(label)"; shot.lifetime = .keepAlways
        add(shot)
    }

    private func sweep(language: String) throws {
        var options = LaunchOptions()
        options.language = language
        // `openNhom6` chờ nhãn visual tiếng Anh, nên tự mở và chỉ chờ cửa sổ cùng thanh trang.
        options.openFile = try Fixtures.nhom6(in: launcher.workDir)
        launchApp(options)
        _ = require(IDs.windowMain, timeout: Timeouts.load)
        _ = require(IDs.canvasPage, timeout: Timeouts.load)
        moveMainWindowToTopLeft()
        for (name, size) in [("1100", CGSize(width: 1100, height: 680)), ("1440", CGSize(width: 1440, height: 900))] {
            require(IDs.rail("report")).click()
            resizeMainWindow(to: size)
            XCTAssertLessThan(abs(window.frame.width - size.width), 12, "Không đổi được cửa sổ về \(size): \(window.frame)")
            for workspace in ["report", "table", "model", "dax", "tmdl"] {
                require(IDs.rail(workspace)).click()
                XCTAssertTrue(element(IDs.rail(workspace)).waitUntil("isSelected == true", timeout: Timeouts.load))
                if workspace == "report" || workspace == "table" || workspace == "model" {
                    let home = require(IDs.ribbonTab("home"))
                    if !home.isSelected { home.click() }
                }
                checkLayout("\(language)-\(name)-\(workspace)")
            }
        }
        window.buttons[XCUIIdentifierFullScreenWindow].firstMatch.click()   // nút xanh: toàn màn hình
        XCTAssertTrue(waitFor(Timeouts.load) { self.window.frame.width > 1500 }, "Không vào được toàn màn hình: \(window.frame)")
        require(IDs.rail("report")).click()
        checkLayout("\(language)-full-report")
        require(IDs.rail("model")).click()
        checkLayout("\(language)-full-model")
    }

    private func drag(from normalized: CGVector, inset: CGVector, by delta: CGVector) {
        let start = window.coordinate(withNormalizedOffset: normalized).withOffset(inset)
        start.click(forDuration: 0.3, thenDragTo: start.withOffset(delta))
        _ = waitFor(0.4) { false }
    }

    private func assertFrame(_ expected: CGRect, _ label: String) {
        let ok = waitFor(Timeouts.quick) {
            let f = self.window.frame
            return abs(f.minX - expected.minX) < 4 && abs(f.minY - expected.minY) < 4
                && abs(f.width - expected.width) < 4 && abs(f.height - expected.height) < 4
        }
        XCTAssertTrue(ok, "\(label): khung \(window.frame), cần \(expected)")
    }

    /// Dữ liệu ảnh của con trỏ hệ thống đang hiện sau khi rê tới điểm cách `normalized` một đoạn `inset`.
    private func cursor(at normalized: CGVector, inset: CGVector) -> Data? {
        window.coordinate(withNormalizedOffset: normalized).withOffset(inset).hover()
        _ = waitFor(0.4) { false }
        return NSCursor.currentSystem?.image.tiffRepresentation
    }

    /// UI-J-043 (FR-017): trong dải 5 pt phía trong 4 viền và 4 góc, con trỏ đổi khác mũi tên; sâu 11 pt vẫn là mũi tên.
    func testResizeCursorInsideEdge() throws {
        var options = LaunchOptions()
        options.openFile = try Fixtures.nhom6(in: launcher.workDir)
        launchApp(options)
        _ = require(IDs.windowMain, timeout: Timeouts.load)
        _ = require(IDs.canvasPage, timeout: Timeouts.load)
        moveMainWindowToTopLeft()
        resizeMainWindow(to: CGSize(width: 1300, height: 800))
        // Điểm trống trên thanh tiêu đề (ngoài dải) làm mốc mũi tên thường.
        let arrow = try XCTUnwrap(cursor(at: CGVector(dx: 0.27, dy: 0), inset: CGVector(dx: 0, dy: 16)), "Không đọc được con trỏ hệ thống")
        let points: [(String, CGVector, CGVector)] = [
            ("trái", CGVector(dx: 0, dy: 0.5), CGVector(dx: 5, dy: 0)), ("phải", CGVector(dx: 1, dy: 0.5), CGVector(dx: -5, dy: 0)),
            ("trên", CGVector(dx: 0.27, dy: 0), CGVector(dx: 0, dy: 5)), ("dưới", CGVector(dx: 0.5, dy: 1), CGVector(dx: 0, dy: -5)),
            ("góc trên trái", CGVector(dx: 0, dy: 0), CGVector(dx: 4, dy: 4)), ("góc trên phải", CGVector(dx: 1, dy: 0), CGVector(dx: -4, dy: 4)),
            ("góc dưới trái", CGVector(dx: 0, dy: 1), CGVector(dx: 4, dy: -4)), ("góc dưới phải", CGVector(dx: 1, dy: 1), CGVector(dx: -4, dy: -4)),
        ]
        var wrong: [String] = []
        for (name, normalized, inset) in points where cursor(at: normalized, inset: inset) == arrow { wrong.append(name) }
        XCTAssertTrue(wrong.isEmpty, "Con trỏ vẫn là mũi tên ở: \(wrong)")
        XCTAssertEqual(cursor(at: CGVector(dx: 1, dy: 0.5), inset: CGVector(dx: -11, dy: 0)), arrow, "Sâu 11 pt phải là mũi tên")
    }

    /// UI-J-042 (FR-017): kéo từ điểm nằm 5 pt **phía trong** viền vẫn đổi cỡ (macOS tự bắt chuột chỉ khoảng ±3 pt); sâu 10 pt thì không.
    func testResizeFromInsideEdge() throws {
        var options = LaunchOptions()
        options.openFile = try Fixtures.nhom6(in: launcher.workDir)
        launchApp(options)
        _ = require(IDs.windowMain, timeout: Timeouts.load)
        _ = require(IDs.canvasPage, timeout: Timeouts.load)
        moveMainWindowToTopLeft()
        resizeMainWindow(to: CGSize(width: 1300, height: 800))
        var f = window.frame

        drag(from: CGVector(dx: 1, dy: 0.5), inset: CGVector(dx: -5, dy: 0), by: CGVector(dx: -80, dy: 0))
        f.size.width -= 80
        assertFrame(f, "viền phải")

        drag(from: CGVector(dx: 0.5, dy: 1), inset: CGVector(dx: 0, dy: -5), by: CGVector(dx: 0, dy: -40))
        f.size.height -= 40
        assertFrame(f, "viền dưới")

        drag(from: CGVector(dx: 0, dy: 0.5), inset: CGVector(dx: 5, dy: 0), by: CGVector(dx: 40, dy: 0))
        f.origin.x += 40; f.size.width -= 40
        assertFrame(f, "viền trái")

        // Mép trên nằm trong thanh tiêu đề (vùng kéo di chuyển cửa sổ): dải 5 pt phải đổi cỡ, không di chuyển.
        drag(from: CGVector(dx: 0.27, dy: 0), inset: CGVector(dx: 0, dy: 5), by: CGVector(dx: 0, dy: 30))
        f.origin.y += 30; f.size.height -= 30
        assertFrame(f, "viền trên")

        drag(from: CGVector(dx: 1, dy: 1), inset: CGVector(dx: -5, dy: -5), by: CGVector(dx: 60, dy: 40))
        f.size.width += 60; f.size.height += 40
        assertFrame(f, "góc dưới phải")

        drag(from: CGVector(dx: 1, dy: 0.5), inset: CGVector(dx: -11, dy: 0), by: CGVector(dx: -60, dy: 0))
        assertFrame(f, "sâu 11 pt không đổi cỡ")

        // Kéo quá cỡ nhỏ nhất thì dừng ở 1100, viền trái đứng yên.
        drag(from: CGVector(dx: 1, dy: 0.5), inset: CGVector(dx: -5, dy: 0), by: CGVector(dx: -400, dy: 0))
        f.size.width = 1100
        assertFrame(f, "kẹp cỡ nhỏ nhất")
    }

    /// UI-J-040
    func testLayoutEnglish() throws { try sweep(language: "en") }

    /// UI-J-041
    func testLayoutVietnamese() throws { try sweep(language: "vi") }
}

extension BIProTestCase {
    /// Kéo góc dưới phải để cửa sổ có cỡ `size` (macOS giữ trong màn hình và không nhỏ hơn cỡ tối thiểu).
    func resizeMainWindow(to size: CGSize) {
        let window = app.windows.firstMatch
        let frame = window.frame
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -1, dy: -1))
        corner.click(forDuration: 0.3, thenDragTo: corner.withOffset(CGVector(dx: size.width - frame.width, dy: size.height - frame.height)))
        _ = waitFor(Timeouts.quick) { abs(window.frame.width - size.width) < 12 }
    }

    /// Đưa cửa sổ về góc trên trái bằng cách kéo thanh tiêu đề (để có chỗ phóng to).
    func moveMainWindowToTopLeft() {
        let window = app.windows.firstMatch
        let frame = window.frame
        let grip = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.width * 0.27, dy: 14))
        grip.click(forDuration: 0.2, thenDragTo: grip.withOffset(CGVector(dx: 8 - frame.minX, dy: 40 - frame.minY)))
    }
}
