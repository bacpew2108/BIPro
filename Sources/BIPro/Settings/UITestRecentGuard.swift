import AppKit
import ObjectiveC

/// Chế độ test (Phase I, `contracts/test-mode.md`): chặn việc ghi tài liệu vào danh sách "Recent" của hệ thống, để các
/// fixture UI test không làm bẩn danh sách của người dùng. Chỉ chạy khi `BIPRO_UITEST_SUITE` có giá trị và không có cờ
/// `-bipro.uitest.recentSystem YES`; app bình thường không bị ảnh hưởng.
///
/// `DocumentGroup` của SwiftUI tự dựng bộ điều khiển tài liệu nên không thay được bằng lớp con; ở chế độ test ta thay
/// cài đặt của hai phương thức ghi bằng hàm rỗng. Không chạm `NSDocumentController.shared` (xem `DocumentActions.swift`).
enum UITestRecentGuard {
    static func installIfNeeded() {
        guard AppDefaults.isUITestMode, !AppDefaults.recentSystemEnabled else { return }
        stub(#selector(NSDocumentController.noteNewRecentDocumentURL(_:)),
             imp: imp_implementationWithBlock({ (_: AnyObject, _: URL) in } as @convention(block) (AnyObject, URL) -> Void))
        stub(#selector(NSDocumentController.noteNewRecentDocument(_:)),
             imp: imp_implementationWithBlock({ (_: AnyObject, _: NSDocument) in } as @convention(block) (AnyObject, NSDocument) -> Void))
    }

    private static func stub(_ selector: Selector, imp: IMP) {
        guard let method = class_getInstanceMethod(NSDocumentController.self, selector) else { return }
        method_setImplementation(method, imp)
    }
}
