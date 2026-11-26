import AppKit
import SwiftUI
import Testing
@testable import BIPro

/// Phase J (T057, FR-006a, SC-002a): Ribbon Power Query không cuộn ngang — thiếu chỗ thì thu nhỏ biểu tượng rồi bỏ chữ.
@Suite("PhaseJ — Mức co của Ribbon Power Query")
@MainActor struct PQRibbonDensityTests {
    private func width(_ tab: QueryRibbonTab, _ density: PQRibbonDensity) -> CGFloat {
        let ribbon = QueryRibbonView(activeTab: .constant(tab),
                                     context: QueryRibbonContext(selectedColumns: ["Qty"], columnTypes: ["Qty": .integer], allColumns: ["Qty"]),
                                     options: .constant(PQViewOptions()), onCommand: { _ in }, onAction: { _ in })
        let view = NSHostingView(rootView: ribbon.groups(density).environment(\.isSnapshotRender, true).fixedSize())
        return view.fittingSize.width
    }

    @Test("Bốn mức, từ rộng tới gọn")
    func levels() {
        #expect(PQRibbonDensity.allCases == [.regular, .compact, .mixed, .iconOnly])
    }

    @Test("Mức sau không rộng hơn mức trước; mức gọn nhất vừa cửa sổ nhỏ nhất", arguments: QueryRibbonTab.allCases)
    func widthsShrinkAndFit(tab: QueryRibbonTab) {
        let widths = PQRibbonDensity.allCases.map { width(tab, $0) }
        for (wider, narrower) in zip(widths, widths.dropFirst()) {
            #expect(narrower <= wider + 0.5, "\(tab.rawValue): \(widths)")
        }
        // Bảng nút nằm trong sheet có lề 2 × 8 pt và đệm 2 × 4 pt.
        #expect(widths.last! <= QueryEditorSizing.minimum.width - 24, "\(tab.rawValue): \(widths)")
        #expect(widths.last! > 50, "đo được bề rộng thật")
    }

    @Test("Tab nhiều nút thu gọn được đáng kể")
    func crowdedTabsShrink() {
        for tab in [QueryRibbonTab.home, .transform] {
            #expect(width(tab, .iconOnly) < width(tab, .regular) * 0.75)
        }
    }

    @Test("Thu từng nhóm từ phải sang trái: phương án sau không rộng hơn phương án trước", arguments: QueryRibbonTab.allCases)
    func progressiveLayouts(tab: QueryRibbonTab) {
        let groups = PQRibbonCatalog.groups(for: tab)
        let layouts = QueryRibbonView.layouts(groups)
        #expect(layouts.first == Array(repeating: .regular, count: groups.count))
        let ribbon = QueryRibbonView(activeTab: .constant(tab),
                                     context: QueryRibbonContext(selectedColumns: ["Qty"], columnTypes: ["Qty": .integer], allColumns: ["Qty"]),
                                     options: .constant(PQViewOptions()), onCommand: { _ in }, onAction: { _ in })
        let widths = layouts.map {
            NSHostingView(rootView: ribbon.groups(layout: $0).environment(\.isSnapshotRender, true).fixedSize()).fittingSize.width
        }
        for (wider, narrower) in zip(widths, widths.dropFirst()) { #expect(narrower <= wider + 0.5, "\(tab.rawValue): \(widths)") }
        #expect(widths.last! <= QueryEditorSizing.minimum.width - 24)
        // Bước thu chữ đầu tiên chạm nhóm bên phải trước, nhóm đầu giữ nguyên.
        if let first = layouts.first(where: { $0.contains(.mixed) }) { #expect(first.first == .compact) }
    }

    @Test("Mức chỉ biểu tượng xếp nút lớn vào cột ba hàng, trừ Close & Apply")
    func iconOnlyStacks() throws {
        let home = PQRibbonCatalog.groups(for: .home)
        let newQuery = try #require(home.first { $0.id == "home.newQuery" })
        #expect(QueryRibbonView.columns(newQuery.items, density: .regular).count == 3)
        #expect(QueryRibbonView.columns(newQuery.items, density: .iconOnly).count == 1)
        let close = try #require(home.first { $0.id == "home.close" })
        #expect(QueryRibbonView.columns(close.items, density: .iconOnly).count == 1)
    }
}
