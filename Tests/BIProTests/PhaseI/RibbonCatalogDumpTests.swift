import Foundation
import Testing
import Connectors
@testable import BIPro

/// Phase I (T040): xuất danh mục chức năng của app ra `build/ui-test/catalog.json` cho `scripts/ui-coverage.sh`
/// (sổ phủ `docs/ui-test/COVERAGE.tsv`). Test này cũng khoá số lượng: 122 mã `RibbonCommandID` = 117 nút + 5 container,
/// 40 loại visual, 5 workspace; đổi số lượng thì phải cập nhật sổ.
@Suite("PhaseI — Xuất danh mục cho sổ phủ")
struct RibbonCatalogDumpTests {
    private static let containerIDs: Set<RibbonCommandID> = [.clipboardStack, .themeActionsStack, .drillActionsStackLeft,
                                                            .drillActionsStackRight, .formattingQuickRow]

    struct Row {
        let workspace: String, tab: String, id: String, control: String, hasMenu: Bool
        let availability: String   // always | conditional | alwaysDisabled
        let reasonEN: String
    }

    /// Bộ lấy mẫu giả ngẫu nhiên cố định hạt giống (xác định, lặp lại được).
    private struct LCG {
        var state: UInt64
        mutating func flag() -> Bool {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return (state >> 33) & 1 == 1
        }
    }

    /// 600 ngữ cảnh ngẫu nhiên cho mỗi workspace. Nút mà không ngữ cảnh nào bật được là vô hiệu có chủ ý (`alwaysDisabled`):
    /// danh sách cờ quá nhiều để duyệt hết nên lấy mẫu; hàm thuần nên 600 mẫu thừa để bật mọi nút có điều kiện thật.
    private static func contexts(for mode: WorkspaceMode) -> [RibbonContext] {
        var rng = LCG(state: 0xB1_B20_2026)
        return (0..<600).map { _ in
            RibbonContext(mode: mode, hasModel: rng.flag(), hasData: rng.flag(), canEditModel: rng.flag(), canEditCanvas: rng.flag(),
                          viewOnly: rng.flag(), visualSelected: rng.flag(), multiSelected: rng.flag(), groupSelected: rng.flag(),
                          tableSelected: rng.flag(), columnSelected: rng.flag(), measureSelected: rng.flag(),
                          clipboardHasVisual: rng.flag(), pageCount: rng.flag() ? 1 : 3, canEditLayout: rng.flag(),
                          hasBaseMeasures: rng.flag(), isFormatPainterActive: rng.flag(), isEditingInteractions: rng.flag(),
                          canDrillUp: rng.flag(), canDrillDown: rng.flag(), visualHasData: rng.flag(),
                          isSelectedTableDateTable: rng.flag(), isNumericColumnSelected: rng.flag(), hasActiveDAXQuery: rng.flag(),
                          hasTMDLDocument: rng.flag(), canUngroup: rng.flag(), canMerge: rng.flag(), isRefreshing: rng.flag(),
                          hasDataPointSelected: rng.flag(), hasDrillThroughTargets: rng.flag())
        }
    }

    private static func controlName(_ kind: RibbonItemKind) -> String {
        switch kind {
        case .large: "large"
        case .smallStack: "stack"
        case .checkbox: "checkbox"
        case .field: "field"
        case .gallery: "gallery"
        case .toggle: "toggle"
        }
    }

    private static func rows(workspace mode: WorkspaceMode) -> [Row] {
        var out: [Row] = []
        func add(_ item: RibbonItemSpec, tab: String) {
            let contexts = Self.contexts(for: mode)
            let enabledSomewhere = contexts.contains { item.availability.isEnabled(in: $0) }
            let availability: String
            switch item.availability {
            case .always: availability = "always"
            default: availability = enabledSomewhere ? "conditional" : "alwaysDisabled"
            }
            let reason = item.availability.disabledReason(in: RibbonContext(mode: mode, hasModel: false, hasData: false,
                                                                            canEditModel: false, canEditCanvas: false, viewOnly: true))?.en ?? ""
            out.append(Row(workspace: mode.rawValue, tab: tab, id: item.id.rawValue, control: controlName(item.kind),
                           hasMenu: item.hasMenu, availability: availability, reasonEN: reason))
            if case .smallStack(let children) = item.kind { children.forEach { add($0, tab: tab) } }
        }
        for tab in RibbonCatalog.tabs(mode: mode, visualSelected: mode == .report) {
            guard let spec = RibbonCatalog.spec(for: tab, mode: mode) else { continue }
            for group in spec.groups { group.items.forEach { add($0, tab: tab.rawValue) } }
        }
        return out
    }

