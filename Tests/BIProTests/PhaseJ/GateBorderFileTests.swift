import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Phase J (T013): tạo tệp cho cổng Power BI Desktop (một bảng Enter Data + biểu đồ cột có trường, visual mới có viền).
/// Chỉ chạy khi đặt `BIPRO_J_GATE=1`; ghi `build/j-out/gate-border.pbix`.
@Suite("PhaseJ — Tệp cổng viền", .serialized, .enabled(if: ProcessInfo.processInfo.environment["BIPRO_J_GATE"] != nil))
@MainActor struct GateBorderFileTests {
    @Test("Tạo build/j-out/gate-border.pbix")
    func makeGateFile() async throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let out = repo.appendingPathComponent("build/j-out", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("phasej-gate-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let untitled = try UntitledDocuments.create(root: scratch)
        let state = DocumentState(workspace: try Workspace(data: Data(contentsOf: untitled)), fileName: untitled.lastPathComponent, fileURL: untitled)

        var table = EnterDataTable(name: "Sales")
        try table.paste("Region\tRevenue\nNorth\t750\nCentral\t640\nSouth\t360\n")
        #expect(await state.loadEnterData(table) == nil)
        let region = try #require(state.workspace.column(table: "Sales", name: "Region"))
        let revenue = try #require(state.workspace.column(table: "Sales", name: "Revenue"))
        let chart = try #require(state.layout.insertVisual(type: "clusteredColumnChart", visibleRect: nil), "\(state.layout.fieldRefusal ?? "")")
        #expect(state.layout.addField(FieldRef(column: region), to: "Category", visual: chart) == nil)
        #expect(state.layout.addField(FieldRef(column: revenue), to: "Y", visual: chart) == nil)

        let target = out.appendingPathComponent("gate-border.pbix")
        try? FileManager.default.removeItem(at: target)
        let outcome = try DocumentSaver.saveUntitled(editor: state.layout, source: untitled, to: target, readOnlyRoots: [],
                                                     backupDirectory: scratch.appendingPathComponent("Backups"))
        #expect(outcome.didWrite)
        let reopened = try Workspace(data: Data(contentsOf: target))
        #expect(reopened.rowCount("Sales") == 3)
        #expect(reopened.report.pages.first?.visuals.count == 1)
    }
}
