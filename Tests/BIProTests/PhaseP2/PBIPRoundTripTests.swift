import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T036/T035 (specs/022, FR-010/011, SC-006): mở dự án, sửa, ⌘S về dự án; thay đổi ngoài → banner → áp dụng.
@Suite("Phase P2 — Vòng lưu dự án .pbip", .serialized)
@MainActor
struct PBIPRoundTripTests {
    static let pageID = "2b830d99f17c7f1c7d9b"

    private func openProject() async throws -> (DocumentState, URL) {
        let pbip = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false)
        return (state, pbip)
    }

    private func snapshot(_ root: URL) -> [String: Data] {
        var out: [String: Data] = [:]
        for rel in PBIPReader.files(under: root) { out[rel] = try? Data(contentsOf: root.appendingPathComponent(rel)) }
        return out
    }

    @Test("Đổi tên trang, lưu về dự án → page.json có tên mới, không tạo .pbix, tệp khác giữ nguyên byte")
    func savesBackToProject() async throws {
        let (state, pbip) = try await openProject()
        defer { PBIPOpener.discard(state.fileURL!) }
        let root = pbip.deletingLastPathComponent()
        let before = snapshot(root)
        // Desktop 2.160 (T067, 2026-12-08): tiêu đề cửa sổ dự án chỉ là tên dự án (`MainWindowTitle` = "cvproj").
        #expect(state.pbipTitle == "cvproj")
        _ = state.layout.renamePage(Self.pageID, to: "Trang đổi tên")
        try state.saveToPBIPProject()
        #expect(!state.layout.isDirty)
        let after = snapshot(root)
        #expect(!after.keys.contains { $0.hasSuffix(".pbix") })
        let pageRel = "cvproj.Report/definition/pages/\(Self.pageID)/page.json"
        #expect(String(decoding: after[pageRel] ?? Data(), as: UTF8.self).contains("Trang đổi tên"))
        let changed = Set(after.keys.filter { after[$0] != before[$0] })
        #expect(changed == [pageRel], "tệp đổi: \(changed.sorted())")
        #expect(state.pbipHasExternalChanges == false)
    }

    @Test("Lưu thành từ dự án: mở ở thư mục chứa dự án, không ở thư mục tạm; ghi vào thư mục tạm của bản làm việc bị từ chối")
    func saveAsNeverTargetsWorkingFolder() async throws {
        let (state, pbip) = try await openProject()
        defer { PBIPOpener.discard(state.fileURL!) }
        let defaults = state.saveAsDefaults
        #expect(defaults.directory.standardizedFileURL == pbip.deletingLastPathComponent().standardizedFileURL)
        #expect(defaults.name == "cvproj.pbix")
        #expect(DocumentState.isWorkingFolder(state.fileURL!))
        #expect(!DocumentState.isWorkingFolder(pbip))
        let inTemp = state.fileURL!.deletingLastPathComponent().appendingPathComponent("copy.pbip")
        #expect(throws: (any Error).self) { try state.saveToPBIPProject(at: inTemp) }
    }

    @Test("10 lần lưu liên tiếp → vân tay không báo thay đổi ngoài")
    func ownSavesAreNotExternal() async throws {
        let (state, _) = try await openProject()
        defer { PBIPOpener.discard(state.fileURL!) }
        for i in 0..<10 {
            _ = state.layout.renamePage(Self.pageID, to: "Lần \(i)")
            try state.saveToPBIPProject()
            state.checkPBIPFolder()
        }
        #expect(state.pbipHasExternalChanges == false)
    }

    @Test("Sửa page.json ngoài → có thay đổi; áp dụng (không sửa dở) → tải lại thấy tên mới, giữ trang")
    func appliesExternalChanges() async throws {
        let (state, pbip) = try await openProject()
        let page = pbip.deletingLastPathComponent().appendingPathComponent("cvproj.Report/definition/pages/\(Self.pageID)/page.json")
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: page)) as? [String: Any])
        object["displayName"] = "Sửa ngoài"
        try JSONSerialization.data(withJSONObject: object).write(to: page)
        state.checkPBIPFolder()
        #expect(state.pbipHasExternalChanges)

        var replaced: DocumentState?
        state.pbip.replace = { replaced = $0 }
        state.pageID = Self.pageID
        let next = try #require(await state.applyExternalPBIPChanges(confirm: { Issue.record("không được hỏi"); return false },
                                                                    showWarnings: { if !$0.isEmpty { Issue.record("cảnh báo: \($0)") } }))
        defer { PBIPOpener.discard(next.fileURL!) }
        #expect(replaced === next)
        #expect(next.layout.pages.first { $0.id == Self.pageID }?.displayName == "Sửa ngoài")
        #expect(next.pageID == Self.pageID)
        #expect(next.pbipHasExternalChanges == false)
        #expect(state.pbipProjectURL == nil)
    }

    /// Review 2026-12-08 #6: thư mục dự án đã đổi bên ngoài (banner đang hiện) thì ⌘S không lặng lẽ ghi đè; chỉ ghi khi người dùng
    /// chọn ghi đè.
    @Test("Thư mục đổi bên ngoài → lưu bị chặn, tệp ngoài giữ nguyên; chọn ghi đè thì ghi")
    func saveRefusesToOverwriteExternalChanges() async throws {
        let (state, pbip) = try await openProject()
        defer { PBIPOpener.discard(state.fileURL!) }
        let page = pbip.deletingLastPathComponent().appendingPathComponent("cvproj.Report/definition/pages/\(Self.pageID)/page.json")
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: page)) as? [String: Any])
        object["displayName"] = "Sửa ngoài"
        let external = try JSONSerialization.data(withJSONObject: object)
        try external.write(to: page)
        _ = state.layout.renamePage(Self.pageID, to: "Sửa trong BI Pro")
        #expect(throws: PBIPSaveError.externalChanges) { try state.saveToPBIPProject() }
        #expect(state.pbipHasExternalChanges)
        #expect(try Data(contentsOf: page) == external)
        try state.saveToPBIPProject(overwritingExternalChanges: true)
        #expect(!state.pbipHasExternalChanges)
        #expect(String(decoding: try Data(contentsOf: page), as: UTF8.self).contains("Sửa trong BI Pro"))
    }

    /// Review 2026-12-08 #9: Backstage ▸ Lưu bản sao ▸ .pbip ghi bản sao có thay đổi đang sửa, nhưng tài liệu vẫn gắn dự án cũ, vẫn
    /// còn thay đổi chưa lưu, dự án cũ không bị ghi.
    @Test("Lưu bản sao .pbip: bản sao có thay đổi; tài liệu giữ dự án cũ và trạng thái chưa lưu")
    func exportCopyLeavesDocumentAlone() async throws {
        let (state, pbip) = try await openProject()
        defer { PBIPOpener.discard(state.fileURL!) }
        let page = pbip.deletingLastPathComponent().appendingPathComponent("cvproj.Report/definition/pages/\(Self.pageID)/page.json")
        let before = try Data(contentsOf: page)
        let workingBefore = try Data(contentsOf: state.fileURL!)
        _ = state.layout.renamePage(Self.pageID, to: "Bản sao")
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-pbip-copy-\(UUID().uuidString)/Copy.pbip")
        try state.writePBIPCopy(to: copy)
        let copied = copy.deletingLastPathComponent().appendingPathComponent("Copy.Report/definition/pages/\(Self.pageID)/page.json")
        #expect(String(decoding: try Data(contentsOf: copied), as: UTF8.self).contains("Bản sao"))
        #expect(state.pbipProjectURL == pbip)
        #expect(state.layout.isDirty)
        #expect(try Data(contentsOf: page) == before)
        #expect(try Data(contentsOf: state.fileURL!) == workingBefore)
    }

    @Test("Có thay đổi chưa lưu → hỏi; huỷ thì giữ tài liệu")
    func asksBeforeDiscardingEdits() async throws {
        let (state, _) = try await openProject()
        defer { PBIPOpener.discard(state.fileURL!) }
        _ = state.layout.renamePage(Self.pageID, to: "Chưa lưu")
        var asked = 0
        let next = await state.applyExternalPBIPChanges(confirm: { asked += 1; return false }, showWarnings: { _ in })
        #expect(next == nil)
        #expect(asked == 1)
        #expect(state.layout.isDirty)
        #expect(state.pbipProjectURL != nil)
    }
}
