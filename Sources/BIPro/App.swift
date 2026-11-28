import PBIXKit
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let pbix = UTType(importedAs: "com.microsoft.powerbi.pbix")
}

@main
struct BIProApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    nonisolated static let displayVersion = Bundle.main.object(forInfoDictionaryKey: "BIPRODisplayVersion") as? String ?? "0.3 Beta"

    init() {
        // Thông báo của engine (DAX, M, kết nối, ghi file) theo ngôn ngữ giao diện; mặc định engine là tiếng Việt cho test và CLI.
        EngineLanguage.isEnglish = { appPrefersEnglish() }
        // Chế độ UI test: không ghi tài liệu vào Recent hệ thống (không đổi gì khi chạy bình thường).
        UITestRecentGuard.installIfNeeded()
        UntitledRecentGuard.installIfNeeded()
    }

    var body: some Scene {
        DocumentGroup(viewing: PBIXDocument.self) { file in
            ShellView(state: DocumentState(workspace: file.document.workspace,
                                           fileName: file.fileURL?.lastPathComponent ?? tr(.untitledDocument),
                                           fileURL: file.fileURL))
                .frame(minWidth: 1100, minHeight: 680)
        }
        .commands {
            SaveCommands()
            EditCommands()
            AppHelpCommands()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1600, height: 1000)

        Settings {
            SettingsView(preferences: AppPreferences.shared)
        }
    }
}

struct AppHelpCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(bi("Giới thiệu BI Pro", "About BI Pro")) {
                NSApp.orderFrontStandardAboutPanel(options: [.applicationVersion: BIProApp.displayVersion])
            }
        }
        CommandGroup(after: .help) {
            Button(tr(.menuShowOnboarding)) {
                AppPreferences.shared.requestShowOnboarding()
            }
        }
    }
}

/// Tài liệu cho SwiftUI chỉ để đọc. SwiftUI không được ghi file (nó tự lưu nền vào chính file đang mở, trái Hiến pháp IV):
/// việc lưu do `DocumentSaver` làm, qua lệnh ⌘S và ⇧⌘S ở `SaveCommands`. Mọi trạng thái nằm ở `Workspace` và `LayoutEditor`.
struct PBIXDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pbix] }
    static var writableContentTypes: [UTType] { [] }

    let workspace: Workspace

    init(configuration: ReadConfiguration) throws {
        DocumentOpenTracker.markOpened()
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        workspace = try Workspace(data: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        throw CocoaError(.featureUnsupported)
    }
}
