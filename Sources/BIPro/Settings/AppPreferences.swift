import AppKit
import Observation
import SwiftUI

/// Chế độ giao diện người dùng chọn trong Cài đặt.
enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }
}

/// Tuỳ chọn ngôn ngữ giao diện.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case vi
    case en

    var id: String { rawValue }
}

/// Ngôn ngữ hiển thị thực tế sau khi phân giải `.system`.
public enum ResolvedLanguage: String, CaseIterable, Identifiable, Sendable {
    case vi
    case en

    public var id: String { rawValue }
}

/// Tập tuỳ chọn toàn cục của BI Pro, lưu bền vững trong `UserDefaults`.
/// Nhận `defaults` qua `init` để kiểm thử tự động cô lập không đụng cài đặt máy thật.
@MainActor
@Observable
final class AppPreferences {
    static let shared = AppPreferences(observesSystemTheme: true)

    enum Keys {
        static let appearance = "bipro.appearance"
        static let language = "bipro.language"
        static let snapToGrid = "bipro.edit.snapToGrid"
        static let showGridlines = "bipro.edit.showGridlines"
        static let gridSize = "bipro.edit.gridSize"
        static let onboardingSeen = "bipro.onboarding.seen"
        static let sqliteOdbcDriver = SQLiteODBC.defaultsKey
        static let ribbonCollapsed = "bipro.ribbon.collapsed"
        static let viewOnlyDefault = "bipro.edit.viewOnlyDefault"
        static let tmdlIntroSeen = "bipro.tmdl.introSeen"
    }

    static let allowedGridSizes: [Int] = [8, 16]

    private let defaults: UserDefaults
    private let preferredLanguagesProvider: () -> [String]
    @ObservationIgnored private let systemIsDarkProvider: () -> Bool
    @ObservationIgnored private var themeObserver: NSObjectProtocol?

    /// Hệ thống đang ở Dark (cập nhật khi macOS đổi giao diện). Chỉ dùng cho `.system`.
    private(set) var systemIsDark: Bool

    /// Đọc chế độ giao diện hệ thống, không phụ thuộc `NSApp.appearance` (có thể đang bị ép Light/Dark).
    nonisolated static func readSystemIsDark() -> Bool {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let style = CFPreferencesCopyValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication,
                                           kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? String
        return style?.lowercased() == "dark"
    }

