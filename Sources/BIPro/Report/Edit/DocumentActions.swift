import AppKit
import PBIXKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Hộp thoại

enum Alerts {
    /// Hiện hộp thoại và trả về chỉ số nút bấm (0 là nút đầu). `id`: mã cho UI test, cửa sổ là `id`, nút thứ i là `id.<buttonIDs[i]>`.
    @MainActor
    static func ask(_ title: String, _ detail: String, buttons: [String], style: NSAlert.Style = .warning,
                    id: String? = nil, buttonIDs: [String] = []) -> Int {
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = title
        alert.informativeText = detail
        for (i, button) in buttons.enumerated() {
            let added = alert.addButton(withTitle: button)
            if let id, i < buttonIDs.count { added.setAccessibilityIdentifier("\(id).\(buttonIDs[i])") }
        }
        if let id { alert.window.setAccessibilityIdentifier(id) }
        return alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }
}

// MARK: - Lưu

extension DocumentState {
    /// Lưu vào file đang mở. File dưới `~/Downloads` (bản gốc chỉ đọc) hoặc không có đường dẫn thì chuyển sang
    /// Lưu thành. Trả `true` khi không còn thay đổi chưa lưu (đã lưu, hoặc không có gì để lưu).
    @discardableResult
    func save() -> Bool {
        // Tài liệu mới (T077): lần lưu đầu luôn hỏi nơi lưu, kể cả khi chưa sửa gì; không ghi vào bản tạm.
        if isUntitled { return saveAs() }
        if pbipProjectURL != nil { return saveAttachedProject() }
        guard layout.needsSave else { return true }
        guard let url = fileURL else { return saveAs() }
        if DocumentSaver.isReadOnlyOriginal(url, roots: DocumentSaver.defaultReadOnlyRoots()) {
            let choice = Alerts.ask(bi("File trong Downloads là bản gốc, chỉ đọc", "The file in Downloads is the original and read-only"),
                                    bi("BI Pro không ghi vào file gốc ở Downloads. Hãy lưu thành bản mới ở nơi khác (ví dụ Desktop hoặc Documents).", "BI Pro doesn't write to the original file in Downloads. Save a new copy elsewhere (for example Desktop or Documents)."),
                                    buttons: [bi("Lưu thành…", "Save as…"), bi("Huỷ", "Cancel")], style: .informational)
            return choice == 0 ? saveAs() : false
        }
        return write(to: url, expectedStamp: openedStamp)
    }

    /// Hộp thoại Lưu thành rồi ghi bản mới, mở nó trong cửa sổ mới và đóng cửa sổ này.
    @discardableResult
    func saveAs() -> Bool {
        guard let source = fileURL else {
            _ = Alerts.ask(bi("Không lưu được", "Couldn't save"), bi("Báo cáo này không có file nguồn để lưu thành bản mới.", "This report has no source file to save a new copy from."), buttons: [bi("Đóng", "Close")], style: .critical)
            return false
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pbix]
        panel.canCreateDirectories = true
        let defaults = saveAsDefaults
        panel.nameFieldStringValue = defaults.name
        // FR-011: chọn kiểu tệp (.pbix / .pbit / .pbip) như hộp "Save as type" của Desktop. Tài liệu mới chỉ lưu được .pbix.
        let formatPicker = isUntitled ? nil : SaveFormatAccessory(panel: panel)
        panel.accessoryView = formatPicker?.view
        panel.directoryURL = defaults.directory
        panel.message = isUntitled ? bi("Lưu báo cáo mới", "Save new report") : bi("Lưu bản sao đã sửa của báo cáo", "Save the edited copy of the report")
        guard panel.runModal() == .OK, let destination = panel.url else { return false }
        // Bản làm việc của dự án `.pbip` nằm trong thư mục tạm, bị xoá khi đóng cửa sổ: không bao giờ lưu vào đó.
        guard !Self.isWorkingFolder(destination) else {
            _ = Alerts.ask(bi("Không lưu được", "Couldn't save"), bi("Hãy chọn một thư mục khác thư mục tạm của dự án đang mở.", "Choose a folder other than the temporary folder of the open project."), buttons: [bi("Đóng", "Close")], style: .critical)
            return false
        }
        if let format = formatPicker?.format, format != .pbix { return saveAs(format, to: destination) }
        if isUntitled {
            // Hộp thoại hệ thống đã hỏi khi trùng tên file có sẵn; không bao giờ ghi vào chính bản tạm.
            guard !UntitledDocuments.isUntitled(destination) else {
                _ = Alerts.ask(bi("Không lưu được", "Couldn't save"), bi("Hãy chọn một thư mục khác thư mục tạm của tài liệu mới.", "Choose a folder other than the temporary folder of new documents."), buttons: [bi("Đóng", "Close")], style: .critical)
                return false
            }
            do {
                try DocumentSaver.saveUntitled(editor: layout, source: source, to: destination)
            } catch {
                _ = Alerts.ask(bi("Không lưu được", "Couldn't save"), "\(error)", buttons: [bi("Đóng", "Close")], style: .critical)
                return false
            }
            NSDocumentController.shared.openDocument(withContentsOf: destination, display: true) { _, _, _ in }
            window?.close()
            UntitledDocuments.discard(source)
            return true
        }
        let sameFile = destination.standardizedFileURL == source.standardizedFileURL
        guard write(to: destination, expectedStamp: openedStamp) else { return false }
        if !sameFile {
            NSDocumentController.shared.openDocument(withContentsOf: destination, display: true) { _, _, _ in }
            window?.close()
        }
        return true
    }

