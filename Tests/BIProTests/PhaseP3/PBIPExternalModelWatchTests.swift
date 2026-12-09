import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// specs/023 US2: mô hình dùng chung nằm ngoài thư mục dự án (`definition.pbir` có `byPath` trỏ ra ngoài, như QUAN-SAT §5).
@Suite("Phase P3 — Theo dõi mô hình dùng chung", .serialized)
@MainActor
struct PBIPExternalModelWatchTests {
    static let fin = "definition/tables/Financials.tmdl"

    /// Bản chép `pbip-desktop` có thư mục mô hình dời sang `../Shared/cvproj.SemanticModel`. Trả tệp `.pbip`, thư mục mô hình, thư
    /// mục chứa mô hình.
    func externalProject() throws -> (pbip: URL, model: URL, shared: URL) {
        let fm = FileManager.default
        let pbip = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
        let root = pbip.deletingLastPathComponent()
        let shared = root.deletingLastPathComponent().appendingPathComponent("Shared", isDirectory: true).resolvingSymlinksInPath()
        try fm.createDirectory(at: shared, withIntermediateDirectories: true)
        let model = shared.appendingPathComponent("cvproj.SemanticModel", isDirectory: true)
        try fm.moveItem(at: root.appendingPathComponent("cvproj.SemanticModel"), to: model)
        try Data(#"{"version":"4.0","datasetReference":{"byPath":{"path":"../../Shared/cvproj.SemanticModel"}}}"#.utf8)
            .write(to: root.appendingPathComponent("cvproj.Report/definition.pbir"))
        return (pbip, model, shared)
    }

    func open(_ pbip: URL, watch: Bool = false) async throws -> DocumentState {
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        #expect(opened.project.externalModelReference == "../../Shared/cvproj.SemanticModel")
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: watch, protectedTMDL: opened.protectedTMDL)
        return state
    }

    func append(_ text: String, to url: URL) throws {
        let old = try String(contentsOf: url, encoding: .utf8)
        try (old + text).write(to: url, atomically: true, encoding: .utf8)
    }

