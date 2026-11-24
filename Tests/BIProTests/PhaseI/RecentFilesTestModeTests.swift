import Foundation
import Testing
@testable import BIPro

/// Phase I (T010): ở chế độ test app không ghi/đọc Recent của hệ thống (trừ ca BUG-01 bật cờ), để fixture không làm bẩn
/// danh sách của người dùng. Việc loại `Untitled` khỏi Recent ở chế độ thường là BUG-01 (T035), không phải ở đây.
@Suite("PhaseI — Recent ở chế độ test")
struct RecentFilesTestModeTests {
    private let testEnv = [AppDefaults.suiteEnvKey: "bipro.uitest.x"]

    @Test("Chế độ thường: luôn dùng Recent hệ thống")
    func normalModeUsesSystemRecents() {
        #expect(AppDefaults.recentSystemEnabled(environment: [:], argumentDomain: [:]))
        #expect(AppDefaults.recentSystemEnabled(environment: [:], argumentDomain: ["bipro.uitest.recentSystem": "NO"]))
    }

    @Test("Chế độ test: mặc định tắt Recent hệ thống")
    func testModeDisablesSystemRecentsByDefault() {
        #expect(AppDefaults.recentSystemEnabled(environment: testEnv, argumentDomain: [:]) == false)
        #expect(AppDefaults.recentSystemEnabled(environment: testEnv, argumentDomain: ["bipro.uitest.recentSystem": "NO"]) == false)
    }

    @Test("Chế độ test + cờ -bipro.uitest.recentSystem YES: bật lại Recent hệ thống (chỉ ca BUG-01)")
    func flagReenablesSystemRecents() {
        #expect(AppDefaults.recentSystemEnabled(environment: testEnv, argumentDomain: ["bipro.uitest.recentSystem": "YES"]))
        #expect(AppDefaults.recentSystemEnabled(environment: testEnv, argumentDomain: ["bipro.uitest.recentSystem": true]))
    }

    @Test("Gộp danh sách: Recent hệ thống bị bỏ khi tắt, gộp và khử trùng khi bật")
    func mergeHonoursSystemFlag() {
        let a = URL(fileURLWithPath: "/tmp/a.pbix"), b = URL(fileURLWithPath: "/tmp/b.pbix")
        let off = RecentFileEntry.merge(system: [a, b], app: [b], includeSystem: false)
        #expect(off.map(\.url) == [b])
        let on = RecentFileEntry.merge(system: [a, b], app: [b], includeSystem: true)
        #expect(on.map(\.url) == [a, b])   // không trùng, giữ thứ tự: hệ thống trước rồi tới app
    }
}
