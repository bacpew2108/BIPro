import XCTest

/// Ca CỐ Ý TRƯỢT để kiểm báo cáo lỗi có ảnh chụp và tên phần tử (T026, SC-008). Tắt mặc định;
/// bật bằng `TEST_RUNNER_BIPRO_UITEST_DELIBERATE_FAIL=1 xcodebuild test ... -only-testing:BIProUITests/DeliberateFailureTests`.
final class DeliberateFailureTests: BIProTestCase {
    func testMissingElementReportsNameAndScreenshot() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["BIPRO_UITEST_DELIBERATE_FAIL"] == "1", "Ca cố ý trượt: tắt mặc định")
        launchApp()
        _ = require("bipro.does.not.exist", timeout: 3)
    }
}