    /// ⌘S khi gắn dự án `.pbip`: ghi về thư mục dự án (FR-011). Dự án trong thư mục chỉ đọc thì chuyển sang Lưu thành.
    private func saveAttachedProject() -> Bool {
        guard let url = pbipProjectURL else { return false }
        if DocumentSaver.isReadOnlyOriginal(url, roots: DocumentSaver.defaultReadOnlyRoots()) {
            let choice = Alerts.ask(bi("Dự án trong Downloads là bản gốc, chỉ đọc", "The project in Downloads is the original and read-only"),
                                    bi("BI Pro không ghi vào bản gốc ở Downloads. Hãy lưu thành bản mới ở nơi khác.", "BI Pro doesn't write to the original in Downloads. Save a new copy elsewhere."),
                                    buttons: [bi("Lưu thành…", "Save as…"), bi("Huỷ", "Cancel")], style: .informational)
            return choice == 0 ? saveAs() : false
        }
        do {
            try saveToPBIPProject()
            Self.showPBIPRewrittenFiles(pbip.lastRewritten)
            return true
        } catch PBIPSaveError.externalChanges {
            // Thư mục dự án đã đổi bên ngoài: không ghi đè lặng lẽ (review 2026-12-08 #6).
            switch Alerts.ask(bi("Dự án đã thay đổi bên ngoài BI Pro", "The project changed outside BI Pro"),
                              bi("Lưu bây giờ sẽ ghi đè các thay đổi đó bằng nội dung đang mở trong BI Pro.",
                                 "Saving now replaces those changes with what's open in BI Pro."),
                              buttons: [bi("Ghi đè", "Overwrite"), bi("Áp dụng thay đổi bên ngoài", "Apply external changes"), bi("Huỷ", "Cancel")],
                              style: .warning, id: AXID.pbipSaveConflict, buttonIDs: ["overwrite", "apply", "cancel"]) {
            case 0:
                do {
                    try saveToPBIPProject(overwritingExternalChanges: true)
                    Self.showPBIPRewrittenFiles(pbip.lastRewritten)
                    return true
                } catch {
                    _ = Alerts.ask(bi("Không lưu được dự án", "Couldn't save the project"), "\(error)", buttons: [bi("Đóng", "Close")], style: .critical)
                    return false
                }
            case 1:
                Task { await applyExternalPBIPChanges() }
                return false
            default:
                return false
            }
        } catch {
            _ = Alerts.ask(bi("Không lưu được dự án", "Couldn't save the project"), "\(error)", buttons: [bi("Đóng", "Close")], style: .critical)
            return false
        }
    }

