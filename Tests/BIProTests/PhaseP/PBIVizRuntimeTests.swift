import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase P Hướng C — Custom Visuals .pbiviz Runtime & CSP Isolation (P3-01)")
struct PBIVizRuntimeTests {
    @Test func packsAndReadsPBIVizAndGeneratesStrictCSPSandboxedHTML() throws {
        let pkg = PBIVizPackage(
            guid: "kpiSparkCard1234",
            name: "kpiSparkCard",
            displayName: "KPI Spark Card",
            version: "2.1.0",
            author: "BI Pro Lab",
            javascript: "window.renderBIProVisual = function(el, opts){ el.textContent = opts.dataViews[0].single.value; };",
            css: "#root { color: #118DFF; }",
            dataRoles: [
                PBIVizDataRole(name: "measure", displayName: "Measure", kind: "Measure"),
                PBIVizDataRole(name: "category", displayName: "Category", kind: "Grouping"),
            ]
        )

        let zipped = try PBIVizReader.pack(pkg)
        let parsed = try PBIVizReader.read(data: zipped)
        #expect(parsed.guid == "kpiSparkCard1234")
        #expect(parsed.displayName == "KPI Spark Card")
        #expect(parsed.author == "BI Pro Lab")
        #expect(parsed.dataRoles.count == 2)
        #expect(parsed.javascript.contains("renderBIProVisual"))

        // Trust store must default to untrusted (opt-in required!)
        let store = PBIVizTrustStore()
        #expect(store.isTrusted(guid: parsed.guid) == false)
        store.trust(guid: parsed.guid)
        #expect(store.isTrusted(guid: parsed.guid) == true)

        // Bridge DataView -> JSON & strict CSP HTML
        let dv = DataView.single(SingleValueData(
            measure: FieldInfo(queryRef: "Sales.Total", displayName: "Total Sales", role: "Values", formatString: nil, isMeasure: true),
            cell: DataCell(.double(4200), formatString: nil)
        ))
        let optsJSON = PBIVizBridge.buildUpdateOptionsJSON(dataView: dv, width: 320, height: 180)
        #expect(optsJSON.contains("Total Sales"))
        #expect(optsJSON.contains("4200"))

        let html = PBIVizBridge.buildSandboxedHTML(package: parsed, optionsJSON: optsJSON)
        #expect(html.contains("Content-Security-Policy"))
        #expect(html.contains("default-src 'none'"))
        #expect(html.contains("window.webkit.messageHandlers.biproSelect"))
    }
}
