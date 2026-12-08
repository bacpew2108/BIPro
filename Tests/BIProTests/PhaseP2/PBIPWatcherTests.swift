import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T035 (specs/022, research R9, SC-006): theo dõi thay đổi ngoài trong thư mục dự án `.pbip`.
@Suite("Phase P2 — Theo dõi dự án .pbip", .serialized)
@MainActor
struct PBIPWatcherTests {
    static let page = "cvproj.Report/definition/pages/2b830d99f17c7f1c7d9b/page.json"

    /// Chờ tới khi `condition` đúng hoặc hết `seconds`.
    private func wait(_ seconds: Double, until condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    @Test("Sửa page.json → onChange ≤ 10 s; sửa trong .pbi/ hoặc tệp ẩn → không gọi")
    func reportsVisibleChangesOnly() async throws {
        let root = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop).deletingLastPathComponent().resolvingSymlinksInPath()
        var changed: [[String]] = []
        let watcher = PBIPFileWatcher(rootURL: root, latency: 0.5) { changed.append($0) }
        watcher.start()
        defer { watcher.stop() }
        // Sự kiện của lần chép fixture ngay trước có thể đến muộn: chờ yên rồi mới bắt đầu đếm.
        try await Task.sleep(for: .milliseconds(1500))
        changed.removeAll()

        try Data("{}".utf8).write(to: root.appendingPathComponent("cvproj.SemanticModel/.pbi/editorSettings.json"))
        try Data("x".utf8).write(to: root.appendingPathComponent(".hidden-note"))
        #expect(await wait(2.5) { !changed.isEmpty } == false, "đổi: \(changed)")

        let page = root.appendingPathComponent(Self.page)
        var text = try String(contentsOf: page, encoding: .utf8)
        text = text.replacingOccurrences(of: "\"displayName\":", with: "\"displayName\": \"Ngoài\", \"_old\":")
        try text.write(to: page, atomically: true, encoding: .utf8)
        #expect(await wait(10) { !changed.isEmpty })
        #expect(changed.flatMap { $0 }.contains { $0.hasSuffix("page.json") }, "đổi: \(changed)")
    }

    @Test("Vân tay: chạm tệp không đổi nội dung → bằng; đổi nội dung → khác; bỏ .pbi/ và tệp ẩn")
    func fingerprint() throws {
        let root = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop).deletingLastPathComponent()
        let before = PBIPFingerprint.take(root: root)
        #expect(before.files.keys.contains(Self.page))
        #expect(!before.files.keys.contains { $0.contains("/.pbi/") || $0.hasPrefix(".") || $0.hasSuffix("/.platform") })
        let page = root.appendingPathComponent(Self.page)
        try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: page.path)
        #expect(PBIPFingerprint.take(root: root, previous: before) == before)
        try Data("{}".utf8).write(to: page)
        #expect(PBIPFingerprint.take(root: root, previous: before) != before)
    }

    @Test("Vân tay chỉ gồm tệp của dự án: tệp khác cùng thư mục (README, dự án khác) không làm đổi")
    func fingerprintIgnoresUnrelatedFiles() throws {
        let pbip = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
        let root = pbip.deletingLastPathComponent()
        let scope = PBIPFingerprint.scope(for: try PBIPReader.read(pbipFileURL: pbip), pbipURL: pbip)
        let before = PBIPFingerprint.take(root: root, scope: scope)
        #expect(before.files.keys.contains(Self.page))
        #expect(before.files.keys.contains("cvproj.pbip"))
        try Data("# readme".utf8).write(to: root.appendingPathComponent("README.md"))
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Other.Report"), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: root.appendingPathComponent("Other.Report/x.json"))
        #expect(PBIPFingerprint.take(root: root, previous: before, scope: scope) == before)
        try Data("{}".utf8).write(to: root.appendingPathComponent(Self.page))
        #expect(PBIPFingerprint.take(root: root, previous: before, scope: scope) != before)
    }
}