    /// Lưu thành `.pbit` hoặc `.pbip`. `.pbip` từ tài liệu thường: ghi dự án rồi mở dự án trong cửa sổ mới (tài liệu chuyển sang
    /// gắn dự án) và đóng cửa sổ này, như Lưu thành `.pbix`.
    private func saveAs(_ format: SaveFormat, to destination: URL) -> Bool {
        let wasAttached = pbipProjectURL != nil
        do {
            try write(as: format, to: destination)
        } catch {
            _ = Alerts.ask(bi("Không lưu được", "Couldn't save"), "\(error)", buttons: [bi("Đóng", "Close")], style: .critical)
            return false
        }
        if format == .pbip { Self.showPBIPRewrittenFiles(pbip.lastRewritten) }
        if format == .pbip, !wasAttached {
            layout.markSaved()
            NSDocumentController.shared.openDocument(withContentsOf: destination, display: true) { _, _, _ in }
            window?.close()
        }
        AccessibilityAnnouncer.announce(trf(.a11yAnnouncementExportedFormat, destination.lastPathComponent))
        return true
    }

    /// Thư mục và tên gợi ý cho Lưu thành. Tài liệu gắn dự án: thư mục chứa `.pbip` (không phải thư mục tạm của bản làm việc).
    var saveAsDefaults: (directory: URL, name: String) {
        let desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        if let project = pbipProjectURL {
            let readOnly = DocumentSaver.isReadOnlyOriginal(project, roots: DocumentSaver.defaultReadOnlyRoots())
            return (readOnly ? desktop : project.deletingLastPathComponent(), project.deletingPathExtension().lastPathComponent + ".pbix")
        }
        guard let source = fileURL else { return (desktop, "Untitled.pbix") }
        let readOnly = DocumentSaver.isReadOnlyOriginal(source, roots: DocumentSaver.defaultReadOnlyRoots())
        return (readOnly || isUntitled || Self.isWorkingFolder(source) ? desktop : source.deletingLastPathComponent(), source.lastPathComponent)
    }

    /// Đường dẫn nằm trong thư mục tạm chứa bản làm việc của dự án `.pbip`.
    static func isWorkingFolder(_ url: URL) -> Bool { PBIPOpener.isWorkingCopy(url) }

    /// Tài liệu tạo bằng "File → Mới" chưa lưu lần nào.
    var isUntitled: Bool { UntitledDocuments.isUntitled(fileURL) }

    private func write(to destination: URL, expectedStamp: FileStamp?) -> Bool {
        guard let source = fileURL else { return false }
        do {
            let outcome = try DocumentSaver.save(editor: layout, source: source, to: destination, expectedStamp: expectedStamp)
            if destination.standardizedFileURL == source.standardizedFileURL { openedStamp = outcome.newStamp }
            AccessibilityAnnouncer.announce(trf(.a11yAnnouncementSavedFormat, destination.lastPathComponent))
            return true
        } catch SaveError.modifiedExternally {
            // File đã bị chương trình khác đổi: cho chọn.
            switch Alerts.ask(bi("File đã bị thay đổi bởi chương trình khác", "The file was changed by another program"),
                              bi("Nếu ghi, các thay đổi bố cục của bạn được áp lên file hiện tại trên đĩa (phần khác của file giữ nguyên như đang có).", "If you save, your layout changes are applied to the file currently on disk (the rest of the file stays as it is)."),
                              buttons: ["Ghi", bi("Lưu thành…", "Save as…"), bi("Huỷ", "Cancel")]) {
            case 0:
                return write(to: destination, expectedStamp: nil)
            case 1:
                return saveAs()
            default:
                return false
            }
        } catch let error as SaveError {
            if case .readOnlyOriginal = error {
                let choice = Alerts.ask(bi("File trong Downloads là bản gốc, chỉ đọc", "The file in Downloads is the original and read-only"), "\(error)", buttons: [bi("Lưu thành…", "Save as…"), bi("Huỷ", "Cancel")], style: .informational)
                return choice == 0 ? saveAs() : false
            }
            if case .writeFailed = error {
                // Không ghi được vào vị trí này (chỉ đọc, hết chỗ…): cho lưu thành bản mới ở nơi khác.
                let choice = Alerts.ask(bi("Không ghi được vào vị trí này", "Can't write to this location"), "\(error)", buttons: [bi("Lưu thành…", "Save as…"), bi("Đóng", "Close")], style: .critical)
                return choice == 0 ? saveAs() : false
            }
            _ = Alerts.ask(bi("Không lưu được", "Couldn't save"), "\(error)", buttons: [bi("Đóng", "Close")], style: .critical)
            return false
        } catch {
            _ = Alerts.ask(bi("Không lưu được", "Couldn't save"), error.localizedDescription, buttons: [bi("Đóng", "Close")], style: .critical)
            return false
        }
    }

