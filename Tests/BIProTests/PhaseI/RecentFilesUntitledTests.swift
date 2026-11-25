import Foundation
import Testing
@testable import BIPro

/// Phase I (T035, BUG-01): tài liệu "Untitled.pbix" tạm chưa lưu không được hiện trong danh sách Recent
/// (Start Screen, Backstage), dù nguồn là Recent hệ thống hay Recent của app.
@Suite("PhaseI — Recent không có tài liệu tạm")
struct RecentFilesUntitledTests {
    private var untitled: URL {
        UntitledDocuments.root.appendingPathComponent("\(UUID().uuidString)/\(UntitledDocuments.fileName)")
    }

    @Test("Recent hệ thống: bỏ tài liệu tạm, giữ tệp thật")
    func systemSourceDropsUntitled() {
        let real = URL(fileURLWithPath: "/tmp/real.pbix")
        let entries = RecentFileEntry.merge(system: [untitled, real], app: [], includeSystem: true)
        #expect(entries.map(\.url) == [real])
    }

    @Test("Recent của app: bỏ tài liệu tạm")
    func appSourceDropsUntitled() {
        let real = URL(fileURLWithPath: "/tmp/real.pbix")
        let entries = RecentFileEntry.merge(system: [], app: [real, untitled], includeSystem: true)
        #expect(entries.map(\.url) == [real])
    }

    @Test("Tệp thật tên Untitled.pbix ở nơi khác vẫn được giữ")
    func realFileNamedUntitledStays() {
        let saved = URL(fileURLWithPath: "/Users/someone/Documents/\(UntitledDocuments.fileName)")
        let entries = RecentFileEntry.merge(system: [saved], app: [], includeSystem: true)
        #expect(entries.map(\.url) == [saved])
    }
}
