import XCTest

/// (Dùng thẻ KPI, không dùng biểu đồ thanh: chọn biểu đồ thanh làm app sập, xem NB-001 ở `evidence/new-bugs.md`.)
/// UI-REG-006 (BUG-06, sửa ở `123d28a`): khi kéo tay nắm đổi cỡ, visual phải co/giãn **ngay trong lúc còn giữ chuột**,
/// không đợi thả. Bản cũ chỉ đổi khung viền, còn nội dung (và khung trợ năng của visual) đứng yên tới khi thả.
final class Bug06LiveResizeTests: BIProTestCase {
    func testResizeIsLiveWhileMouseIsHeld() throws {
        let file = try Fixtures.nhom6(in: launcher.workDir)
        launchApp(LaunchOptions(openFile: file))
        guard let chart = visual(labelPrefix: "Card: Tổng khách hàng") else { return XCTFail("Không thấy thẻ KPI Tổng khách hàng trong Nhom6") }

        chart.click()                                              // chọn để hiện tay nắm
        let before = stableFrame(of: chart)
        // Tay nắm `se` nằm đúng góc dưới-phải của visual; kéo vào trong (thu nhỏ).
        let corner = chart.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
        let target = corner.withOffset(CGVector(dx: -70, dy: -20))

        let frameDuringHold = EventDriver.dragAndSample(from: corner, to: target, holdAfter: 3, sampleAt: [1.5, 2.0, 2.5]) { chart.frame }
        XCTAssertFalse(frameDuringHold.isEmpty, "Không đọc được khung trong lúc giữ chuột")
        let smallest = frameDuringHold.map { $0.width }.min() ?? before.width
        XCTAssertLessThan(smallest, before.width - 30,
                          "Trong lúc giữ chuột visual chưa co lại (rộng trước \(before.width), đọc được \(frameDuringHold.map(\.width)))")

        // Sau khi thả, kích thước giữ nguyên (không nhảy lại).
        let afterRelease = chart.frame
        XCTAssertLessThan(afterRelease.width, before.width - 30, "Thả chuột xong visual quay lại cỡ cũ: \(afterRelease) so với \(before)")
    }
}
