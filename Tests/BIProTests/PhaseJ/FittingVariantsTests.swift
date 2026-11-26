import AppKit
import SwiftUI
import Testing
@testable import BIPro

/// Phase J (hồi quy hiệu năng 2026-11-26): Ribbon chỉ dựng **một** phương án co giãn mỗi lần. Dùng `ViewThatFits` với mọi phương án
/// làm dựng Ribbon chậm khoảng 25 lần (≈ 1,8 s một lần ở bản debug), bộ khói UI chậm từ 194 s lên 358 s.
@Suite("PhaseJ — Chọn phương án co giãn", .serialized)
@MainActor struct FittingVariantsTests {
    @Test("Chọn phương án rộng nhất chưa đo hoặc vừa bề ngang; chưa đo bề ngang thì phương án đầu")
    func choose() {
        typealias V = FittingVariants<EmptyView>
        #expect(V.choose(count: 4, widths: [:], available: 0) == 0)
        #expect(V.choose(count: 4, widths: [:], available: 1000) == 0)
        #expect(V.choose(count: 4, widths: [0: 1400], available: 1000) == 1)
        #expect(V.choose(count: 4, widths: [0: 1400, 1: 1100, 2: 990], available: 1000) == 2)
        #expect(V.choose(count: 4, widths: [0: 1400, 1: 1100, 2: 990], available: 1500) == 0)
        #expect(V.choose(count: 3, widths: [0: 1400, 1: 1300, 2: 1200], available: 1000) == 2)
    }

    @Test("Dựng Ribbon chính 10 lần ở cửa sổ hẹp không quá 6 s (bản dựng mọi phương án mất gần 20 s)")
    func ribbonBuildIsCheap() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("phasej-perf-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try UntitledDocuments.create(root: root)
        let state = DocumentState(workspace: try Workspace(data: Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        let elapsed = ContinuousClock().measure {
            for _ in 0..<10 {
                let host = NSHostingView(rootView: RibbonView(state: state).frame(width: 1100))
                host.frame = NSRect(x: 0, y: 0, width: 1100, height: 160)
                host.layoutSubtreeIfNeeded()
                _ = host.fittingSize
            }
        }
        #expect(elapsed < .seconds(6), "10 lần dựng mất \(elapsed)")
    }
}
