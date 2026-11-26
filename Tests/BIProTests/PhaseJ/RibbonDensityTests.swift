import AppKit
import SwiftUI
import Testing
@testable import BIPro

/// Phase J (T038, FR-018): Ribbon chính hiện hết nút ở cửa sổ nhỏ nhất, không cuộn ngang — thu từng nhóm từ phải sang trái.
@Suite("PhaseJ — Mức co của Ribbon chính", .serialized)
@MainActor struct RibbonDensityTests {
    /// Bề ngang dành cho nút ở cửa sổ nhỏ nhất: 1100 trừ lề bảng (2 × 8), đệm trong (2 × 8) và nút thu gọn Ribbon (26).
    static let limit: CGFloat = 1100 - 58

    /// Chạy `body` với từng tab của từng không gian làm việc; trả lại `lastWorkspace` sau khi đổi `mode`.
    private func forEachTab(_ body: (WorkspaceMode, RibbonTabSpec, RibbonView, DocumentState) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("phasej-ribbon-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try UntitledDocuments.create(root: root)
        let state = DocumentState(workspace: try Workspace(data: Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        let saved = UserDefaults.standard.string(forKey: "lastWorkspace")
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: "lastWorkspace") } else { UserDefaults.standard.removeObject(forKey: "lastWorkspace") }
        }
        for mode in [WorkspaceMode.report, .table, .model, .daxQuery, .tmdl] {
            for tab in RibbonCatalog.tabs(mode: mode, visualSelected: mode == .report) {
                guard let spec = RibbonCatalog.spec(for: tab, mode: mode) else { continue }
                state.mode = mode
                state.ribbonTab = RibbonTab(tabID: tab)
                try body(mode, spec, RibbonView(state: state), state)
            }
        }
    }

    private func width(_ ribbon: RibbonView, _ state: DocumentState, _ layout: [RibbonDensity]) -> CGFloat {
        let content = ribbon.panelContent(context: RibbonContext(state: state), layout: layout)
        return NSHostingView(rootView: content.environment(\.isSnapshotRender, true).fixedSize()).fittingSize.width
    }

    @Test("Mọi tab: phương án sau không rộng hơn phương án trước, phương án gọn nhất vừa cửa sổ nhỏ nhất")
    func allTabsFit() throws {
        try forEachTab { mode, spec, ribbon, state in
            let layouts = RibbonView.layouts(spec.groups)
            #expect(layouts.first == Array(repeating: .regular, count: spec.groups.count))
            let widths = layouts.map { width(ribbon, state, $0) }
            for (wider, narrower) in zip(widths, widths.dropFirst()) {
                #expect(narrower <= wider + 0.5, "\(mode.rawValue)/\(spec.id.rawValue): \(widths)")
            }
            #expect(widths.last! <= Self.limit, "\(mode.rawValue)/\(spec.id.rawValue): gọn nhất vẫn rộng \(widths.last!)")
        }
    }

    @Test("Tab Home của Report, Table, Model rộng hơn cửa sổ nhỏ nhất và thu gọn được")
    func homeTabsShrink() throws {
        try forEachTab { mode, spec, ribbon, state in
            guard spec.id == .home, [.report, .table, .model].contains(mode) else { return }
            let count = spec.groups.count
            let regular = width(ribbon, state, Array(repeating: .regular, count: count))
            let compact = width(ribbon, state, Array(repeating: .compact, count: count))
            let icons = width(ribbon, state, Array(repeating: .iconOnly, count: count))
            #expect(regular > Self.limit && compact < regular && icons < compact, "\(mode.rawValue): \(regular) \(compact) \(icons)")
        }
    }

    @Test("Nút ẩn chữ thì tooltip vẫn có tên nút")
    func tooltipKeepsName() {
        #expect(RibbonItemView.tooltip(title: "Enter data", reason: nil, showsText: false) == "Enter data")
        #expect(RibbonItemView.tooltip(title: "Publish", reason: "Not supported", showsText: false) == "Publish: Not supported")
        #expect(RibbonItemView.tooltip(title: "Publish", reason: "Not supported", showsText: true) == "Not supported")
    }
}
