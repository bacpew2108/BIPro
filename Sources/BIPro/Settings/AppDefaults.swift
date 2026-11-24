import Foundation

/// Điểm duy nhất chọn kho `UserDefaults` của app (Phase I, `specs/017-i-ui-test-xcode/contracts/test-mode.md`).
///
/// Bình thường là `UserDefaults.standard`. Khi UI test chạy app với biến môi trường `BIPRO_UITEST_SUITE=<tên>`, mọi chỗ
/// đọc/ghi cài đặt đi vào suite riêng đó, nên cài đặt thật của người dùng không bị đọc hay ghi.
/// (`CFFIXED_USER_HOME` đã thử và **không** cô lập được: xem `research.md` R3.)
enum AppDefaults {
    /// Tên biến môi trường bật chế độ test.
    static let suiteEnvKey = "BIPRO_UITEST_SUITE"
    /// Cờ launch argument bật lại việc ghi/đọc danh sách Recent của hệ thống, chỉ cho ca BUG-01.
    static let recentSystemArgKey = "bipro.uitest.recentSystem"

    /// Khoá được chép từ argument domain vào suite khi khởi động ở chế độ test.
    private static func isSeedable(_ key: String) -> Bool { key.hasPrefix("bipro.") || key == "lastWorkspace" }

    /// Khoá "đã xem" được đặt sẵn `true` ở chế độ test để hộp giới thiệu không chắn UI test.
    private static let introSeenKeys = ["bipro.onboarding.seen", "bipro.tmdl.introSeen"]

    /// Kho dùng cho toàn app (tính một lần).
    static let store: UserDefaults = makeStore(
        environment: ProcessInfo.processInfo.environment,
        standard: .standard,
        argumentDomain: UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    )

    /// Đang ở chế độ test (biến môi trường có giá trị).
    static var isUITestMode: Bool { isUITestMode(environment: ProcessInfo.processInfo.environment) }

    static func isUITestMode(environment: [String: String]) -> Bool {
        suiteName(in: environment) != nil
    }

    private static func suiteName(in environment: [String: String]) -> String? {
        guard let name = environment[suiteEnvKey], !name.isEmpty else { return nil }
        return name
    }

    /// Có ghi/đọc Recent của hệ thống (`NSDocumentController`) hay không.
    /// Bình thường: có. Chế độ test: không, trừ khi truyền `-bipro.uitest.recentSystem YES` (chỉ ca BUG-01).
    static var recentSystemEnabled: Bool {
        recentSystemEnabled(environment: ProcessInfo.processInfo.environment,
                            argumentDomain: UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain))
    }

    static func recentSystemEnabled(environment: [String: String], argumentDomain: [String: Any]) -> Bool {
        guard isUITestMode(environment: environment) else { return true }
        return truthy(argumentDomain[recentSystemArgKey])
    }

    /// Dựng kho theo môi trường. Tách tham số để kiểm thử không phụ thuộc môi trường thật.
    static func makeStore(environment: [String: String], standard: UserDefaults, argumentDomain: [String: Any]) -> UserDefaults {
        guard let name = suiteName(in: environment), let suite = UserDefaults(suiteName: name) else { return standard }
        for (key, value) in argumentDomain where isSeedable(key) {
            suite.set(value, forKey: key)
        }
        for key in introSeenKeys where argumentDomain[key] == nil {
            suite.set(true, forKey: key)
        }
        return suite
    }

    private static func truthy(_ value: Any?) -> Bool {
        switch value {
        case let b as Bool: return b
        case let s as String: return ["yes", "true", "1"].contains(s.lowercased())
        case let n as NSNumber: return n.boolValue
        default: return false
        }
    }
}