    /// Hỏi lưu khi còn thay đổi chưa lưu. Trả `true` nếu được phép đóng (đã lưu hoặc người dùng chọn không lưu).
    func confirmClose() -> Bool {
        guard layout.isDirty else { return true }
        switch Alerts.ask(biN("Lưu thay đổi trong “\(fileName)”?", "Save changes to “\(fileName)”?"),
                          bi("Bố cục đã sửa sẽ mất nếu bạn không lưu.", "Your layout edits will be lost if you don't save."), buttons: [bi("Lưu", "Save"), bi("Không lưu", "Don't save"), bi("Huỷ", "Cancel")]) {
        case 0: return save()
        case 1: return true
        default: return false
        }
    }
}

// MARK: - Chọn kiểu tệp trong hộp Lưu thành

/// Ô chọn kiểu tệp gắn vào `NSSavePanel`; đổi kiểu thì đổi đuôi tên tệp và kiểu cho phép.
@MainActor
final class SaveFormatAccessory: NSObject {
    let view: NSView
    private let popup: NSPopUpButton
    private weak var panel: NSSavePanel?
    private(set) var format: SaveFormat = .pbix

    init(panel: NSSavePanel) {
        self.panel = panel
        popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.addItems(withTitles: SaveFormat.allCases.map(\.label))
        popup.setAccessibilityIdentifier("bipro.saveAs.format")
        let label = NSTextField(labelWithString: bi("Kiểu tệp:", "Save as type:"))
        let stack = NSStackView(views: [label, popup])
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        view = stack
        super.init()
        popup.target = self
        popup.action = #selector(changed)
    }

    @objc private func changed() {
        format = SaveFormat.allCases[max(0, popup.indexOfSelectedItem)]
        guard let panel else { return }
        let type: UTType = switch format {
        case .pbix: .pbix
        case .pbit: .pbit
        case .pbip: .pbip
        }
        panel.allowedContentTypes = [type]
        let base = (panel.nameFieldStringValue as NSString).deletingPathExtension
        panel.nameFieldStringValue = "\(base).\(format.rawValue)"
    }
}

// MARK: - Danh sách tài liệu đang mở (để hỏi lưu khi thoát)

@MainActor
final class DocumentRegistry {
    static let shared = DocumentRegistry()
    private var boxes: [WeakBox] = []

    private struct WeakBox { weak var state: DocumentState? }

    func add(_ state: DocumentState) {
        boxes.removeAll { $0.state == nil }
        boxes.append(WeakBox(state: state))
    }

    var dirtyDocuments: [DocumentState] { boxes.compactMap(\.state).filter { $0.layout.isDirty } }
}

// MARK: - Theo dõi mở tài liệu lúc khởi động

/// Ghi nhận ứng dụng đã bắt đầu mở ít nhất một tài liệu (để tránh mở thêm cửa sổ trống thừa khi khởi động kèm file `.pbix`).
enum DocumentOpenTracker {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var opened = false

    static var hasStartedOpening: Bool {
        lock.lock()
        defer { lock.unlock() }
        return opened
    }

    static func markOpened() {
        lock.lock()
        opened = true
        lock.unlock()
        DispatchQueue.main.async { NotificationCenter.default.post(name: .biproDocumentOpened, object: nil) }
    }

    static func resetForTesting() {
        lock.lock()
        opened = false
        lock.unlock()
    }
}

/// Quyết định tự mở tài liệu trống khi khởi động app trực tiếp (không kèm `.pbix`) hoặc bấm lại biểu tượng trên Dock lúc không có cửa sổ nào.
enum AppLaunchPolicy {
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    static func shouldOpenUntitledOnLaunch(
        isDefaultLaunch: Bool,
        hasStartedOpening: Bool,
        openDocumentsCount: Int,
        hasVisibleWindow: Bool,
        isRunningTests: Bool = isRunningTests
    ) -> Bool {
        !isRunningTests && isDefaultLaunch && !hasStartedOpening && openDocumentsCount == 0 && !hasVisibleWindow
    }

