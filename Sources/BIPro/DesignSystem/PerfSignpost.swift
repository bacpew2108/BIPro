import Foundation
import os

/// Phase I, US9: signpost đo kéo di chuyển và đổi cỡ visual (`docs/ui-test/PERFORMANCE.md`). Không có trình ghi (XCTest,
/// Instruments) thì `OSSignposter` gần như không tốn gì; không đổi hành vi.
@MainActor
enum PerfSignpost {
    static let signposter = OSSignposter(subsystem: "local.bipro.app", category: "UITestPerf")
    private static var frame: OSSignpostIntervalState?

    /// Một sự kiện kéo. `visual.drag.update`: phần `work` (tính khung tạm). `visual.drag.frame`: từ lúc nhận sự kiện tới khi
    /// main thread sắp nghỉ, tức SwiftUI đã bố cục, vẽ và Core Animation đã commit (nhiều sự kiện dồn trong một vòng thì gộp một khoảng).
    static func dragEvent(_ work: () -> Void) {
        beginFrame()
        let state = signposter.beginInterval("visual.drag.update")
        work()
        signposter.endInterval("visual.drag.update", state)
    }

    /// Đánh dấu một lần dựng lại khung của visual trên canvas (để đối chiếu trong Instruments).
    static func redraw() {
        signposter.emitEvent("visual.redraw")
    }

    private static func beginFrame() {
        guard signposter.isEnabled, frame == nil else { return }
        frame = signposter.beginInterval("visual.drag.frame")
        // Thứ tự lớn nhất: chạy sau observer commit của Core Animation.
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, CFIndex.max) { _, _ in
            MainActor.assumeIsolated {
                if let state = frame { signposter.endInterval("visual.drag.frame", state) }
                frame = nil
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }
}
