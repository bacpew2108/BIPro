import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Tin cậy custom visual gắn với nội dung gói, không chỉ guid: tệp khác mang cùng guid mà JS khác thì phải hỏi lại.
@Suite("Phase P2 — Tin cậy custom visual theo nội dung gói")
struct PBIVizTrustTests {
    private func store() -> PBIVizTrustStore {
        let suite = "bipro.test.trust.\(UUID().uuidString)"
        return PBIVizTrustStore(defaults: UserDefaults(suiteName: suite)!)
    }

    private func package(js: String) throws -> PBIVizPackage {
        let original = try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz))
        var json = try #require(try JSONSerialization.jsonObject(with: original.rawPbivizJSON) as? [String: Any])
        var content = try #require(json["content"] as? [String: Any])
        content["js"] = js
        json["content"] = content
        return try PBIVizReader.package(pbivizJSON: try JSONSerialization.data(withJSONObject: json), packageJSON: original.packageJSON)
    }

    @Test("Gói đã tin cậy: chạy không hỏi; cùng guid nhưng JS khác: hỏi lại")
    func trustFollowsPackageBytes() throws {
        let trust = store()
        let original = try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz))
        let spoofed = try package(js: "/* khác */ console.log(1)")
        #expect(spoofed.guid == original.guid)
        #expect(!trust.isTrusted(original))
        trust.trust(original)
        #expect(trust.isTrusted(original))
        #expect(!trust.isTrusted(spoofed))
    }

    /// Review 2026-12-08 #3/#5: khung host chạy lại (và hỏi tin cậy lại) theo nội dung gói. JS đổi một ký tự, cùng độ dài, cùng phần
    /// đầu JSON vẫn phải ra khoá khác (trước đây dùng `Data.hashValue`, chỉ băm 80 byte đầu và độ dài).
    @Test("Khoá chạy host đổi khi JS đổi dù cùng độ dài; chưa tin cậy thì không chạy")
    func hostRunKeyFollowsContent() throws {
        let red = try package(js: "var c = '#ff0000'")
        let green = try package(js: "var c = '#00ff00'")
        #expect(red.rawPbivizJSON.count == green.rawPbivizJSON.count)
        #expect(CustomVisualHostView.runKey(red, trusted: true) != CustomVisualHostView.runKey(green, trusted: true))
        #expect(CustomVisualHostView.runKey(red, trusted: false) == nil)
    }
}

