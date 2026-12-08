import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Hai báo cáo nhúng hai phiên bản khác nhau của cùng một custom visual (cùng guid): mỗi báo cáo truy vấn theo gói của chính nó,
/// không theo gói của báo cáo mở sau.
@Suite("Phase P2 — Gói custom visual theo từng tài liệu")
@MainActor
struct CustomVisualPerDocumentTests {
    private func packages() throws -> (v1: PBIVizPackage, v2: PBIVizPackage) {
        let v1 = try PBIVizReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.probePBIViz))
        var json = try #require(try JSONSerialization.jsonObject(with: v1.rawPbivizJSON) as? [String: Any])
        var caps = try #require(json["capabilities"] as? [String: Any])
        caps["dataViewMappings"] = [["table": ["rows": ["select": [["for": ["in": "category"]], ["for": ["in": "measure"]]]]]]]
        json["capabilities"] = caps
        let v2 = try PBIVizReader.package(pbivizJSON: try JSONSerialization.data(withJSONObject: json), packageJSON: v1.packageJSON)
        return (v1, v2)
    }

    @Test("Truy vấn dùng gói của tài liệu dù sổ chung đang giữ phiên bản khác cùng guid")
    func queryUsesDocumentPackage() throws {
        let (v1, v2) = try packages()
        #expect(v1.guid == v2.guid)
        let visual = ReportVisual(id: "cv1", type: v1.guid, x: 0, y: 0, width: 300, height: 300)
        CustomVisualRegistry.register(v2)   // báo cáo khác mở sau
        defer { CustomVisualRegistry.register(v1) }
        #expect(try ReportInteraction.queryVisual(for: visual, package: v1).type == "clusteredColumnChart")
        #expect(try ReportInteraction.queryVisual(for: visual, package: v2).type == "tableEx")
    }
}
