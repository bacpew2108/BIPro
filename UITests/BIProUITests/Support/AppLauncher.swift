import XCTest

/// Tuỳ chọn khi mở app trong UI test.
struct LaunchOptions {
    /// Ngôn ngữ giao diện (`-bipro.language`): `vi` hoặc `en`. Mặc định `en` để chuỗi kỳ vọng ổn định.
    var language = "en"
    /// Giao diện (`-bipro.appearance`): `light`, `dark` hoặc `system`.
    var appearance = "light"
    /// Tệp `.pbix` mở sẵn (truyền như tham số dòng lệnh). `nil` → Màn hình Khởi động.
    var openFile: URL?
    /// Bật lại ghi/đọc Recent của hệ thống (`-bipro.uitest.recentSystem YES`), chỉ cho ca BUG-01.
    var recentSystem = false
    /// `false` khi mở lại app trên cùng suite để kiểm cài đặt đã lưu (không gieo lại ngôn ngữ/giao diện, vì gieo sẽ ghi đè).
    var seedSettings = true
    /// Tham số dòng lệnh thêm (ví dụ `-bipro.onboarding.seen NO`).
    var extraArguments: [String] = []
    /// Biến môi trường thêm cho app (ví dụ `BIPRO_UITEST_PBIVIZ` thay hộp chọn tệp).
    var environment: [String: String] = [:]
}

/// Mở và đóng app đã đóng gói cho một ca test, trên kho cài đặt cô lập (Phase I, D1, D3, D5).
final class AppLauncher {
    /// Gốc repo: `UITests/BIProUITests/Support/<tệp>` → lên 4 cấp; `BIPRO_REPO_ROOT` ghi đè.
    static var repoRoot: URL {
        if let env = ProcessInfo.processInfo.environment["BIPRO_REPO_ROOT"] { return URL(fileURLWithPath: env) }
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Nhà thật của người dùng. `homeDirectoryForCurrentUser` trong runner sandbox trả về thư mục container, không dùng được.
    static var realHome: URL {
        URL(fileURLWithPath: String(cString: getpwuid(getuid())!.pointee.pw_dir), isDirectory: true)
    }

    /// Bản app cần test: `BIPRO_APP_PATH` (ví dụ bản cũ để chứng minh test đỏ), mặc định `build/BI Pro.app`.
    static var appURL: URL {
        if let env = ProcessInfo.processInfo.environment["BIPRO_APP_PATH"] { return URL(fileURLWithPath: env) }
        return repoRoot.appendingPathComponent("build/BI Pro.app")
    }

    let runID: String
    /// Tên suite `UserDefaults` cô lập của lần chạy này.
    let suiteName: String
    /// Thư mục làm việc của lần chạy (fixture, ảnh chụp). Runner chạy trong **sandbox** và chỉ ghi được vào
    /// `NSTemporaryDirectory()` (đã đo ngày 2026-11-24, `research.md` R13), không ghi được vào `build/` của repo.
    let workDir: URL
    private(set) var app: XCUIApplication?

    init() throws {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "")
        runID = "\(stamp)-\(UUID().uuidString.prefix(6))"
        suiteName = "bipro.uitest.\(runID)"
        workDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("bipro-uitest/\(runID)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.appURL.path),
                          "Chưa đóng gói \(Self.appURL.path): chạy `zsh scripts/build-app.sh release`")
    }

    /// Mở app. Trả về `XCUIApplication` đã chạy.
    @discardableResult
    func launch(_ options: LaunchOptions = LaunchOptions()) -> XCUIApplication {
        let app = XCUIApplication(url: Self.appURL)
        app.launchEnvironment[AppLauncherKeys.suiteEnv] = suiteName
        for (key, value) in options.environment { app.launchEnvironment[key] = value }
        // Bản app cũ (chạy bằng `BIPRO_APP_PATH`, ví dụ `94fb75b`) chưa biết tiền tố gieo: dùng tham số thẳng (`BIPRO_LEGACY_ARGS=1`).
        let legacy = ProcessInfo.processInfo.environment["BIPRO_LEGACY_ARGS"] == "1"
        let seed = legacy ? "-" : "-bipro.uitest.seed."
        var args = ["-ApplePersistenceIgnoreState", "YES"]
        if options.seedSettings { args += [
                    // Gieo qua tiền tố `bipro.uitest.seed.` (không truyền thẳng `-bipro.language`): tham số thẳng đè giá trị đọc
                    // ra của mọi UserDefaults nên đổi ngôn ngữ lúc đang chạy sẽ không có hiệu lực. Xem `AppDefaults.seedPrefix`.
                    "\(seed)bipro.language", options.language,
                    "\(seed)bipro.appearance", options.appearance] }
        if options.recentSystem { args += ["-bipro.uitest.recentSystem", "YES"] }
        args += options.extraArguments
        if let file = options.openFile { args.append(file.path) }
        app.launchArguments = args
        app.launch()
        self.app = app
        return app
    }

    /// Đóng app và xoá suite; xoá thư mục làm việc trừ khi `keepArtifacts`.
    func shutdown(keepArtifacts: Bool) {
        app?.terminate()
        app = nil
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        if !keepArtifacts { try? FileManager.default.removeItem(at: workDir) }
    }
}

enum AppLauncherKeys {
    static let suiteEnv = "BIPRO_UITEST_SUITE"
}
