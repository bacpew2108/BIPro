import DAXEngine
import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Phase L Đợt 5 (T041): Decomposition Tree (`L5-03`), Narrative (`L5-04`), Key Influencers (`L5-05`).
@Suite("Phase L Đợt 5 — Decomposition Tree, Narrative & Key Influencers")
struct PhaseLDot5AnalyticalVisualsTests {

    // MARK: L5-03 — DecompositionTreeState

    @Test func decompositionTreeAutoSplitsHighAndLowAndRecalculatesChildren() {
        let rows: [DecompositionTreeState.SampleRow] = [
            .init(dimensions: ["Region": "North", "Category": "Bikes"], value: 500),
            .init(dimensions: ["Region": "North", "Category": "Parts"], value: 100),
            .init(dimensions: ["Region": "South", "Category": "Bikes"], value: 150),
            .init(dimensions: ["Region": "South", "Category": "Parts"], value: 50),
        ]
        var tree = DecompositionTreeState(analyzeLabel: "Sales", rootTotal: 800, explainByFields: ["Region", "Category"])

        // High value chọn Category (Bikes = 650 > North = 600)
        tree.expand(rows: rows, field: nil, mode: .highValue)
        #expect(tree.levels.count == 1)
        #expect(tree.levels[0].fieldName == "Category")
        #expect(tree.levels[0].nodes.first?.label == "Bikes")
        #expect(tree.levels[0].nodes.first?.value == 650)

        // Mở cấp 2 theo Region (đang chọn Bikes => North=500, South=150)
        tree.expand(rows: rows, field: "Region", mode: .manual)
        #expect(tree.levels.count == 2)
        #expect(tree.levels[1].nodes.first?.label == "North")
        #expect(tree.levels[1].nodes.first?.value == 500)

        // Đổi chọn cấp 1 sang Parts => cấp 2 tự tính lại (North=100, South=50)
        let partsID = tree.levels[0].nodes.first(where: { $0.label == "Parts" })!.id
        tree.selectNode(partsID, at: 0, rows: rows)
        #expect(tree.levels[1].nodes.first?.value == 100)

        // Low value trên tập mới
        var lowTree = DecompositionTreeState(analyzeLabel: "Sales", rootTotal: 800, explainByFields: ["Region", "Category"])
        lowTree.expand(rows: rows, field: nil, mode: .lowValue)
        #expect(lowTree.levels[0].nodes.first?.value == 150) // Parts = 150 < South = 200
    }

    // MARK: L5-04 — Narrative

    @Test @MainActor func narrativeEvaluatesDynamicValuesAndGeneratesBilingualSummary() async throws {
        let viText = NarrativeSpec.generateAutoSummary(pageTitle: "Doanh thu", metrics: [("Doanh số", 12500), ("Lợi nhuận", 3400)], language: .vi)
        #expect(viText.contains("Doanh thu"))
        #expect(viText.contains("Doanh số"))
        let enText = NarrativeSpec.generateAutoSummary(pageTitle: "Revenue", metrics: [("Sales", 12500), ("Profit", 3400)], language: .en)
        #expect(enText.contains("Revenue"))
        #expect(enText.contains("Sales"))

        // Đánh giá Dynamic value trên mô hình thật với bộ lọc
        let blank = try NewDocument.blank()
        let ws = try Workspace(data: blank)
        let state = DocumentState(workspace: ws, fileName: "Narrative.pbix")
        var enter = EnterDataTable(name: "Sales")
        _ = try enter.paste("Region\tAmount\nNorth\t400\nSouth\t600")
        #expect(await state.loadEnterData(enter) == nil)
        #expect(state.modelEditor.apply(.addMeasure(NewMeasure(table: "Sales", name: "Total", expression: "SUM(Sales[Amount])"))) == nil)

        let engine = try state.workspace.daxEngine()
        let unfiltered = await NarrativeSpec.evaluateDynamicValue(expression: "[Total]", engine: engine)
        #expect(unfiltered.contains("1,000") || unfiltered == "1000")

        let filtered = await NarrativeSpec.evaluateDynamicValue(
            expression: "[Total]",
            engine: engine,
            filters: [QueryFilter(tableExpression: "FILTER(KEEPFILTERS(VALUES('Sales'[Region])), 'Sales'[Region] IN {\"North\"})")]
        )
        #expect(filtered.contains("400"))

        // Round-trip PBIR
        let spec = NarrativeSpec(blocks: [
            .text(id: "b1", content: "Overview"),
            .dynamicValue(id: "b2", name: "Total", daxExpression: "[Total]", formatString: nil),
        ])
        let json = try #require(NarrativeSpec.encodePBIRArrayJSON(spec))
        let parsed = NarrativeSpec.load(from: ObjectProperties(try JSONValue.parse(Data("{\"narrative\":\(json)}".utf8))))
        #expect(parsed == spec)
    }

    // MARK: L5-05 — KeyInfluencerAnalyzer

    @Test func keyInfluencerAnalyzerDetectsTopIncreaseAndDecreaseFactors() {
        // Dữ liệu tổng hợp: Plan=Enterprise có doanh thu rất cao (900-1000), Plan=Free rất thấp (50-100), Region nhiễu nhẹ
        let obs: [KeyInfluencerAnalyzer.Observation] = [
            .init(target: 950, features: ["Plan": "Enterprise", "Region": "US"]),
            .init(target: 1050, features: ["Plan": "Enterprise", "Region": "EU"]),
            .init(target: 900, features: ["Plan": "Enterprise", "Region": "US"]),
            .init(target: 300, features: ["Plan": "Pro", "Region": "EU"]),
            .init(target: 320, features: ["Plan": "Pro", "Region": "US"]),
            .init(target: 280, features: ["Plan": "Pro", "Region": "EU"]),
            .init(target: 60, features: ["Plan": "Free", "Region": "US"]),
            .init(target: 80, features: ["Plan": "Free", "Region": "EU"]),
            .init(target: 70, features: ["Plan": "Free", "Region": "US"]),
            .init(target: 90, features: ["Plan": "Free", "Region": "EU"]),
        ]

        let inc = KeyInfluencerAnalyzer.analyze(observations: obs, explainColumns: ["Plan", "Region"], direction: .increase, targetDescription: "Revenue")
        #expect(inc.totalSamples == 10)
        #expect(inc.overallAverage == 410.0)
        #expect(inc.influencers.first?.column == "Plan")
        #expect(inc.influencers.first?.conditionValue == "Enterprise")
        #expect((inc.influencers.first?.impactDelta ?? 0) > 500)

        let dec = KeyInfluencerAnalyzer.analyze(observations: obs, explainColumns: ["Plan", "Region"], direction: .decrease, targetDescription: "Revenue")
        #expect(dec.influencers.first?.column == "Plan")
        #expect(dec.influencers.first?.conditionValue == "Free")
        #expect((dec.influencers.first?.impactDelta ?? 0) < -300)
    }
}
