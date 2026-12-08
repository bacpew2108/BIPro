// Đợt 022 (T022, T024, research R5): trang host cho custom visual `.pbiviz` chạy trong WKWebView cô lập.
// - Dựng `window.powerbi.visuals.plugins` trước JS của gói (gói tự đăng ký `plugins[guid]` khi `window.powerbi` có sẵn);
//   `plugins[guid].create({element, host})` rồi `update({dataViews, viewport, type, operationKind})`.
// - Host stub: chọn điểm (`createSelectionManager`, `createSelectionIdBuilder`), bảng màu theo theme, tooltip tắt, `eventService`,
//   `locale`; `persistProperties`/`applyJsonFilter` không làm gì `[SUY ĐOÁN]`; `fetchMoreData` → false.
// - CSP chặn mọi tải ngoài (`default-src 'none'`), cộng `WKContentRuleList` chặn http/https/file ở `CustomVisualHost`.
// - Tin cậy theo guid + SHA-256 nội dung gói, lưu theo máy trong `UserDefaults`, không ghi vào tệp báo cáo.
import CryptoKit
import Foundation
import PBIXKit
import Synchronization

/// Gói đã được người dùng cho chạy trên máy này. Khoá = guid + SHA-256 của `.pbiviz.json` (chứa JS): tệp khác mang cùng guid mà mã khác
/// thì phải hỏi lại, guid không đủ để chứng minh là cùng gói.
final class PBIVizTrustStore: Sendable {
    static let shared = PBIVizTrustStore(defaults: AppDefaults.store)
    static let key = "bipro.customVisuals.trustedPackages"

    nonisolated(unsafe) private let defaults: UserDefaults
    private let lock = Mutex(())

    init(defaults: UserDefaults) { self.defaults = defaults }

    static func identity(of package: PBIVizPackage) -> String {
        package.guid + ":" + SHA256.hash(data: package.rawPbivizJSON).map { String(format: "%02x", $0) }.joined()
    }

    func isTrusted(_ package: PBIVizPackage) -> Bool {
        let id = Self.identity(of: package)
        return lock.withLock { _ in (defaults.stringArray(forKey: Self.key) ?? []).contains(id) }
    }

    func trust(_ package: PBIVizPackage) {
        let id = Self.identity(of: package)
        lock.withLock { _ in
            var set = Set(defaults.stringArray(forKey: Self.key) ?? [])
            set.insert(id)
            defaults.set(set.sorted(), forKey: Self.key)
        }
    }

    func revokeAll() {
        lock.withLock { _ in defaults.removeObject(forKey: Self.key) }
    }
}

enum PBIVizBridge {
    static let csp = "default-src 'none'; script-src 'unsafe-inline' 'unsafe-eval'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:"

    /// `WKContentRuleList` chặn mọi yêu cầu http/https/file từ trang (lớp chặn thứ hai sau CSP).
    static let blockRules = #"[{"trigger":{"url-filter":"^https?://"},"action":{"type":"block"}},{"trigger":{"url-filter":"^file:"},"action":{"type":"block"}}]"#

    /// `VisualUpdateType` của Visuals API.
    enum UpdateType: Int { case data = 2, resize = 4, all = 62 }

