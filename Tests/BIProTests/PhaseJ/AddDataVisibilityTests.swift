import Foundation
import Testing
@testable import BIPro

/// Phase J (T007, FR-001, FR-001a): màn "Add data to your report" chỉ hiện khi chưa có bảng **và** trang chưa có visual; trang có
/// visual mà chưa có bảng thì hiện dải "Cần dữ liệu để dựng visual" đóng được (quan sát VM 2026-11-26, `docs/phase-j-evidence/vm-j/01`, `02`).
@Suite("PhaseJ — Màn thêm dữ liệu khi có visual", .serialized) @MainActor struct AddDataVisibilityTests {
    private func newDocument() throws -> (DocumentState, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("phasej-adddata-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = try UntitledDocuments.create(root: root)
        return (DocumentState(workspace: try Workspace(data: Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url), root)
    }

    @Test("Thêm visual: màn Add data ẩn, dải Cần dữ liệu hiện; xoá visual: màn hiện lại")
    func visualHidesPanel() throws {
        let (state, root) = try newDocument(); defer { try? FileManager.default.removeItem(at: root) }
        #expect(AddDataPanel.isShown(for: state))
        #expect(!NeedDataBanner.isShown(for: state))

        let id = try #require(state.layout.insertVisual(type: "clusteredColumnChart", visibleRect: nil), "\(state.layout.fieldRefusal ?? "")")
        #expect(!AddDataPanel.isShown(for: state))
        #expect(NeedDataBanner.isShown(for: state))

        state.layout.delete([id])
        #expect(AddDataPanel.isShown(for: state))
        #expect(!NeedDataBanner.isShown(for: state))

        state.layout.undo()   // visual quay lại
        #expect(!AddDataPanel.isShown(for: state))
    }

    @Test("Đóng dải Cần dữ liệu thì ẩn cho tới khi mở tệp khác")
    func dismissBanner() throws {
        let (state, root) = try newDocument(); defer { try? FileManager.default.removeItem(at: root) }
        _ = try #require(state.layout.insertVisual(type: "clusteredColumnChart", visibleRect: nil))
        state.dismissNeedDataBanner()
        #expect(!NeedDataBanner.isShown(for: state))
        _ = state.layout.insertVisual(type: "lineChart", visibleRect: nil)
        #expect(!NeedDataBanner.isShown(for: state))

        let (other, root2) = try newDocument(); defer { try? FileManager.default.removeItem(at: root2) }
        _ = try #require(other.layout.insertVisual(type: "clusteredColumnChart", visibleRect: nil))
        #expect(NeedDataBanner.isShown(for: other))
    }

    @Test("Có bảng: không màn Add data, không dải, dù trang trống hay có visual")
    func withTableNeither() async throws {
        let (state, root) = try newDocument(); defer { try? FileManager.default.removeItem(at: root) }
        state.showEnterData()
        try state.enterData?.paste("k\n1")
        #expect(await state.loadEnterData(try #require(state.enterData)) == nil)
        #expect(!AddDataPanel.isShown(for: state) && !NeedDataBanner.isShown(for: state))
        _ = try #require(state.layout.insertVisual(type: "clusteredColumnChart", visibleRect: nil))
        #expect(!AddDataPanel.isShown(for: state) && !NeedDataBanner.isShown(for: state))
    }
}