    /// Chờ tới khi `condition` đúng hoặc hết `seconds`.
    func wait(_ seconds: Double, until condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    // MARK: T018 — vân tay nhiều gốc

    @Test("Vân tay gồm mô hình ngoài: sửa TMDL ngoài thì bật cờ; tệp lạ cạnh mô hình, .pbi/, diagramLayout thì không (FR-007, FR-010)")
    func fingerprintCoversExternalModel() async throws {
        let (pbip, model, shared) = try externalProject()
        let state = try await open(pbip)
        defer { PBIPOpener.discard(state.fileURL!) }
        let labels = PBIPFingerprint.scopes(for: try #require(state.pbip.project), pbipURL: pbip).map(\.label)
        #expect(labels.count == 2)

        try Data("# ghi chú".utf8).write(to: shared.appendingPathComponent("notes.md"))
        try Data("{}".utf8).write(to: model.appendingPathComponent(".pbi/editorSettings.json"))
        try Data("{}".utf8).write(to: model.appendingPathComponent("diagramLayout.json"))
        state.checkPBIPFolder()
        #expect(state.pbipHasExternalChanges == false)

        try append("\n", to: model.appendingPathComponent(Self.fin))
        state.checkPBIPFolder()
        #expect(state.pbipHasExternalChanges)
    }

    @Test("10 lần BI Pro tự lưu (có ghi vào mô hình ngoài) không bật cờ (FR-008, SC-004)")
    func ownSavesAreNotExternal() async throws {
        let (pbip, model, _) = try externalProject()
        let state = try await open(pbip)
        defer { PBIPOpener.discard(state.fileURL!) }
        let editor = try #require(state.modelEditor)
        let before = try String(contentsOf: model.appendingPathComponent(Self.fin), encoding: .utf8)
        for i in 0..<10 {
            #expect(editor.apply(.updateMeasure(table: "Financials", name: "Total Sales", patch: MeasurePatch(formatString: .set("$#,0.\(i)")))) == nil)
            try state.saveToPBIPProject()
            state.checkPBIPFolder()
            #expect(state.pbipHasExternalChanges == false, "lần \(i)")
        }
        let after = try String(contentsOf: model.appendingPathComponent(Self.fin), encoding: .utf8)
        #expect(after != before && after.contains("formatString: $#,0.9\r\n"))
    }

    @Test("⌘S sau khi mô hình ngoài đổi bên ngoài ném externalChanges, ghi đè thì lưu được (FR-009)")
    func saveAfterExternalChangeAsks() async throws {
        let (pbip, model, _) = try externalProject()
        let state = try await open(pbip)
        defer { PBIPOpener.discard(state.fileURL!) }
        try append("\n", to: model.appendingPathComponent(Self.fin))
        #expect(throws: PBIPSaveError.externalChanges) { try state.saveToPBIPProject() }
        try state.saveToPBIPProject(overwritingExternalChanges: true)
        state.checkPBIPFolder()
        #expect(state.pbipHasExternalChanges == false)
    }

    // MARK: T020 — FSEvents nhiều thư mục

    @Test("Sửa tệp trong mô hình ngoài 10 lần: lần nào banner cũng bật trong ≤ 10 s (SC-004)")
    func watcherSeesExternalModel() async throws {
        let (pbip, model, _) = try externalProject()
        let state = try await open(pbip, watch: true)
        defer { state.detachPBIPProject(); PBIPOpener.discard(state.fileURL!) }
        // Sự kiện của lần chép fixture ngay trước có thể đến muộn: chờ yên rồi mới bắt đầu.
        try await Task.sleep(for: .milliseconds(1500))
        state.pbipHasExternalChanges = false
        for i in 0..<10 {
            try append("\n", to: model.appendingPathComponent(Self.fin))
            #expect(await wait(10) { state.pbipHasExternalChanges }, "lần \(i)")
            try state.saveToPBIPProject(overwritingExternalChanges: true)
            try await Task.sleep(for: .milliseconds(1500))
            #expect(state.pbipHasExternalChanges == false, "lần \(i): báo nhầm sau khi BI Pro tự lưu")
        }
    }

    // MARK: T022 — áp dụng thay đổi ngoài, mô hình ngoài bị xoá

    @Test("Áp dụng thay đổi ngoài nạp lại mô hình ngoài: đổi tên measure trong .tmdl ngoài thì thấy tên mới")
    func applyReloadsExternalModel() async throws {
        let (pbip, model, _) = try externalProject()
        let state = try await open(pbip)
        defer { PBIPOpener.discard(state.fileURL!) }
        let url = model.appendingPathComponent(Self.fin)
        let text = try String(contentsOf: url, encoding: .utf8)
        try text.replacingOccurrences(of: "measure 'Total Profit' =", with: "measure 'Lãi' =").write(to: url, atomically: true, encoding: .utf8)
        state.checkPBIPFolder()
        #expect(state.pbipHasExternalChanges)
        let next = try #require(await state.applyExternalPBIPChanges(confirm: { true }, showWarnings: { _ in }))
        defer { if let working = next.fileURL { PBIPOpener.discard(working) } }
        let measures = next.workspace.metadata?.measures.map(\.name) ?? []
        #expect(measures.contains("Lãi") && !measures.contains("Total Profit"), "\(measures)")
        #expect(next.pbipHasExternalChanges == false)
    }

    @Test("Mô hình ngoài bị xoá: mở báo lỗi nêu rõ đường dẫn mô hình")
    func missingExternalModelReportsPath() async throws {
        let (pbip, model, _) = try externalProject()
        try FileManager.default.removeItem(at: model)
        do {
            _ = try await PBIPOpener.open(pbipURL: pbip)
            Issue.record("Mở được dự án thiếu mô hình")
        } catch {
            #expect("\(error)".contains("Shared/cvproj.SemanticModel"), "\(error)")
        }
    }
}