    var appearance: AppAppearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: Keys.appearance)
            applyAppearance()
        }
    }

    var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Keys.language)
        }
    }

    var snapToGrid: Bool {
        didSet {
            defaults.set(snapToGrid, forKey: Keys.snapToGrid)
        }
    }

    var showGridlines: Bool {
        didSet {
            defaults.set(showGridlines, forKey: Keys.showGridlines)
        }
    }

    var gridSize: Int {
        didSet {
            let clamped = Self.allowedGridSizes.contains(gridSize) ? gridSize : 8
            if clamped != gridSize {
                gridSize = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.gridSize)
        }
    }

    var onboardingSeen: Bool {
        didSet {
            defaults.set(onboardingSeen, forKey: Keys.onboardingSeen)
        }
    }

    var ribbonCollapsed: Bool {
        didSet {
            defaults.set(ribbonCollapsed, forKey: Keys.ribbonCollapsed)
        }
    }

    var viewOnlyDefault: Bool {
        didSet {
            defaults.set(viewOnlyDefault, forKey: Keys.viewOnlyDefault)
        }
    }

    var tmdlIntroSeen: Bool {
        didSet {
            defaults.set(tmdlIntroSeen, forKey: Keys.tmdlIntroSeen)
        }
    }

    var sqliteOdbcDriver: String {
        didSet {
            SQLiteODBC.save(driver: sqliteOdbcDriver, in: defaults)
        }
    }

    /// Tăng lên mỗi lần người dùng bấm "Xem lại hướng dẫn" trong Settings hoặc menu Trợ giúp.
    var onboardingRequestToken: Int = 0

    init(
        defaults: UserDefaults = AppDefaults.store,
        preferredLanguagesProvider: @escaping () -> [String] = { Locale.preferredLanguages },
        systemIsDarkProvider: @escaping () -> Bool = { AppPreferences.readSystemIsDark() },
        observesSystemTheme: Bool = false
    ) {
        self.defaults = defaults
        self.preferredLanguagesProvider = preferredLanguagesProvider
        self.systemIsDarkProvider = systemIsDarkProvider
        self.systemIsDark = systemIsDarkProvider()

        if let raw = defaults.string(forKey: Keys.appearance), let parsed = AppAppearance(rawValue: raw) {
            self.appearance = parsed
        } else {
            self.appearance = .system
        }

        if let raw = defaults.string(forKey: Keys.language), let parsed = AppLanguage(rawValue: raw) {
            self.language = parsed
        } else {
            self.language = .vi
        }

        if defaults.object(forKey: Keys.snapToGrid) != nil {
            self.snapToGrid = defaults.bool(forKey: Keys.snapToGrid)
        } else {
            self.snapToGrid = true
        }
        self.showGridlines = defaults.bool(forKey: Keys.showGridlines)

        let storedGrid = defaults.integer(forKey: Keys.gridSize)
        self.gridSize = Self.allowedGridSizes.contains(storedGrid) ? storedGrid : 8

        self.onboardingSeen = defaults.bool(forKey: Keys.onboardingSeen)
        self.ribbonCollapsed = defaults.bool(forKey: Keys.ribbonCollapsed)
        self.viewOnlyDefault = defaults.bool(forKey: Keys.viewOnlyDefault)
        self.tmdlIntroSeen = defaults.bool(forKey: Keys.tmdlIntroSeen)
        self.sqliteOdbcDriver = SQLiteODBC.savedDriver(in: defaults)

        if observesSystemTheme {
            themeObserver = DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
            ) { [weak self] _ in
                // Giá trị `AppleInterfaceStyle` cập nhật chậm hơn thông báo một chút.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    MainActor.assumeIsolated { self?.refreshSystemTheme() }
                }
            }
        }
    }

    /// Đọc lại chế độ giao diện hệ thống (gọi khi macOS đổi Light/Dark).
    func refreshSystemTheme() {
        let dark = systemIsDarkProvider()
        if dark != systemIsDark { systemIsDark = dark }
    }

    /// Ngôn ngữ hiệu lực cho toàn bộ UI (`.vi` hoặc `.en`).
    var effectiveLanguage: ResolvedLanguage {
        switch language {
        case .vi: return .vi
        case .en: return .en
        case .system:
            let first = preferredLanguagesProvider().first?.lowercased() ?? ""
            return first.hasPrefix("en") ? .en : .vi
        }
    }

    /// Với `.system` trả về Light/Dark cụ thể theo hệ thống chứ không phải `nil`: SwiftUI không gỡ appearance đã ép
    /// trước đó khi nhận `nil` nên giao diện chỉ đổi khi cửa sổ vẽ lại (BUG-04: Light → System phải đóng Settings mới đổi).
    var preferredColorScheme: ColorScheme? {
        switch appearance {
        case .system: systemIsDark ? .dark : .light
        case .light: .light
        case .dark: .dark
        }
    }

    var nsAppearance: NSAppearance? {
        switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    /// Áp dụng giao diện lên `NSApp` (an toàn khi chạy trong unit test mà `NSApp == nil`).
    func applyAppearance() {
        guard let app = NSApp else { return }
        app.appearance = nsAppearance
    }

    func requestShowOnboarding() {
        onboardingRequestToken += 1
    }

    func resetToDefaults() {
        appearance = .system
        language = .vi
        snapToGrid = true
        showGridlines = false
        gridSize = 8
        sqliteOdbcDriver = SQLiteODBC.defaultDriver
    }
}
