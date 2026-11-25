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

/// BUG-01: `NSDocumentController` tự ghi mọi tài liệu mở qua nó vào "Open Recent" của hệ thống, kể cả tài liệu tạm chưa lưu
/// (`UntitledDocuments`). Bọc hai phương thức ghi để bỏ qua riêng tài liệu tạm, giữ nguyên hành vi với mọi tệp khác.
/// Cài ở chế độ thường và ở ca BUG-01 (cờ `recentSystem`); chế độ test mặc định đã chặn hẳn bằng `UITestRecentGuard`.
enum UntitledRecentGuard {
    static func installIfNeeded() {
        if AppDefaults.isUITestMode, !AppDefaults.recentSystemEnabled { return }

        let urlSelector = #selector(NSDocumentController.noteNewRecentDocumentURL(_:))
        if let method = class_getInstanceMethod(NSDocumentController.self, urlSelector) {
            typealias Original = @convention(c) (AnyObject, Selector, URL) -> Void
            let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
            let block: @convention(block) (AnyObject, URL) -> Void = { controller, url in
                if UntitledDocuments.isUntitled(url) { return }
                original(controller, urlSelector, url)
            }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }

        let documentSelector = #selector(NSDocumentController.noteNewRecentDocument(_:))
        if let method = class_getInstanceMethod(NSDocumentController.self, documentSelector) {
            typealias Original = @convention(c) (AnyObject, Selector, NSDocument) -> Void
            let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
            let block: @convention(block) (AnyObject, NSDocument) -> Void = { controller, document in
                if UntitledDocuments.isUntitled(document.fileURL) { return }
                original(controller, documentSelector, document)
            }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
    }
}
