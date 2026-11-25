import XCTest

/// Thao tác dẫn hướng dùng chung của các luồng (Phase I, Phase 7).
extension BIProTestCase {
    /// Mở app từ Màn hình Khởi động, bấm Blank report và chờ cửa sổ tài liệu (`bipro.window.main`).
    @discardableResult
    func openBlankReport(_ options: LaunchOptions = LaunchOptions()) -> XCUIElement {
        launchApp(options)
        require(IDs.startCard("blank")).click()
        return require(IDs.windowMain)
    }

    /// Mở bản sao Nhom6 bằng tham số dòng lệnh và chờ báo cáo nạp xong (có thẻ KPI "Tổng khách hàng").
    @discardableResult
    func openNhom6(_ options: LaunchOptions = LaunchOptions()) throws -> XCUIElement {
        var opts = options
        opts.openFile = try Fixtures.nhom6(in: launcher.workDir)
        launchApp(opts)
        let window = require(IDs.windowMain, timeout: Timeouts.load)
        XCTAssertNotNil(visual(labelPrefix: "Card: Tổng khách hàng"), "Báo cáo Nhom6 chưa nạp xong")
        return window
    }

    /// Bấm tab File của Ribbon (mở Backstage).
    func openBackstage() {
        let fileTab = element(IDs.ribbonTab("file"))
        XCTAssertTrue(fileTab.waitUntilExists(Timeouts.ui), "Không thấy tab File")
        fileTab.click()
        _ = require(IDs.backstageItem("home"))
    }
}