    static func hostHTML(package: PBIVizPackage, palette: [String], locale: String) -> String {
        func literal(_ value: Any) -> String {
            let data = (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes])) ?? Data("null".utf8)
            return String(decoding: data, as: UTF8.self).replacingOccurrences(of: "</", with: "<\\/")
        }
        let css = package.css.replacingOccurrences(of: "</style", with: "<\\/style")
        let js = package.javascript.replacingOccurrences(of: "</script", with: "<\\/script")
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(csp)">
        <style>
        html, body { margin: 0; padding: 0; width: 100%; height: 100%; overflow: hidden; background: transparent;
                     font-family: "Segoe UI", -apple-system, BlinkMacSystemFont, sans-serif; font-size: 11px; }
        #root { position: absolute; inset: 0; overflow: hidden; }
        </style>
        <style>\(css)</style>
        </head>
        <body>
        <div id="root"></div>
        <script>
        \(hostScript(guid: literal(package.guid), palette: literal(palette.isEmpty ? ["#118DFF"] : palette), locale: literal(locale)))
        </script>
        <script>
        \(js)
        </script>
        </body>
        </html>
        """
    }

    private static func hostScript(guid: String, palette: String, locale: String) -> String {
        """
        (function () {
          "use strict";
          var GUID = \(guid), PALETTE = \(palette);
          function post(name, body) { try { window.webkit.messageHandlers[name].postMessage(body); } catch (e) {} }
          window.onerror = function (message, source, line, column, error) {
            post("biproError", String((error && error.message) || message)); return true;
          };
          function SelectionId(index) { this.index = index; }
          SelectionId.prototype.equals = function (o) { return !!o && o.index === this.index; };
          SelectionId.prototype.includes = function (o) { return this.equals(o); };
          SelectionId.prototype.getKey = function () { return String(this.index); };
          SelectionId.prototype.getSelector = function () { return { index: this.index }; };
          SelectionId.prototype.getSelectorsByColumn = function () { return {}; };
          SelectionId.prototype.hasIdentity = function () { return this.index !== null; };
          var selected = [];
          function report() { post("biproSelect", { indices: selected.map(function (s) { return s.index; }) }); }
          var colors = {}, nextColor = 0;
          var noop = function () {}, reject = function () { return Promise.reject(new Error("not supported")); };
          var host = {
            createSelectionManager: function () {
              return {
                select: function (id, multi) {
                  var ids = Array.isArray(id) ? id : [id];
                  if (multi) {
                    ids.forEach(function (s) {
                      var at = selected.findIndex(function (x) { return x.equals(s); });
                      if (at >= 0) { selected.splice(at, 1); } else { selected.push(s); }
                    });
                  } else {
                    var same = selected.length === ids.length && ids.every(function (s) { return selected.some(function (x) { return x.equals(s); }); });
                    selected = same ? [] : ids.slice();
                  }
                  report();
                  return Promise.resolve(selected.slice());
                },
                clear: function () { selected = []; report(); return Promise.resolve({}); },
                getSelectionIds: function () { return selected.slice(); },
                hasSelection: function () { return selected.length > 0; },
                registerOnSelectCallback: noop,
                showContextMenu: function () { return Promise.resolve({}); },
                toggleExpandCollapse: function () { return Promise.resolve({}); }
              };
            },
            createSelectionIdBuilder: function () {
              var index = null, b = {
                withCategory: function (category, i) { index = i; return b; },
                withTable: function (table, i) { index = i; return b; },
                withSeries: function () { return b; }, withMeasure: function () { return b; }, withMatrixNode: function () { return b; },
                createSelectionId: function () { return new SelectionId(index); }
              };
              return b;
            },
            colorPalette: {
              getColor: function (key) {
                if (!Object.prototype.hasOwnProperty.call(colors, key)) { colors[key] = PALETTE[nextColor % PALETTE.length]; nextColor++; }
                return { value: colors[key] };
              },
              reset: function () { colors = {}; nextColor = 0; return this; },
              isHighContrast: false,
              foreground: { value: "#252423" }, foregroundLight: { value: "#605E5C" }, foregroundDark: { value: "#252423" },
              foregroundNeutralSecondary: { value: "#605E5C" }, background: { value: "#FFFFFF" }, backgroundLight: { value: "#F3F2F1" },
              foregroundSelected: { value: "#252423" }, hyperlink: { value: "#0078D4" }
            },
            tooltipService: { enabled: function () { return false; }, show: noop, move: noop, hide: noop },
            eventService: {
              renderingStarted: function () { window.__bipro.started = true; },
              renderingFinished: function () { window.__bipro.finished = true; post("biproRendered", {}); },
              renderingFailed: function (options, reason) { window.__bipro.finished = true; post("biproError", String(reason || "renderingFailed")); }
            },
            locale: \(locale),
            hostCapabilities: { allowInteractions: true, allowModalDialog: false },
            instanceId: GUID,
            persistProperties: noop, applyJsonFilter: noop, applyCustomSort: noop, refreshHostData: noop, launchUrl: noop,
            displayWarningIcon: noop, setCanDrill: noop, switchFocusModeState: noop,
            fetchMoreData: function () { return false; },
            createLocalizationManager: function () { return { getDisplayName: function (key) { return key; } }; },
            storageService: { get: reject, set: reject, remove: noop },
            storageV2Service: { get: reject, set: reject, remove: reject, status: function () { return Promise.resolve(0); } },
            downloadService: { exportVisualsContent: reject, exportVisualsContentExtended: reject, exportStatus: function () { return Promise.resolve(0); } },
            authenticationService: { getAADToken: reject, getResourceUrl: reject },
            licenseManager: {
              getAvailableServicePlans: function () { return Promise.resolve({ plans: [], isLicenseUnsupportedEnv: true, isLicenseInfoAvailable: false }); },
              notifyLicenseRequired: function () { return Promise.resolve(false); },
              notifyFeatureBlocked: function () { return Promise.resolve(false); }
            },
            webAccessService: { webAccessStatus: function () { return Promise.resolve(2); } },
            acquireAADTokenService: { acquireAADToken: reject, acquireAADTokenstatus: function () { return Promise.resolve(0); } },
            telemetry: { trace: noop }
          };
          window.powerbi = { visuals: { plugins: {} }, extensibility: {} };
          window.__bipro = { host: host, visual: null, started: false, finished: false };

          function revive(view) {
            if (!view) { return view; }
            var isDate = function (c) { return !!(c && c.type && c.type.dateTime); };
            var toDate = function (v) { return typeof v === "string" ? new Date(v) : v; };
            (view.categorical && view.categorical.categories || []).forEach(function (c) { if (isDate(c.source)) { c.values = c.values.map(toDate); } });
            if (view.table && view.table.columns) {
              view.table.columns.forEach(function (c, i) {
                if (isDate(c)) { view.table.rows.forEach(function (r) { r[i] = toDate(r[i]); }); }
              });
            }
            (view.metadata && view.metadata.columns || []).forEach(function (c) {
              (view.categorical && view.categorical.categories || []).forEach(function (cat) { if (cat.source && cat.source.queryName === c.queryName) { cat.source = c; } });
              (view.categorical && view.categorical.values || []).forEach(function (val) {
                if (val.source && val.source.queryName === c.queryName) {
                  var group = val.source.groupName; val.source = Object.assign({}, c); if (group !== undefined) { val.source.groupName = group; }
                }
              });
            });
            return view;
          }

          window.biproUpdate = function (dataView, width, height, type) {
            try {
              var plugin = window.powerbi.visuals.plugins[GUID];
              if (!plugin) { post("biproError", "Visual " + GUID + " did not register a plugin."); return; }
              if (!window.__bipro.visual) {
                window.__bipro.visual = plugin.create({ element: document.getElementById("root"), host: host, module: {} });
              }
              window.__bipro.started = false; window.__bipro.finished = false;
              window.__bipro.visual.update({
                dataViews: dataView ? [revive(dataView)] : [], viewport: { width: width, height: height },
                type: type, operationKind: 0, viewMode: 1, editMode: 0, isInFocus: false
              });
              if (!window.__bipro.started && !window.__bipro.finished) { post("biproRendered", { implicit: true }); }
            } catch (e) {
              post("biproError", String((e && e.message) || e));
            }
          };
        })();
        """
    }
}
