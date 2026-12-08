import ColumnStore
import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase O — End-to-End PBIX / PBIT / PBIP / XLSX Gate Round-Trip")
struct PhaseOGateRoundTripTests {
    @Test @MainActor func generatesValidPhaseOGateArtifactsAndRoundTrips() async throws {
        let blank = try NewDocument.blank()
        let workspace = try Workspace(data: blank)
        let state = DocumentState(workspace: workspace, fileName: "PhaseO_Financials.pbix")
        state.mode = .report
        state.editMode = true

        // 1. Nhóm 1 (O1-04): Nạp bộ dữ liệu mẫu Financials (16 cột + 3 measure)
        let loadErr = state.loadSampleFinancialsDataset()
        #expect(loadErr == nil)
        #expect(state.workspace.userTables.contains { $0.name == "Financials" })

        // 2. Chèn 1 Clustered Column Chart + gán trường + đặt thuộc tính O3-01 (subTitle, divider, dropShadow)
        let chartID = try #require(state.insertVisual("clusteredColumnChart"))
        #expect(state.layout.setFormat(.text("Sales by Country (0.4 Beta)"), scope: .container, object: "title", property: "text", visual: chartID) == nil)
        #expect(state.layout.setFormat(.bool(true), scope: .container, object: "subTitle", property: "show", visual: chartID) == nil)
        #expect(state.layout.setFormat(.text("Phase O Gate — Financials Sample"), scope: .container, object: "subTitle", property: "text", visual: chartID) == nil)
        #expect(state.layout.setFormat(.bool(true), scope: .container, object: "divider", property: "show", visual: chartID) == nil)
        #expect(state.layout.setFormat(.bool(true), scope: .container, object: "dropShadow", property: "show", visual: chartID) == nil)
        #expect(state.layout.addField(FieldRef(kind: .column, entity: "Financials", property: "Country", family: .text), to: "Category", visual: chartID) == nil)
        #expect(state.layout.addField(FieldRef(kind: .measure, entity: "Financials", property: "Total Sales"), to: "Y", visual: chartID) == nil)

        // 3. Lưu sang PBIX thật bằng PBIXWriter
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("bipro-phaseo-gate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let srcURL = tmpDir.appendingPathComponent("blank.pbix")
        let pbixURL = tmpDir.appendingPathComponent("PhaseO_Financials.pbix")
        try blank.write(to: srcURL)
        let changes = try state.layout.makeChanges(archive: workspace.pbix.archive)
        _ = try PBIXWriter.save(source: srcURL, to: pbixURL, changes: changes)

        // Mở lại kiểm chứng PBIX
        let reopened = try Workspace(data: Data(contentsOf: pbixURL))
        #expect(reopened.userTables.contains { $0.name == "Financials" })
        #expect(reopened.report.pages.first?.visuals.count == 1)

        // 4. Xuất PBIT từ PBIX (O4-01)
        let pbitURL = tmpDir.appendingPathComponent("PhaseO_Template.pbit")
        let pbitPkg = try PBITWriter.exportFromPBIX(archive: reopened.pbix.archive, metadata: reopened.metadata)
        try PBITWriter.write(pbitPkg, to: pbitURL)
        let readPBIT = try PBITReader.read(pbitURL: pbitURL)
        #expect(!readPBIT.reportParts.isEmpty)

        // 5. Xuất PBIP từ PBIX (O4-01)
        let pbipDir = tmpDir.appendingPathComponent("PhaseO_Project", isDirectory: true)
        let pbipURL = pbipDir.appendingPathComponent("PhaseO_Project.pbip")
        var reportFiles: [String: Data] = [:]
        for entry in reopened.pbix.archive.entries where entry.path.hasPrefix("Report/") {
            if let bytes = try? reopened.pbix.archive.read(entry) {
                reportFiles[String(entry.path.dropFirst("Report/".count))] = bytes
            }
        }
        var tmdlFiles: [String: String] = [:]
        for doc in reopened.tmdlDocuments {
            tmdlFiles[doc.path] = doc.text
        }
        let pbipDoc = PBIPProject(name: "PhaseO_Project", reportFiles: reportFiles, tmdlFiles: tmdlFiles)
        try PBIPWriter.write(pbipDoc, to: pbipURL)
        let readPBIP = try PBIPReader.read(pbipFileURL: pbipURL)
        #expect(readPBIP.name == "PhaseO_Project")
        #expect(!readPBIP.reportFiles.isEmpty)
        #expect(!readPBIP.tmdlFiles.isEmpty)

        // 6. Xuất XLSX mẫu (O4-02)
        let sample = SampleDatasetBuilder.buildFinancialsDataset()
        let xlsxBytes = try XLSXExporter.export(table: sample.data, sheetName: "Financials")
        #expect(!xlsxBytes.isEmpty)

        // Dump ra thư mục cổng VM nếu có biến môi trường
        if let dumpDir = ProcessInfo.processInfo.environment["BIPRO_DUMP_PHASEO_GATE_DIR"], !dumpDir.isEmpty {
            let out = URL(fileURLWithPath: dumpDir, isDirectory: true)
            try? FileManager.default.removeItem(at: out)
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: pbixURL, to: out.appendingPathComponent("PhaseO_Financials.pbix"))
            try FileManager.default.copyItem(at: pbitURL, to: out.appendingPathComponent("PhaseO_Template.pbit"))
            try FileManager.default.copyItem(at: pbipDir, to: out.appendingPathComponent("PhaseO_Project"))
            try xlsxBytes.write(to: out.appendingPathComponent("PhaseO_Financials.xlsx"))
        }
    }
}
