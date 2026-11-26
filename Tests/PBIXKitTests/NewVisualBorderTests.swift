import Foundation
import Testing
@testable import PBIXKit

/// Phase J (T006, FR-002): visual dữ liệu mới tạo có viền xám thật (`visualContainerObjects.border`), lưu trong `.pbix`.
/// Power BI mặc định không viền (`docs/phase-j-evidence/vm-j/05`); bật viền là quyết định của người dùng (spec, mục Làm rõ).
/// Hộp chữ, hình khối, ảnh, nút có viền/outline riêng nên không thêm.
@Suite("PhaseJ — Viền visual mới")
struct NewVisualBorderTests {
    static let name = "0123456789abcdef0123"

    private func visual(_ type: String) throws -> [String: Any] {
        let data = try PBIRNewVisual.makeJSON(name: Self.name, type: type, x: 0, y: 0, width: 300, height: 200, z: 1000, schema: nil)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require(root["visual"] as? [String: Any])
    }

    private func literal(_ node: Any?) -> String? {
        ((node as? [String: Any])?["expr"] as? [String: Any]).flatMap { ($0["Literal"] as? [String: Any])?["Value"] as? String }
    }

    @Test("Visual dữ liệu và slicer: border.show = true, màu #B3B3B3", arguments: ["clusteredColumnChart", "slicer", "tableEx", "card", "lineChart", "pieChart"])
    func dataVisualsHaveGrayBorder(type: String) throws {
        let v = try visual(type)
        let border = try #require((v["visualContainerObjects"] as? [String: Any])?["border"] as? [[String: Any]])
        let props = try #require(border.first?["properties"] as? [String: Any])
        #expect(literal(props["show"]) == "true")
        let color = ((props["color"] as? [String: Any])?["solid"] as? [String: Any])?["color"]
        #expect(literal(color) == "'#B3B3B3'")
        // Cổng VM (T013): Desktop bo 8 px khi tệp không ghi bán kính, BI Pro vẽ 0 — ghi hẳn để hai bên giống nhau.
        #expect(literal(props["radius"]) == "8D")
        #expect(v["drillFilterOtherVisuals"] as? Bool == true)
    }

    @Test("Hộp chữ, hình khối, ảnh, nút: không thêm viền", arguments: ["textbox", "shape", "image", "actionButton", "pageNavigator", "bookmarkNavigator"])
    func decorativeVisualsHaveNoBorder(type: String) throws {
        #expect(try visual(type)["visualContainerObjects"] == nil)
    }
}