    static var allRows: [Row] {
        [WorkspaceMode.report, .table, .model, .daxQuery, .tmdl].flatMap { rows(workspace: $0) }
    }

    @Test("Số lượng: 96 mã = 91 nút + 5 container (Phase L); 58 loại visual (đầy đủ REA Desktop 2.160); 5 workspace")
    func countsAreLocked() {
        let ids = Set(Self.allRows.map(\.id))
        let containers = Set(Self.containerIDs.map(\.rawValue))
        #expect(RibbonCommandID.allCases.count == 96)
        #expect(ids.count == 96, "Mã lệnh có mặt trên Ribbon: \(ids.count)")
        #expect(ids.subtracting(containers).count == 91)
        #expect(containers.isSubset(of: ids))
        #expect(VisualTypes.supported.count == 58)
        #expect(WorkspaceMode.allCases.count == 5)
    }

    @Test("Ghi build/ui-test/catalog.json")
    func writesCatalog() throws {
        let visualCount = try Self.writeCatalog()
        #expect(visualCount > 0)
    }

    /// Ghi `build/ui-test/catalog.json`; trả số mục visual. `CoverageLedgerTests` dùng lại để không phụ thuộc thứ tự test.
    @discardableResult
    static func writeCatalog() throws -> Int {
        func dict(_ r: Row) -> [String: Any] {
            ["workspace": r.workspace, "tab": r.tab, "id": r.id, "control": r.control, "hasMenu": r.hasMenu,
             "availability": r.availability, "disabledReasonEn": r.reasonEN,
             "kind": Self.containerIDs.map(\.rawValue).contains(r.id) ? "container" : "ribbon"]
        }
        let gallery = VisualizationsPane.desktopGallery
        let galleryTypes = Set(gallery.compactMap(\.type))
        let visuals: [[String: Any]] =
            VisualTypes.supported.map { ["id": $0, "supported": true, "inGallery": galleryTypes.contains($0), "reasonEn": ""] } +
            gallery.filter { !$0.isSupported }.map { ["id": $0.id, "supported": false, "inGallery": true, "reasonEn": $0.disabledTooltip.en] }
        // Mã lệnh có trong enum nhưng chưa gắn vào tab nào: vẫn xuất (workspace/tab = none) để `ui-coverage.sh check` bắt được.
        let registered = Set(allRows.map(\.id))
        let unregistered: [[String: Any]] = RibbonCommandID.allCases.map(\.rawValue).filter { !registered.contains($0) }.map {
            ["workspace": "none", "tab": "none", "id": $0, "control": "unknown", "hasMenu": false, "availability": "always",
             "disabledReasonEn": "", "kind": "ribbon"]
        }
        // Phase J: Ribbon Power Query (kind `pqribbon`, context = tab).
        let pqRibbon: [[String: Any]] = QueryRibbonTab.allCases.flatMap { tab in
            PQRibbonCatalog.groups(for: tab).flatMap(\.items).map { item in
                ["id": item.id, "tab": tab.rawValue, "availability": item.disabledReason == nil ? "conditional" : "alwaysDisabled",
                 "disabledReasonEn": item.disabledReason?.en ?? ""]
            }
        }
        let catalog: [String: Any] = [
            "pqribbon": pqRibbon,
            "ribbon": allRows.map(dict) + unregistered,
            "visual": visuals,
            "workspace": WorkspaceMode.allCases.map(\.rawValue),
            "connector": SourceKind.allCases.map(\.rawValue),
        ]
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("build/ui-test", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: dir.appendingPathComponent("catalog.json"))
        return visuals.count
    }
}
