import DAXEngine
import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T025/T026 (specs/022, FR-006): custom visual nạp dữ liệu qua bộ chuyển; chọn điểm trong visual lọc chéo visual khác cùng trang.
@Suite("Phase P2 — Tương tác custom visual")
@MainActor
struct CustomVisualInteractionTests {
    static let guid = "biproProbe39C6EF64846D483990E134FAF1AE1D60"

    @Test("cv_file: nạp custom visual (categorical theo Country); chọn danh mục 0 → biểu đồ cột bị lọc; bỏ chọn → hết lọc")
    func selectFiltersOtherVisual() async throws {
        let workspace = try Workspace(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.cvFilePBIX))
        let page = try #require(workspace.report.pages.first)
        let custom = try #require(page.visuals.first { $0.type == Self.guid })
        let chart = try #require(page.visuals.first { $0.type == "clusteredColumnChart" })
        let interaction = ReportInteraction(workspace: workspace)

        let loaded = try await interaction.load(page: page, visual: custom, state: interaction.state(for: page))
        guard case .categorical(let data) = loaded.view else { Issue.record("phải là categorical"); return }
        #expect(data.categoryLevels.first?.queryRef == "Financials.Country")
        let first = try #require(data.categories.first?.values.first)
        guard case .string(let country) = first else { Issue.record("Country là chữ"); return }

        let before = try await interaction.load(page: page, visual: chart, state: interaction.state(for: page))
        interaction.selectCustomVisualPoints(page: page, visual: custom, indices: [0])
        #expect(interaction.state(for: page).selection.points.count == 1)
        let filtered = try await interaction.load(page: page, visual: chart, state: interaction.state(for: page))
        #expect(filtered.query != before.query)
        #expect(filtered.query.contains("\"\(country)\""))

        interaction.selectCustomVisualPoints(page: page, visual: custom, indices: [])
        #expect(interaction.state(for: page).selection.points.isEmpty)
        let cleared = try await interaction.load(page: page, visual: chart, state: interaction.state(for: page))
        #expect(cleared.query == before.query)
    }
}
