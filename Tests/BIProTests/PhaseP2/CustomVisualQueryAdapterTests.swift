import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T012 (specs/022, research R5): visual tuỳ biến truy vấn như visual chuẩn tương ứng với `dataViewMappings` của gói.
@Suite("Phase P2 — Truy vấn custom visual")
struct CustomVisualQueryAdapterTests {
    static let guid = "biproProbe39C6EF64846D483990E134FAF1AE1D60"

    private func cvFile() throws -> (Workspace, ReportVisual, PBIVizPackage) {
        let workspace = try Workspace(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.cvFilePBIX))
        let visual = try #require(workspace.report.pages.flatMap(\.visuals).first { $0.type == Self.guid })
        let package = try #require(workspace.customVisuals[Self.guid])
        return (workspace, visual, package)
    }

    /// Visual cột nhóm cùng trường: queryState đổi `category` → `Category`, `measure` → `Y`, giữ sắp xếp.
    private func columnChart(like visual: ReportVisual, in workspace: Workspace) throws -> ReportVisual {
        let page = try #require(workspace.report.pages.first { $0.visuals.contains { $0.id == visual.id } })
        var text = String(decoding: try workspace.pbix.archive.read("Report/definition/pages/\(page.id)/visuals/\(visual.id)/visual.json"), as: UTF8.self)
        text = text.replacingOccurrences(of: #""visualType":"\#(Self.guid)""#, with: #""visualType":"clusteredColumnChart""#)
            .replacingOccurrences(of: #""category":{"projections""#, with: #""Category":{"projections""#)
            .replacingOccurrences(of: #""measure":{"projections""#, with: #""Y":{"projections""#)
        let raw = try JSONValue.parse(Data(text.utf8))
        var chart = visual
        chart.type = "clusteredColumnChart"
        chart.raw = raw
        chart.fields = visual.fields.map { var f = $0; f.role = f.role == "category" ? "Category" : "Y"; return f }
        return chart
    }

    @Test("categorical → biểu đồ cột: cùng DAX với visual cột nhóm cùng trường; nhớ vai trò gốc của từng queryRef")
    func categoricalMatchesColumnChart() throws {
        let (workspace, visual, package) = try cvFile()
        let adapted = try #require(CustomVisualQueryAdapter.standardVisual(for: visual, package: package))
        #expect(adapted.type == "clusteredColumnChart")
        #expect(Set(adapted.fields.map(\.role)) == ["Category", "Y"])
        let reader = VisualQuerySpecReader(metadata: try #require(workspace.metadata))
        let ours = DAXQueryBuilder.build(try reader.spec(for: adapted, filters: []))
        let chart = DAXQueryBuilder.build(try reader.spec(for: try columnChart(like: visual, in: workspace), filters: []))
        #expect(ours == chart)
        #expect(ours.contains("Financials"))
        #expect(CustomVisualQueryAdapter.roles(for: visual) == ["Financials.Country": "category", "Sum(Financials.Sales)": "measure"])
    }

    @Test("single → card, table → bảng, matrix → chưa hỗ trợ")
    func otherMappings() throws {
        let (_, visual, probe) = try cvFile()
        func package(_ mapping: PBIVizMapping) -> PBIVizPackage {
            var p = probe
            p.capabilities.mappings = [mapping]
            return p
        }
        let card = try #require(CustomVisualQueryAdapter.standardVisual(for: visual, package: package(.init(kind: .single, valueRoles: ["measure"]))))
        #expect(card.type == "card")
        #expect(card.fields.map(\.role) == ["Values"])
        #expect(card.raw["visual"]?["query"]?["queryState"]?["Values"] != nil)
        let table = try #require(CustomVisualQueryAdapter.standardVisual(
            for: visual, package: package(.init(kind: .table, valueRoles: ["category", "measure"]))))
        #expect(table.type == "tableEx")
        #expect(table.fields.map(\.role) == ["Values", "Values"])
        #expect(table.raw["visual"]?["query"]?["queryState"]?["Values"]?["projections"]?.array.count == 2)
        #expect(CustomVisualQueryAdapter.standardVisual(for: visual, package: package(.init(kind: .matrix, categoryRoles: ["category"]))) == nil)
    }
}
