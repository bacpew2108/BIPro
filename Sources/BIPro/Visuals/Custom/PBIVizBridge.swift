// Phase P Hướng C (P3-01): Cầu nối dữ liệu Power BI Custom Visuals API & WebView cô lập (CSP chặn mạng ngoài + opt-in trust).
import Foundation
import PBIXKit
import SwiftUI
import Synchronization
import WebKit

/// Kho xác nhận tin cậy theo phiên cho từng `guid` của Custom Visual `.pbiviz` (không bao giờ chạy JS khi chưa đồng ý).
public final class PBIVizTrustStore: Sendable {
    public static let shared = PBIVizTrustStore()
    private let trustedGUIDs = Mutex<Set<String>>([])

    public init() {}

    public func isTrusted(guid: String) -> Bool {
        trustedGUIDs.withLock { $0.contains(guid) }
    }

    public func trust(guid: String) {
        trustedGUIDs.withLock { _ = $0.insert(guid) }
    }

    public func revokeAll() {
        trustedGUIDs.withLock { $0.removeAll() }
    }
}

/// Ánh xạ `DataView` của BI Pro sang cấu trúc JSON chuẩn Power BI Custom Visuals API (`VisualUpdateOptions`).
enum PBIVizBridge {
    static let strictCSP = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; font-src data:;"

    static func buildUpdateOptionsJSON(dataView: DataView, width: Double, height: Double) -> String {
        var dvObj: [String: Any] = [:]
        switch dataView {
        case .single(let s):
            dvObj["single"] = ["value": s.cell.value.asText()]
            dvObj["metadata"] = ["columns": [["displayName": s.measure.displayName]]]
        case .categorical(let cat):
            let catValues = cat.categories.map { c in
                c.values.map { $0.asText() }.joined(separator: " / ")
            }
            let valuesArr: [[String: Any]] = cat.measures.enumerated().map { mIdx, m in
                let nums: [Any] = (0..<cat.categories.count).map { cIdx in
                    let cell = cat.cell(measure: mIdx, series: 0, category: cIdx)
                    switch cell.value {
                    case .integer(let i): return Double(i)
                    case .double(let d): return d
                    case .currency(let c): return Double(c) / 10_000.0
                    default: return NSNull()
                    }
                }
                return [
                    "source": ["displayName": m.displayName],
                    "values": nums,
                ]
            }
            dvObj["categorical"] = [
                "categories": [["source": ["displayName": cat.categoryLevels.first?.displayName ?? "Category"], "values": catValues]],
                "values": valuesArr,
            ]
        case .table(let tbl):
            let cols = tbl.columns.map { ["displayName": $0.displayName] }
            let rows = tbl.rows.map { r in r.map { $0.value.asText() } }
            dvObj["table"] = ["columns": cols, "rows": rows]
        default:
            dvObj["metadata"] = ["columns": []]
        }

        let options: [String: Any] = [
            "viewport": ["width": max(1, width), "height": max(1, height)],
            "dataViews": [dvObj],
        ]
        guard let bytes = try? JSONSerialization.data(withJSONObject: options, options: [.sortedKeys]),
              let str = String(data: bytes, encoding: .utf8) else {
            return #"{"viewport":{"width":400,"height":300},"dataViews":[]}"#
        }
        return str
    }

    /// Dựng trang HTML cô lập có CSP nghiêm ngặt, cung cấp host stub `window.powerbi` và chuyển sự kiện chọn về Swift.
    static func buildSandboxedHTML(package: PBIVizPackage, optionsJSON: String) -> String {
        let escapedCSS = package.css.replacingOccurrences(of: "</style>", with: "<\\/style>")
        let escapedJS = package.javascript.replacingOccurrences(of: "</script>", with: "<\\/script>")
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8" />
        <meta http-equiv="Content-Security-Policy" content="\(strictCSP)" />
        <style>
        html, body, #root { margin: 0; padding: 0; width: 100%; height: 100%; overflow: hidden; font-family: -apple-system, BlinkMacSystemFont, sans-serif; }
        \(escapedCSS)
        </style>
        </head>
        <body>
        <div id="root"></div>
        <script>
        window.__biproOptions = \(optionsJSON);
        window.biproHost = {
          element: document.getElementById('root'),
          host: {
            createSelectionManager: function() {
              return {
                select: function(id) {
                  if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.biproSelect) {
                    window.webkit.messageHandlers.biproSelect.postMessage(String(id || ''));
                  }
                  return Promise.resolve([]);
                },
                clear: function() { return Promise.resolve(); }
              };
            },
            colorPalette: { getColor: function() { return { value: '#118DFF' }; } }
          }
        };
        \(escapedJS)
        if (typeof window.renderBIProVisual === 'function') {
          window.renderBIProVisual(window.biproHost.element, window.__biproOptions, window.biproHost.host);
        }
        </script>
        </body>
        </html>
        """
    }
}

/// Khung hiển thị Custom Visual `.pbiviz` chạy trong `WKWebView` cô lập có xác nhận tin cậy opt-in.
struct CustomVisualHostView: View {
    let package: PBIVizPackage
    let dataView: DataView
    var onSelectCategory: ((String) -> Void)? = nil

    @State private var trusted: Bool

    init(package: PBIVizPackage, dataView: DataView, onSelectCategory: ((String) -> Void)? = nil) {
        self.package = package
        self.dataView = dataView
        self.onSelectCategory = onSelectCategory
        _trusted = State(initialValue: PBIVizTrustStore.shared.isTrusted(guid: package.guid))
    }

    var body: some View {
        if !trusted {
            VStack(spacing: 10) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 24))
                    .foregroundStyle(DS.Palette.warning)
                Text(bi("Visual tuỳ biến: \(package.displayName)", "Custom visual: \(package.displayName)"))
                    .font(DS.Typeface.headlineSmall)
                Text(bi("Chạy trong WebView cô lập (chặn mạng ngoài). Xác nhận tin cậy trước khi thực thi JavaScript.",
                        "Runs inside an isolated WebView (external network blocked). Confirm trust before executing JavaScript."))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
                Button(bi("Tin cậy và hiển thị", "Trust and render")) {
                    PBIVizTrustStore.shared.trust(guid: package.guid)
                    trusted = true
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(12)
        } else {
            GeometryReader { geo in
                let opts = PBIVizBridge.buildUpdateOptionsJSON(dataView: dataView, width: geo.size.width, height: geo.size.height)
                let html = PBIVizBridge.buildSandboxedHTML(package: package, optionsJSON: opts)
                SandboxedPBIVizWebView(html: html, onSelect: onSelectCategory)
            }
        }
    }
}

private struct SandboxedPBIVizWebView: NSViewRepresentable {
    let html: String
    let onSelect: ((String) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeNSView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "biproSelect")
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.loadHTMLString(html, baseURL: nil)
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        context.coordinator.onSelect = onSelect
        if context.coordinator.lastHTML != html {
            context.coordinator.lastHTML = html
            nsView.loadHTMLString(html, baseURL: nil)
        }
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        var onSelect: ((String) -> Void)?
        var lastHTML: String = ""

        init(onSelect: ((String) -> Void)?) { self.onSelect = onSelect }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "biproSelect", let text = message.body as? String {
                Task { @MainActor in onSelect?(text) }
            }
        }
    }
}
