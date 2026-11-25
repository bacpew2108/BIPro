import Foundation
import Testing
@testable import BIPro

/// Phase I (T007): điểm duy nhất chọn `UserDefaults` và chế độ test của UI test.
/// Dùng "standard" giả (suite riêng) để không đụng cài đặt thật của người dùng.
@Suite("PhaseI — AppDefaults")
struct AppDefaultsTests {
    private func isolated(_ name: String = UUID().uuidString) -> UserDefaults {
        let suite = "bipro.test.appdefaults.\(name)"
        let d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        return d
    }

    @Test("Không có BIPRO_UITEST_SUITE: store là chính standard, không phải chế độ test")
    func normalModeUsesStandard() {
        let standard = isolated()
        let store = AppDefaults.makeStore(environment: [:], standard: standard, argumentDomain: [:])
        #expect(store === standard)
        #expect(AppDefaults.isUITestMode(environment: [:]) == false)
    }

    @Test("Biến rỗng được coi là không bật chế độ test")
    func emptyVariableIsNormalMode() {
        let standard = isolated()
        let env = [AppDefaults.suiteEnvKey: ""]
        #expect(AppDefaults.makeStore(environment: env, standard: standard, argumentDomain: [:]) === standard)
        #expect(AppDefaults.isUITestMode(environment: env) == false)
    }

    @Test("Có biến: store là suite riêng, không đọc và không ghi khoá của standard")
    func suiteModeIsolatesFromStandard() {
        let standard = isolated()
        standard.set("vi", forKey: "bipro.language")
        standard.set("report", forKey: "lastWorkspace")
        standard.set(["/tmp/a.pbix"], forKey: "recentFiles")
        let name = "bipro.uitest.\(UUID().uuidString)"
        let env = [AppDefaults.suiteEnvKey: name]
        let store = AppDefaults.makeStore(environment: env, standard: standard, argumentDomain: [:])
        defer { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }

        #expect(store !== standard)
        #expect(AppDefaults.isUITestMode(environment: env))
        #expect(store.string(forKey: "bipro.language") == nil)       // không đọc khoá của standard
        #expect(store.string(forKey: "lastWorkspace") == nil)
        #expect(store.stringArray(forKey: "recentFiles") == nil)

        store.set("en", forKey: "bipro.language")
        store.set("table", forKey: "lastWorkspace")
        #expect(standard.string(forKey: "bipro.language") == "vi")   // không ghi vào standard
        #expect(standard.string(forKey: "lastWorkspace") == "report")
    }

    @Test("Gieo giá trị: chép khoá bipro.* và lastWorkspace từ argument domain, bỏ khoá khác")
    func seedsAllowedKeysFromArgumentDomain() {
        let name = "bipro.uitest.\(UUID().uuidString)"
        let args: [String: Any] = [
            "bipro.language": "en", "bipro.appearance": "dark", "lastWorkspace": "model",
            "NSDocumentRevisionsDebugMode": "YES", "AppleLanguages": ["fr"], "other.key": "x",
        ]
        let store = AppDefaults.makeStore(environment: [AppDefaults.suiteEnvKey: name], standard: isolated(), argumentDomain: args)
        defer { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }

        #expect(store.string(forKey: "bipro.language") == "en")
        #expect(store.string(forKey: "bipro.appearance") == "dark")
        #expect(store.string(forKey: "lastWorkspace") == "model")
        #expect(store.object(forKey: "NSDocumentRevisionsDebugMode") == nil)
        #expect(store.object(forKey: "other.key") == nil)
    }

    @Test("Chế độ test: Onboarding và hộp giới thiệu TMDL mặc định đã xem, trừ khi argument đặt khác")
    func introsDefaultSeenInTestMode() {
        let name1 = "bipro.uitest.\(UUID().uuidString)"
        let s1 = AppDefaults.makeStore(environment: [AppDefaults.suiteEnvKey: name1], standard: isolated(), argumentDomain: [:])
        defer { UserDefaults(suiteName: name1)?.removePersistentDomain(forName: name1) }
        #expect(s1.bool(forKey: "bipro.onboarding.seen"))
        #expect(s1.bool(forKey: "bipro.tmdl.introSeen"))

        let name2 = "bipro.uitest.\(UUID().uuidString)"
        let s2 = AppDefaults.makeStore(environment: [AppDefaults.suiteEnvKey: name2], standard: isolated(),
                                       argumentDomain: ["bipro.onboarding.seen": "NO"])
        defer { UserDefaults(suiteName: name2)?.removePersistentDomain(forName: name2) }
        #expect(s2.bool(forKey: "bipro.onboarding.seen") == false)   // argument đặt khác thì tôn trọng
        #expect(s2.bool(forKey: "bipro.tmdl.introSeen"))
    }

    @Test("Chế độ thường: không gieo gì từ argument domain và không đặt onboarding đã xem")
    func normalModeDoesNotSeed() {
        let standard = isolated()
        let store = AppDefaults.makeStore(environment: [:], standard: standard,
                                          argumentDomain: ["bipro.language": "en"])
        #expect(store.object(forKey: "bipro.onboarding.seen") == nil)
        #expect(store.object(forKey: "bipro.tmdl.introSeen") == nil)
    }

    @Test("Tiền tố gieo `bipro.uitest.seed.` ghi khoá thật vào suite và không để lại khoá có tiền tố")
    func seedPrefixWritesRealKey() {
        let name = "bipro.uitest.seed.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        let store = AppDefaults.makeStore(environment: [AppDefaults.suiteEnvKey: name], standard: isolated(),
                                          argumentDomain: ["bipro.uitest.seed.bipro.language": "en"])
        #expect(store.string(forKey: "bipro.language") == "en")
        #expect(store.object(forKey: "bipro.uitest.seed.bipro.language") == nil)
    }
}