    static func shouldOpenUntitledOnReopen(
        hasVisibleWindowsFlag: Bool,
        openDocumentsCount: Int,
        hasVisibleWindow: Bool,
        isRunningTests: Bool = isRunningTests
    ) -> Bool {
        !isRunningTests && !hasVisibleWindowsFlag && openDocumentsCount == 0 && !hasVisibleWindow
    }

    @MainActor
    static func hasVisiblePrimaryWindow(in windows: [NSWindow]? = nil) -> Bool {
        let list = windows ?? NSApp.windows
        return list.contains { $0.isVisible && ($0.canBecomeMain || $0 is NSOpenPanel) }
    }
}

// MARK: - Uỷ quyền ứng dụng: khởi động cửa sổ mặc định & hỏi lưu khi thoát

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let isDefaultLaunch = (notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? NSNumber)?.boolValue ?? true
        MainActor.assumeIsolated {
            AppPreferences.shared.applyAppearance()
            // `DocumentGroup(viewing:)` không tự mở cửa sổ khi chạy app trực tiếp, nên app tự hiện màn hình Khởi động.
            // `launchIsDefaultUserInfoKey` KHÔNG đủ tin: macOS đôi khi báo `false` dù không có tệp nào (bấm đôi app lúc có trạng thái
            // cửa sổ cũ…), khi đó app chạy mà không có cửa sổ cho tới khi bấm Dock. Vì vậy kiểm hai lần: sớm nếu là khởi động mặc định,
            // và lần chốt sau 1,5 giây cho mọi trường hợp (không tài liệu, không cửa sổ, chưa có tệp nào đang mở thì mới hiện).
            @MainActor func check(treatAsDefault: Bool) {
                let openCount = NSDocumentController.shared.documents.count
                let visible = AppLaunchPolicy.hasVisiblePrimaryWindow()
                if AppLaunchPolicy.shouldOpenUntitledOnLaunch(
                    isDefaultLaunch: treatAsDefault,
                    hasStartedOpening: DocumentOpenTracker.hasStartedOpening,
                    openDocumentsCount: openCount,
                    hasVisibleWindow: visible
                ) {
                    UntitledDocuments.showStartScreen()
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { MainActor.assumeIsolated { check(treatAsDefault: isDefaultLaunch) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { MainActor.assumeIsolated { check(treatAsDefault: true) } }
        }
    }

    /// Không để AppKit tự mở "Không tên.pbix": khi chạy trực tiếp app hiện màn hình Khởi động (như Power BI Desktop) rồi người dùng chọn.
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        guard !AppLaunchPolicy.isRunningTests else { return false }
        MainActor.assumeIsolated {
            UntitledDocuments.showStartScreen()
        }
        return true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated {
            let openCount = NSDocumentController.shared.documents.count
            let visible = AppLaunchPolicy.hasVisiblePrimaryWindow()
            if AppLaunchPolicy.shouldOpenUntitledOnReopen(
                hasVisibleWindowsFlag: flag,
                openDocumentsCount: openCount,
                hasVisibleWindow: visible
            ) {
                UntitledDocuments.showStartScreen()
                return false
            }
            return true
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            for document in DocumentRegistry.shared.dirtyDocuments {
                document.window?.makeKeyAndOrderFront(nil)
                if !document.confirmClose() { return .terminateCancel }
            }
            return .terminateNow
        }
    }
}

// MARK: - Cửa sổ

/// Chặn đóng cửa sổ khi còn thay đổi chưa lưu. Mọi selector khác chuyển cho uỷ quyền gốc của SwiftUI.
final class WindowCloseGuard: NSObject, NSWindowDelegate {
    weak var original: NSWindowDelegate?
    weak var state: DocumentState?
    private var closing = false

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if closing { return original?.windowShouldClose?(sender) ?? true }
        guard let state else { return original?.windowShouldClose?(sender) ?? true }
        let allowed = MainActor.assumeIsolated { state.confirmClose() }
        if allowed {
            closing = true
            return original?.windowShouldClose?(sender) ?? true
        }
        return false
    }

    /// Ô Build pane, luật ô và tương tác đọc sổ gói chung: cửa sổ nào được dùng thì nạp lại gói của tài liệu đó (hai báo cáo
    /// có thể nhúng hai phiên bản cùng guid).
    func windowDidBecomeKey(_ notification: Notification) {
        if let state { MainActor.assumeIsolated { CustomVisualRegistry.register(state.layout.knownCustomVisuals.values) } }
        original?.windowDidBecomeKey?(notification)
    }

    override func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || (original?.responds(to: aSelector) ?? false)
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let original, original.responds(to: aSelector) { return original }
        return super.forwardingTarget(for: aSelector)
    }
}

