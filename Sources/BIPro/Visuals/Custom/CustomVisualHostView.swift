// Đợt 022 (T023, T024, FR-004/FR-005): khung chạy custom visual.
// `CustomVisualHost` giữ một WKWebView cô lập (kho dữ liệu không lưu, `WKContentRuleList` chặn http/https/file, CSP trong trang,
// chỉ cho nạp trang host) và báo về `rendered` / `error` / `select`. `CustomVisualHostView` là khung trên canvas: hỏi tin cậy lần
// đầu, nạp gói, gửi lại `update` khi dữ liệu hoặc cỡ đổi; lỗi JS hay quá 5 s chưa vẽ xong thì hiện khung lỗi.
import AppKit
import PBIXKit
import SwiftUI
import WebKit

@MainActor
final class CustomVisualHost: NSObject, WKNavigationDelegate {
    enum Event: Equatable, Sendable {
        case rendered
        case error(String)
        /// Chỉ số danh mục đang chọn; rỗng là bỏ chọn.
        case select([Int])
    }

    static let timeout: Duration = .seconds(5)
    static let messageNames = ["biproRendered", "biproError", "biproSelect"]

    let webView: WKWebView
    var onEvent: ((Event) -> Void)?

    private var isLoaded = false
    private var pending: (json: String, width: Double, height: Double)?
    private var last: (json: String, width: Double, height: Double)?
    private var awaiting = 0
    private var counter = 0

    private static var rules: WKContentRuleList?

    /// Bộ chặn mạng biên dịch một lần mỗi phiên.
    static func make() async throws -> CustomVisualHost {
        if rules == nil {
            rules = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "bipro.customVisual.block", encodedContentRuleList: PBIVizBridge.blockRules)
        }
        return CustomVisualHost(rules: rules)
    }

    private init(rules: WKContentRuleList?) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        if let rules { config.userContentController.add(rules) }
        let proxy = MessageProxy()
        for name in Self.messageNames { config.userContentController.add(proxy, name: name) }
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), configuration: config)
        super.init()
        proxy.host = self
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
    }

    func load(package: PBIVizPackage, palette: [String], locale: String) {
        isLoaded = false
        last = nil
        webView.loadHTMLString(PBIVizBridge.hostHTML(package: package, palette: palette, locale: locale), baseURL: nil)
    }

    /// Gửi `update`: lần đầu `All`, cùng dữ liệu khác cỡ là `Resize`, còn lại `Data`.
    func update(dataViewJSON json: String, width: Double, height: Double) {
        guard isLoaded else { pending = (json, width, height); return }
        let type: PBIVizBridge.UpdateType = last == nil ? .all : (last?.json == json ? .resize : .data)
        last = (json, width, height)
        counter += 1
        let token = counter
        awaiting = token
        webView.evaluateJavaScript("window.biproUpdate(\(json), \(max(1, width)), \(max(1, height)), \(type.rawValue))") { _, _ in }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.timeout)
            guard let self, self.awaiting == token else { return }
            self.awaiting = 0
            self.onEvent?(.error(bi("Visual không vẽ xong sau 5 giây.", "The visual didn't finish rendering within 5 seconds.")))
        }
    }

    fileprivate func receive(_ name: String, _ body: Any) {
        switch name {
        case "biproRendered":
            awaiting = 0
            onEvent?(.rendered)
        case "biproError":
            awaiting = 0
            onEvent?(.error(body as? String ?? String(describing: body)))
        case "biproSelect":
            let indices = ((body as? [String: Any])?["indices"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }
            onEvent?(.select(indices))
        default:
            break
        }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoaded = true
        if let p = pending {
            pending = nil
            update(dataViewJSON: p.json, width: p.width, height: p.height)
        }
    }

    /// Chỉ trang host (about:blank); mọi điều hướng khác (liên kết, `location = …`) bị chặn.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let scheme = navigationAction.request.url?.scheme?.lowercased()
        decisionHandler(scheme == nil || scheme == "about" ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        onEvent?(.error(error.localizedDescription))
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        onEvent?(.error(bi("Tiến trình của visual đã dừng.", "The visual's process stopped.")))
    }
}

/// Giữ host yếu để `WKUserContentController` (giữ handler mạnh) không tạo vòng tham chiếu.
private final class MessageProxy: NSObject, WKScriptMessageHandler {
    weak var host: CustomVisualHost?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { host?.receive(message.name, message.body) }
    }
}

