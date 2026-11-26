import XCTest

/// Phase J, US6 (`specs/018-j-chinh-giao-dien`): ở cửa sổ nhỏ nhất, cỡ vừa và toàn màn hình, trong 5 không gian làm việc và hai
/// ngôn ngữ, nút Ribbon không đè nhau, không tràn khỏi bảng Ribbon, thanh tiêu đề không chồng. Ảnh chụp lưu để người dùng duyệt.
/// Mã ca (ledger: window-layout-sizes): UI-J-040 (tiếng Anh), UI-J-041 (tiếng Việt).
final class PhaseJWindowLayoutTests: BIProTestCase {
    private var window: XCUIElement { app.windows.firstMatch }

    /// Kéo góc dưới phải để cửa sổ có cỡ `size` (macOS giữ trong màn hình và không nhỏ hơn cỡ tối thiểu).
    private func resize(to size: CGSize) {
        let frame = window.frame
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -1, dy: -1))
        corner.click(forDuration: 0.3, thenDragTo: corner.withOffset(CGVector(dx: size.width - frame.width, dy: size.height - frame.height)))
        _ = waitFor(Timeouts.quick) { abs(self.window.frame.width - size.width) < 12 }
    }

    /// Đưa cửa sổ về góc trên trái bằng cách kéo thanh tiêu đề (để có chỗ phóng to).
    private func moveToTopLeft() {
        let frame = window.frame
        let grip = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.width * 0.27, dy: 14))
        grip.click(forDuration: 0.2, thenDragTo: grip.withOffset(CGVector(dx: 8 - frame.minX, dy: 40 - frame.minY)))
    }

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
        moveToTopLeft()
        for (name, size) in [("1100", CGSize(width: 1100, height: 680)), ("1440", CGSize(width: 1440, height: 900))] {
            require(IDs.rail("report")).click()
            resize(to: size)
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

    /// UI-J-040
    func testLayoutEnglish() throws { try sweep(language: "en") }

    /// UI-J-041
    func testLayoutVietnamese() throws { try sweep(language: "vi") }
}
