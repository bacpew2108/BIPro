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
}