/// Khung custom visual trên canvas.
struct CustomVisualHostView: View {
    let package: PBIVizPackage
    /// JSON `DataView` (đã mã hoá) hoặc nil khi chưa có trường / chưa có dữ liệu.
    let dataViewJSON: String?
    let palette: [String]
    var onSelect: (([Int]) -> Void)? = nil

    @State private var host: CustomVisualHost?
    @State private var failure: String?
    @State private var trusted = false
    /// Số lần đã gửi dữ liệu vào visual (nhãn trợ năng `bipro.cv.host.status`; UI test SC-001 dùng để biết visual đã nhận dữ liệu).
    @State private var updatesSent = 0

    var body: some View {
        GeometryReader { geo in
            content(size: geo.size)
                .frame(width: geo.size.width, height: geo.size.height)
                .onChange(of: geo.size) { _, size in send(size: size) }
                .onChange(of: dataViewJSON) { _, _ in send(size: geo.size) }
                .onChange(of: host == nil) { _, _ in send(size: geo.size) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AXID.cvHost())
        // Trạng thái dữ liệu (số lần đã gửi DataView) cho VoiceOver và UI test SC-001: đặt sau mã khung để không bị mã khung phủ.
        .overlay(alignment: .topLeading) {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel(updatesSent == 0 ? bi("Chưa có dữ liệu", "No data yet")
                                                     : bi("Đã nhận dữ liệu \(updatesSent) lần", "Data received \(updatesSent) times"))
                .accessibilityIdentifier(AXID.cvHost("status"))
        }
        // Gói đổi (nhập lại cùng guid, JS khác) thì hỏi tin cậy lại và khởi động lại host theo nội dung gói (review 2026-12-08 #3/#5).
        .onChange(of: PBIVizTrustStore.identity(of: package), initial: true) { _, _ in
            trusted = PBIVizTrustStore.shared.isTrusted(package)
            if !trusted { host = nil }
        }
        .task(id: Self.runKey(package, trusted: trusted)) { await start() }
    }

    /// Khoá chạy host: định danh nội dung gói (guid + SHA-256) khi đã tin cậy, nil khi chưa (không chạy JS).
    static func runKey(_ package: PBIVizPackage, trusted: Bool) -> String? {
        trusted ? PBIVizTrustStore.identity(of: package) : nil
    }

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        if !trusted {
            trustPrompt
        } else if let failure {
            message(symbol: "exclamationmark.triangle", text: bi("Không hiển thị được visual này.", "Can't display this visual."), detail: failure)
                .accessibilityIdentifier(AXID.cvHost("error"))
        } else if let host {
            HostedWebView(webView: host.webView)
        } else {
            ProgressView().controlSize(.small)
        }
    }

    private var trustPrompt: some View {
        VStack(spacing: 8) {
            Image(systemName: "shield.lefthalf.filled").font(.system(size: 22)).foregroundStyle(DS.Palette.warning)
            Text(package.displayName).font(DS.Typeface.headlineSmall)
            Text(bi("Visual này chạy mã từ tệp .pbiviz, trong khung cô lập không truy cập mạng.",
                    "This visual runs code from a .pbiviz file, in an isolated frame with no network access."))
                .font(DS.Typeface.bodySmall).foregroundStyle(DS.Palette.secondaryLabel)
                .multilineTextAlignment(.center).frame(maxWidth: 260)
            Button(bi("Tin cậy và chạy", "Trust and run")) {
                PBIVizTrustStore.shared.trust(package)
                trusted = true
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier(AXID.cvHost("trust"))
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func message(symbol: String, text: String, detail: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(DS.Palette.warning)
            Text(text).font(DS.Typeface.bodySmall)
            Text(detail).font(DS.Typeface.bodySmall).foregroundStyle(DS.Palette.secondaryLabel)
                .multilineTextAlignment(.center).lineLimit(3)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func start() async {
        guard trusted else { return }
        failure = nil
        do {
            let made = try await CustomVisualHost.make()
            made.onEvent = { event in
                switch event {
                case .rendered: failure = nil
                case .error(let text): failure = text
                case .select(let indices): onSelect?(indices)
                }
            }
            made.load(package: package, palette: palette, locale: appPrefersEnglish() ? "en-US" : "vi-VN")
            host = made
        } catch {
            failure = error.localizedDescription
        }
    }

    private func send(size: CGSize) {
        guard let host, let json = dataViewJSON, size.width >= 1, size.height >= 1 else { return }
        host.update(dataViewJSON: json, width: size.width, height: size.height)
        updatesSent += 1
    }
}

private struct HostedWebView: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
