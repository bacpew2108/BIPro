import XCTest

/// UI-REG-001 (BUG-01): tài liệu "Untitled.pbix" tạm chưa lưu không được hiện trong danh sách Recent.
/// Chạy với `-bipro.uitest.recentSystem YES` để Recent hệ thống bật lại và tái hiện lỗi thật (`contracts/test-mode.md`).
final class Bug01RecentTests: BIProTestCase {
    func testUnsavedUntitledIsNotListedInBackstageRecent() throws {
        launchApp(LaunchOptions(recentSystem: true))
        require(IDs.startCard("blank")).click()
        XCTAssertTrue(app.windows.matching(NSPredicate(format: "title CONTAINS 'Untitled'")).firstMatch.waitUntilExists(Timeouts.ui),
                      "Không mở được tài liệu mới chưa lưu")

        let fileTab = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'File'")).firstMatch
        XCTAssertTrue(fileTab.waitUntilExists(Timeouts.ui), "Không thấy tab File của Ribbon")
        fileTab.click()
        require(IDs.backstageItem("home")).click()

        let list = require(IDs.backstageRecentList)
        let names = list.descendants(matching: .any).allElementsBoundByIndex.map { $0.label }.filter { !$0.isEmpty }
        XCTAssertFalse(names.contains(where: { $0.contains("Untitled") }),
                       "Recent còn liệt kê tài liệu tạm chưa lưu: \(names.filter { $0.contains("Untitled") })")
    }
}
