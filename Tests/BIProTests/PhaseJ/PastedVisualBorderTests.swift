import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Phase J (T008, FR-003): viền chỉ bật cho visual **mới tạo**; visual có sẵn trong tệp và bản dán/nhân bản giữ nguyên khối viền của nguồn.
@Suite("PhaseJ — Viền khi dán và nhân bản", .serialized) @MainActor struct PastedVisualBorderTests {
    typealias S = SyntheticReport

    private func hasBorder(_ editor: LayoutEditor, _ id: String) -> Bool {
        guard let data = editor.visualJSONBytes(pageID: "p1", visualID: id),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let visual = root["visual"] as? [String: Any] else { return false }
        return (visual["visualContainerObjects"] as? [String: Any])?["border"] != nil
    }

    @Test("Visual có sẵn không bị thêm viền; nhân bản và cắt/dán giữ đúng như nguồn")
    func copiesKeepSourceBorder() throws {
        let env = try BookmarkFilterSavingTests.Env(); defer { env.cleanUp() }
        let e = env.editor
        #expect(!hasBorder(e, S.a1), "visual của tệp không được tự thêm viền")

        let plainCopy = try #require(e.duplicate([S.a1]).first)
        #expect(!hasBorder(e, plainCopy), "bản sao của visual không viền phải không viền")

        let fresh = try #require(e.insertVisual(type: "clusteredColumnChart", visibleRect: nil))
        #expect(hasBorder(e, fresh), "visual mới tạo có viền")
        let borderedCopy = try #require(e.duplicate([fresh]).first)
        #expect(hasBorder(e, borderedCopy))

        e.select(fresh)
        e.cut()
        let pasted = try #require(e.paste().first)
        #expect(hasBorder(e, pasted), "dán lại visual có viền giữ viền")
    }

    @Test("Mở rồi lưu không sửa: tệp không đổi byte (visual cũ không bị thêm viền)")
    func untouchedRoundTrip() throws {
        let env = try BookmarkFilterSavingTests.Env(); defer { env.cleanUp() }
        let changes = try env.changes()
        #expect(changes.reportParts.isEmpty && changes.addedParts.isEmpty)
    }
}
