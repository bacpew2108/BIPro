import Foundation
import PBIXKit
import Testing
import WebKit
@testable import BIPro

/// T014 (specs/022, research R5, FR-004/FR-005): chạy JS của gói thật trong WKWebView cô lập.
/// Probe ghi `updateCount++` (gán rồi mới tăng): sau `update` đầu khung hiện "0", sau lần hai hiện "1".
@Suite("Phase P2 — Host custom visual", .serialized)
@MainActor
struct CustomVisualHostTests {
    static let dataView = #"{"metadata":{"columns":[{"displayName":"Country","queryName":"Financials.Country","roles":{"category":true},"isMeasure":false,"index":0,"type":{"text":true}},{"displayName":"Sum of Sales","queryName":"Sum(Financials.Sales)","roles":{"measure":true},"isMeasure":true,"index":1,"type":{"numeric":true}}]},"categorical":{"categories":[{"source":{"displayName":"Country","queryName":"Financials.Country","roles":{"category":true}},"values":["USA","France"]}],"values":[{"source":{"displayName":"Sum of Sales","queryName":"Sum(Financials.Sales)","roles":{"measure":true}},"values":[250,99]}]}}"#

    private func host() async throws -> CustomVisualHost {
        let package = try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz))
        let host = try await CustomVisualHost.make()
        host.load(package: package, palette: ["#118DFF", "#12239E"], locale: "en-US")
        return host
    }

    /// Chờ một sự kiện của host (tối đa `seconds`).
    private func next(_ host: CustomVisualHost, seconds: Double = 5, _ trigger: () -> Void) async -> CustomVisualHost.Event? {
        await withCheckedContinuation { (continuation: CheckedContinuation<CustomVisualHost.Event?, Never>) in
            var done = false
            host.onEvent = { event in
                guard !done else { return }
                done = true
                continuation.resume(returning: event)
            }
            trigger()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(seconds))
                guard !done else { return }
                done = true
                continuation.resume(returning: nil)
            }
        }
    }

    private func text(_ host: CustomVisualHost) async throws -> String {
        try await host.webView.evaluateJavaScript("document.body.innerText") as? String ?? ""
    }

    @Test("biproProbe: create + update → rendered < 2 s; update lần hai đếm tiếp")
    func rendersProbe() async throws {
        let host = try await host()
        let start = ContinuousClock.now
        let first = await next(host) { host.update(dataViewJSON: Self.dataView, width: 300, height: 300) }
        #expect(first == .rendered)
        #expect(ContinuousClock.now - start < .seconds(2))
        #expect(try await text(host).contains("Update count:0"))

        let second = await next(host) { host.update(dataViewJSON: Self.dataView, width: 320, height: 300) }
        #expect(second == .rendered)
        #expect(try await text(host).contains("Update count:1"))
    }

    @Test("Chặn mạng: fetch https, fetch file://, ảnh https đều bị từ chối")
    func blocksNetwork() async throws {
        let host = try await host()
        _ = await next(host) { host.update(dataViewJSON: Self.dataView, width: 300, height: 300) }
        let script = """
        const out = [];
        try { await fetch("https://example.com/x"); out.push("https-ok"); } catch (e) { out.push("https-blocked"); }
        try { await fetch("file:///etc/hosts"); out.push("file-ok"); } catch (e) { out.push("file-blocked"); }
        out.push(await new Promise(r => { const i = new Image(); i.onload = () => r("img-ok"); i.onerror = () => r("img-blocked");
                                           i.src = "https://example.com/a.png"; setTimeout(() => r("img-blocked"), 3000); }));
        return out;
        """
        let result = try await host.webView.callAsyncJavaScript(script, contentWorld: .page) as? [String]
        #expect(result == ["https-blocked", "file-blocked", "img-blocked"])
    }

    @Test("Lỗi JS và renderingFailed → sự kiện lỗi")
    func reportsErrors() async throws {
        let host = try await host()
        _ = await next(host) { host.update(dataViewJSON: Self.dataView, width: 300, height: 300) }
        let thrown = await next(host) { host.webView.evaluateJavaScript("setTimeout(() => { throw new Error('boom') }, 0)") }
        guard case .error? = thrown else { Issue.record("phải có sự kiện lỗi"); return }   // WebKit che thông điệp của script tiêm vào
        let failed = await next(host) { host.webView.evaluateJavaScript("window.__bipro.host.eventService.renderingFailed({}, 'boom')") }
        #expect(failed == .error("boom"))
    }

    @Test("Chọn điểm: selectionManager.select(withCategory 1) → biproSelect [1]; clear → bỏ chọn")
    func selection() async throws {
        let host = try await host()
        _ = await next(host) { host.update(dataViewJSON: Self.dataView, width: 300, height: 300) }
        let select = """
        const h = window.__bipro.host; const id = h.createSelectionIdBuilder().withCategory({}, 1).createSelectionId();
        h.createSelectionManager().select(id);
        """
        #expect(await next(host) { host.webView.evaluateJavaScript(select) } == .select([1]))
        #expect(await next(host) { host.webView.evaluateJavaScript("window.__bipro.host.createSelectionManager().clear()") } == .select([]))
    }
}
