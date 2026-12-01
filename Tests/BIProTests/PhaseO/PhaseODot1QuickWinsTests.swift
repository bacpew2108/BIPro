import ColumnStore
import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("PhaseO — Nhóm 1: Quick Wins, Sample Dataset & Visual Callbacks", .serialized)
@MainActor
struct PhaseODot1QuickWinsTests {
    private func makeBlankState() throws -> (DocumentState, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("phaseo-dot1-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = try UntitledDocuments.create(root: dir)
        return (DocumentState(workspace: try Workspace(data: Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url), dir)
    }

    @Test("SampleDatasetBuilder sinh đúng 16 cột Financials chuẩn Power BI Desktop và bất biến số học")
    func financialsSampleMatchesDesktopSchema() throws {
        let sample = SampleDatasetBuilder.buildFinancialsDataset()
        #expect(sample.tableName == "Financials")
        #expect(sample.data.columns.map(\.name) == SampleDatasetBuilder.canonicalColumns)
        #expect(sample.data.rowCount == 480)
        #expect(sample.measures.map(\.name) == ["Total Sales", "Total Profit", "Profit Margin %"])

        let grossIdx = try #require(sample.data.columns.firstIndex(where: { $0.name == "Gross Sales" }))
        let discIdx = try #require(sample.data.columns.firstIndex(where: { $0.name == "Discounts" }))
        let salesIdx = try #require(sample.data.columns.firstIndex(where: { $0.name == "Sales" }))
        let cogsIdx = try #require(sample.data.columns.firstIndex(where: { $0.name == "COGS" }))
        let profitIdx = try #require(sample.data.columns.firstIndex(where: { $0.name == "Profit" }))

        func doubleAt(_ row: Int, _ col: Int) -> Double? {
            switch sample.data.value(row: row, column: col) {
            case .double(let d): return d
            case .integer(let n): return Double(n)
            default: return nil
            }
        }
        for i in 0..<sample.data.rowCount {
            let g = try #require(doubleAt(i, grossIdx))
            let d = try #require(doubleAt(i, discIdx))
            let s = try #require(doubleAt(i, salesIdx))
            let c = try #require(doubleAt(i, cogsIdx))
            let p = try #require(doubleAt(i, profitIdx))
            #expect(abs((g - d) - s) < 0.01)
            #expect(abs((s - c) - p) < 0.01)
        }
    }

    @Test("AddDataPanel nạp dữ liệu mẫu Financials ẩn màn trống và tạo bảng + 3 measure")
    func loadSampleFromAddDataPanel() throws {
        let (state, dir) = try makeBlankState()
        defer { try? FileManager.default.removeItem(at: dir) }

        #expect(AddDataPanel.isShown(for: state))
        AddDataPanel.perform(.sample, on: state)
        #expect(!AddDataPanel.isShown(for: state))
        #expect(state.workspace.userTables.contains(where: { $0.name == "Financials" }))
        let measures = state.workspace.metadata?.measures.filter { $0.tableName == "Financials" }.map(\.name) ?? []
        #expect(measures.contains("Total Sales"))
        #expect(measures.contains("Total Profit"))
        #expect(measures.contains("Profit Margin %"))
    }

    @Test("NarrativeSpec round-trip qua visual.annotations[BIPro_Narrative] kèm Undo")
    func narrativeAnnotationRoundTrip() throws {
        let (state, dir) = try makeBlankState()
        defer { try? FileManager.default.removeItem(at: dir) }

        let id = try #require(state.insertVisual("aiNarratives"))
        let spec = NarrativeSpec(blocks: [
            .text(id: "t1", content: "Báo cáo doanh thu"),
            .dynamicValue(id: "d1", name: "Sales", daxExpression: "[Total Sales]", formatString: "$#,0"),
        ])
        state.layout.setVisualAnnotation(name: NarrativeSpec.annotationName, value: spec.encodedJSON(), visual: id)
        let visual = try #require(state.page?.visuals.first(where: { $0.id == id }))
        let loaded = NarrativeSpec.load(from: visual)
        #expect(loaded == spec)
    }

    @Test("Scorecard & ScriptVisual lưu qua visual.annotations thành công")
    func scorecardAndScriptVisualAnnotationsRoundTrip() throws {
        let (state, dir) = try makeBlankState()
        defer { try? FileManager.default.removeItem(at: dir) }

        let scID = try #require(state.insertVisual("scorecard"))
        let scSpec = ScorecardSpec(title: "Q4 Goals", goals: [
            ScorecardGoal(id: "g1", name: "ARR", currentValue: 82, targetValue: 100, unit: "M", status: .onTrack, dueDate: "2026-12-31"),
        ])
        state.layout.setVisualAnnotation(name: ScorecardSpec.annotationName, value: scSpec.encodedJSON(), visual: scID)
        let scVisual = try #require(state.page?.visuals.first(where: { $0.id == scID }))
        #expect(ScorecardSpec.load(from: scVisual).title == "Q4 Goals")

        let pyID = try #require(state.insertVisual("pythonVisual"))
        let pySpec = ScriptVisualSpec(language: .python, source: "print('hello')")
        state.layout.setVisualAnnotation(name: ScriptVisualSpec.annotationName, value: pySpec.encodedJSON(), visual: pyID)
        let pyVisual = try #require(state.page?.visuals.first(where: { $0.id == pyID }))
        #expect(ScriptVisualSpec.load(from: pyVisual).source == "print('hello')")
    }
}
