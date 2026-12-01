import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase P Hướng B — Performance Analyzer 3-Phase & Export JSON (P2-01)")
struct PerformanceAnalyzerTests {
    @Test @MainActor func recordsThreePhasesSortsAndExportsValidJSON() throws {
        let recorder = PerformanceRecorder()
        let e1 = PerfEntry(orderIndex: 0, visualID: "v1", title: "Sales Card", symbol: "rectangle", queryMs: 12, visualDisplayMs: 3, totalMs: 18, daxQuery: "EVALUATE ROW(\"Total\", [Total Sales])")
        let e2 = PerfEntry(orderIndex: 1, visualID: "v2", title: "Country Bar", symbol: "chart.bar", queryMs: 45, visualDisplayMs: 10, totalMs: 65, daxQuery: "EVALUATE SUMMARIZECOLUMNS('Financials'[Country], \"Sales\", [Total Sales])")
        recorder.entries = [e1, e2]

        #expect(e1.otherMs == 3)
        #expect(e2.otherMs == 10)
        #expect(recorder.totalMs == 83)

        recorder.sortMode = .totalDesc
        #expect(recorder.sortedEntries.map(\.visualID) == ["v2", "v1"])

        recorder.sortMode = .actionOrder
        #expect(recorder.sortedEntries.map(\.visualID) == ["v1", "v2"])

        let jsonData = try recorder.exportJSON()
        let root = try #require(JSONSerialization.jsonObject(with: jsonData) as? [String: Any])
        let events = try #require(root["events"] as? [[String: Any]])
        #expect(events.count == 2)
        let firstMetrics = try #require(events[0]["metrics"] as? [String: Any])
        #expect(firstMetrics["QueryText"] as? String == "EVALUATE ROW(\"Total\", [Total Sales])")
        #expect(firstMetrics["daxQueryMs"] as? Double == 12)
        #expect(firstMetrics["visualDisplayMs"] as? Double == 3)
        #expect(firstMetrics["otherMs"] as? Double == 3)
    }

    @Test @MainActor func openInDAXQueryViewCreatesFormattedTabAndSwitchesMode() throws {
        let blank = try NewDocument.blank()
        let ws = try Workspace(data: blank)
        let state = DocumentState(workspace: ws, fileName: "PerfTest.pbix")
        let beforeTabs = state.daxQueries.count
        state.openInDAXQueryView(title: "Sales Card", query: "EVALUATE ROW(\"V\", 1+1)")
        #expect(state.mode == .daxQuery)
        #expect(state.daxQueries.count == beforeTabs + 1)
        #expect(state.daxQueries.last?.title == "Sales Card")
        #expect(state.daxQueries.last?.text.contains("EVALUATE") == true)
    }
}
