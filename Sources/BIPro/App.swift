import PBIXKit
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let pbix = UTType(importedAs: "com.microsoft.powerbi.pbix")
    /// Mẫu Power BI (đợt 022, research R12).
    static let pbit = UTType(importedAs: "com.microsoft.powerbi.pbit")
    /// Dự án Power BI (đợt 022, T039): tệp `.pbip` là JSON trỏ tới thư mục báo cáo và mô hình bên cạnh.
    static let pbip = UTType(importedAs: "com.microsoft.powerbi.pbip", conformingTo: .json)
}

@main
struct BIProApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    nonisolated static let displayVersion = Bundle.main.object(forInfoDictionaryKey: "BIPRODisplayVersion") as? String ?? "0.5 Beta"

    init() {
        // Thông báo của engine (DAX, M, kết nối, ghi file) theo ngôn ngữ giao diện; mặc định engine là tiếng Việt cho test và CLI.
        EngineLanguage.isEnglish = { appPrefersEnglish() }
        // Chế độ UI test: không ghi tài liệu vào Recent hệ thống (không đổi gì khi chạy bình thường).
        UITestRecentGuard.installIfNeeded()
        UntitledRecentGuard.installIfNeeded()
    }

    var body: some Scene {
        DocumentGroup(viewing: PBIXDocument.self) { file in
            DocumentRoot(content: file.document.content, fileURL: file.fileURL)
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
    static var readableContentTypes: [UTType] { [.pbix, .pbit, .pbip] }
    static var writableContentTypes: [UTType] { [] }

    enum Content {
        case pbix(Workspace)
        /// Mẫu `.pbit`: cửa sổ chỉ hiện hộp hỏi tham số; `Result` giữ lỗi đọc để báo trong cửa sổ.
        case pbitTemplate(Result<PBITPackage, Error>)
        /// Dự án `.pbip`: chỉ giữ tệp kê khai; cửa sổ dựng workspace từ thư mục dự án qua `PBIPOpener` (cần `fileURL`).
        case pbipManifest(Data)
    }

    let content: Content

    init(configuration: ReadConfiguration) throws {
        DocumentOpenTracker.markOpened()
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if configuration.contentType.conforms(to: .pbip) {
            content = .pbipManifest(data)
        } else if configuration.contentType.conforms(to: .pbit) {
            content = .pbitTemplate(Result { try PBITReader.read(data: data) })
        } else {
            content = .pbix(try Workspace(data: data))
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        throw CocoaError(.featureUnsupported)
    }
}

/// Nội dung cửa sổ theo loại tài liệu.
struct DocumentRoot: View {
    let content: PBIXDocument.Content
    let fileURL: URL?

    var body: some View {
        switch content {
        case .pbix(let workspace):
            ShellView(state: DocumentState(workspace: workspace, fileName: fileURL?.lastPathComponent ?? tr(.untitledDocument), fileURL: fileURL))
                .frame(minWidth: 1100, minHeight: 680)
        case .pbitTemplate(let result):
            PBITTemplateWindow(templateURL: fileURL, package: try? result.get(),
                               readError: { if case .failure(let error) = result { "\(error)" } else { nil } }())
        case .pbipManifest:
            PBIPDocumentRoot(fileURL: fileURL)
        }
    }
}

/// Cửa sổ dự án `.pbip` (T039): mở thư mục dự án bằng `PBIPOpener`, lỗi thì báo ngay trong cửa sổ. Tải lại (banner thay đổi
/// ngoài) thay cả `DocumentState` bằng tài liệu mới.
struct PBIPDocumentRoot: View {
    let fileURL: URL?
    @State private var state: DocumentState?
    @State private var openError: String?

    var body: some View {
        Group {
            if let state {
                ShellView(state: state).id(ObjectIdentifier(state))
            } else if let openError {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.largeTitle).foregroundStyle(.orange)
                    Text(bi("Không mở được dự án Power BI", "Couldn't open the Power BI project")).font(.headline)
                    Text(openError).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).textSelection(.enabled)
                }
                .padding(40)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .axContainerID(AXID.pbipOpenError)
            } else {
                ProgressView(bi("Đang mở dự án…", "Opening project…"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 1100, minHeight: 680)
        .task { await open() }
        .onDisappear {
            state?.detachPBIPProject()
            if let working = state?.fileURL { PBIPOpener.discard(working) }
        }
    }

    private func open() async {
        guard state == nil, openError == nil else { return }
        guard let fileURL else {
            openError = bi("Không biết vị trí tệp .pbip.", "The .pbip file location is unknown.")
            return
        }
        do {
            let opened = try await PBIPOpener.open(pbipURL: fileURL)
            let next = DocumentState(workspace: opened.workspace, fileName: fileURL.lastPathComponent, fileURL: opened.workingURL)
            next.attachPBIPProject(url: fileURL, project: opened.project, protectedTMDL: opened.protectedTMDL)
            next.pbip.replace = { replacement in state = replacement }
            state = next
            DocumentState.showPBIPOpenWarnings(opened.warnings)
        } catch {
            openError = "\(error)"
        }
    }
}