/// Nối tài liệu với cửa sổ của nó: chấm "chưa lưu", hỏi khi đóng, và giữ tham chiếu cửa sổ.
struct DocumentWindowBridge: NSViewRepresentable {
    let state: DocumentState
    let isDirty: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let state = state, isDirty = isDirty
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window else { return }
            window.isDocumentEdited = isDirty
            state.window = window
            if !(window.delegate is WindowCloseGuard) {
                let guardian = WindowCloseGuard()
                guardian.original = window.delegate
                guardian.state = state
                window.delegate = guardian
                objc_setAssociatedObject(window, &DocumentWindowBridge.guardKey, guardian, .OBJC_ASSOCIATION_RETAIN)
            }
        }
    }

    nonisolated(unsafe) private static var guardKey: UInt8 = 0
}

// MARK: - Lệnh menu Lưu

struct SaveCommands: Commands {
    @FocusedValue(\.documentState) private var state

    var body: some Commands {
        // Thay nhóm `.saveItem` làm mất mục "Mở gần đây" của hệ thống, nên dựng lại bằng danh sách riêng.
        // Không được chạm `NSDocumentController.shared` ở đây: nó chạy trước khi SwiftUI dựng bộ điều khiển tài liệu
        // của nó và làm app sập lúc khởi động.
        // Nhóm "New/Open" mặc định của DocumentGroup chỉ xem có mục "New" không dùng được: thay bằng "Mới" (tài liệu trống, T077) và "Mở…".
        CommandGroup(replacing: .newItem) {
            Button(tr(.menuNew)) { UntitledDocuments.openNew() }
                .keyboardShortcut("n", modifiers: .command)
            Button(tr(.menuOpen)) { NSDocumentController.shared.openDocument(nil) }
                .keyboardShortcut("o", modifiers: .command)
        }
        CommandGroup(after: .newItem) {
            Menu(tr(.menuOpenRecent)) {
                ForEach(RecentFiles.urls, id: \.self) { url in
                    Button(url.lastPathComponent) {
                        NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in }
                    }
                }
                Divider()
                Button(tr(.menuClearRecent)) { RecentFiles.clear() }
            }
        }
        CommandGroup(replacing: .saveItem) {
            Button(tr(.menuClose)) { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: .command)
            Divider()
            Button(tr(.menuSave)) { state?.save() }
                .keyboardShortcut("s", modifiers: .command)
            Button(tr(.menuSaveAs)) { state?.saveAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Divider()
            Menu(tr(.menuExport)) {
                Button(tr(.exportPDFItem)) { state?.openExportSheet(.pdf) }
                    .disabled(state?.pages.isEmpty ?? true)
                Button(tr(.exportPNGItem)) { state?.openExportSheet(.png) }
                    .disabled(state?.page == nil)
                Divider()
                Button(tr(.exportCSVItem)) { state?.exportSelectedVisualToCSV() }
                    .disabled(state?.exportCSVDisabledReason != nil)
            }
            .disabled(state == nil)
            Divider()
            Button(tr(.menuFileOptions)) { state?.showFileOptionsDialog() }
                .disabled(state == nil)
        }
    }
}

/// Danh sách file mở gần đây (tối đa 10), lưu trong UserDefaults.
enum RecentFiles {
    private static let key = "recentFiles"
    private static let limit = 10

    static var urls: [URL] {
        (AppDefaults.store.stringArray(forKey: key) ?? [])
            .filter { FileManager.default.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    static func record(_ url: URL) {
        var paths = (AppDefaults.store.stringArray(forKey: key) ?? []).filter { $0 != url.path }
        paths.insert(url.path, at: 0)
        AppDefaults.store.set(Array(paths.prefix(limit)), forKey: key)
    }

    static func clear() { AppDefaults.store.removeObject(forKey: key) }
}
