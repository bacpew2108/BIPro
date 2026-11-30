import CoreGraphics
import DAXEngine
import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase L — Đợt 3: Buttons (8), Shapes (20), Tab Optimize (3) & Sync Slicers (1)")
struct PhaseLDot3Tests {
    // MARK: - L3-02: 24 Shapes (Rectangles + Basic Shapes + Line + Block Arrows)

    @Test("ShapePathBuilder sinh Path không rỗng cho toàn bộ 24 loại hình khối trong Shapes ▾")
    func allShapesGenerateValidPaths() {
        let allIDs = RibbonMenus.shapeSections.flatMap(\.items).map(\.id)
        #expect(allIDs.count == 24)
        let rect = CGRect(x: 0, y: 0, width: 200, height: 120)
        for kind in allIDs {
            let path = ShapePathBuilder.path(for: kind, in: rect, cornerRadius: 10)
            #expect(!path.isEmpty, "Shape '\(kind)' phải vẽ được Path hợp lệ")
            let bounds = path.boundingRect
            #expect(bounds.width > 0 || bounds.height > 0, "Shape '\(kind)' phải có kích thước dương")
        }
    }

    @Test("PBIRNewVisual sinh JSON PBIR hợp lệ cho đủ 24 loại Shape và 9 loại ActionButton")
    func pbirNewVisualShapesAndButtons() throws {
        for (idx, kind) in ShapePathBuilder.allSupportedKinds.enumerated() {
            let name = String(format: "%020x", idx + 1)
            let data = try PBIRNewVisual.makeJSON(name: name, type: "shape", x: 10, y: 10, width: 150, height: 100, z: 1, shapeKind: kind)
            let parsed = try JSONValue.parse(data)
            let objects = ObjectProperties(parsed["visual"]?["objects"])
            #expect(objects.string("shape", "tileShape") == kind)
        }

        let buttonPresets: [(String, String?)] = [
            ("blank", nil), ("rightArrow", nil), ("reset", "Reset"), ("back", "Back"),
            ("information", nil), ("help", nil), ("bookmark", "Bookmark"),
            ("applyAllSlicers", "ApplyAllSlicers"), ("clearAllSlicers", "ClearAllSlicers"),
        ]
        for (idx, (preset, expectedLink)) in buttonPresets.enumerated() {
            let name = String(format: "%020x", idx + 100)
            let data = try PBIRNewVisual.makeJSON(name: name, type: "actionButton", x: 10, y: 10, width: 120, height: 40, z: 1, buttonPreset: preset)
            let parsed = try JSONValue.parse(data)
            let objects = ObjectProperties(parsed["visual"]?["objects"])
            let container = ObjectProperties(parsed["visual"]?["visualContainerObjects"])
            #expect(objects.string("icon", "shapeType") == preset)
            #expect(container.string("visualLink", "type") == expectedLink)
        }
    }

    // MARK: - L3-01 & L3-03: Optimize (Pause visuals, Apply/Clear all slicers, Presets) + Back history

    @Test("Pause visuals, Refresh 1 lần, Apply/Clear all slicers, Optimization presets và lịch sử Back")
    @MainActor
    func optimizeAndActionButtonsBehavior() throws {
        let blank = try NewDocument.blank()
        let workspace = try Workspace(data: blank)
        let state = DocumentState(workspace: workspace, fileName: "Optimize.pbix")
        state.mode = .report
        state.editMode = true

        // 1. Pause visuals & Refresh once
        #expect(state.interaction.isVisualsPaused == false)
        #expect(RibbonActions.perform(.pauseVisuals, state: state) == .performed)
        #expect(state.interaction.isVisualsPaused == true)
        let tokenBefore = state.interaction.oneShotRefreshToken
        #expect(RibbonActions.perform(.refreshVisuals, state: state) == .performed)
        #expect(state.interaction.oneShotRefreshToken == tokenBefore + 1)
        #expect(state.interaction.isVisualsPaused == true)

        // 2. Apply all slicers button queues slicer filters until applied
        let btnID = try #require(state.insertActionButton("applyAllSlicers"))
        #expect(state.page?.visuals.contains(where: { $0.id == btnID }) == true)
        let page = try #require(state.page)
        #expect(state.interaction.shouldDeferSlicers(on: page) == true)

        let col = QueryColumn(table: "Sales", column: "Region")
        let sel = SlicerSelection([[.string("North")]])
        state.interaction.setSlicer(page: page, visualID: "s1", columns: [col], selection: sel)
        // Not yet applied to live FilterState
        #expect(state.interaction.state(for: page).slicers["s1"] == nil)
        #expect(state.interaction.pendingSlicerFilters[page.id]?["s1"]?.selection == sel)

        // Apply all pending slicers
        state.interaction.applyAllPendingSlicers(on: page)
        #expect(state.interaction.state(for: page).slicers["s1"]?.selection == sel)
        #expect(state.interaction.pendingSlicerFilters[page.id] == nil)

        // Clear all slicers
        state.interaction.clearAllSlicers(on: page)
        #expect(state.interaction.state(for: page).slicers.isEmpty)

        // 3. Back history navigation
        let page1 = try #require(state.pageID)
        state.addPage()
        let page2 = try #require(state.pageID)
        #expect(page2 != page1)
        #expect(state.interaction.popPreviousPage(current: page2) == page1)

        // 4. Optimization preset switches cleanly
        RibbonMenus.performOptimizationPreset(.interactivity, state: state)
        #expect(state.interaction.optimizationPreset == .interactivity)
        #expect(state.interaction.isVisualsPaused == false)
    }

    // MARK: - L3-04: Sync Slicers (PBIR round-trip + cross-page propagation)

    @Test("Sync Slicers ghi/đọc PBIR visual.syncGroup và lan truyền bộ lọc giữa 2 trang")
    @MainActor
    func syncSlicersPBIRAndCrossPagePropagation() throws {
        // 1. PBIRVisualPatch round-trip
        let raw = try PBIRNewVisual.makeJSON(name: "00000000000000000001", type: "slicer", x: 10, y: 10, width: 200, height: 60, z: 1)
        let group = VisualSyncGroup(groupName: "Sales.Region", fieldChanges: false, filterChanges: true)
        let patched = try PBIRVisualPatch.settingSyncGroup(group, in: raw)
        #expect(PBIRVisualPatch.readSyncGroup(from: patched) == group)
        let cleared = try PBIRVisualPatch.settingSyncGroup(nil, in: patched)
        #expect(PBIRVisualPatch.readSyncGroup(from: cleared) == nil)

        // 2. Cross-page sync propagation + LayoutEditor undo + PBIX round-trip
        let blank = try NewDocument.blank()
        let workspace = try Workspace(data: blank)
        let state = DocumentState(workspace: workspace, fileName: "SyncSlicers.pbix")
        state.mode = .report
        state.editMode = true

        let page1ID = try #require(state.pageID)
        let s1ID = try #require(state.insertVisual("slicer"))
        state.layout.setVisualSyncGroup(group, visualID: s1ID, on: page1ID)

        state.addPage()
        let page2ID = try #require(state.pageID)
        let s2ID = try #require(state.insertVisual("slicer"))
        state.layout.setVisualSyncGroup(group, visualID: s2ID, on: page2ID)

        let p1 = try #require(state.layout.page(page1ID))
        let p2 = try #require(state.layout.page(page2ID))
        #expect(p1.visuals.first(where: { $0.id == s1ID })?.syncGroup == group)
        #expect(p2.visuals.first(where: { $0.id == s2ID })?.syncGroup == group)

        // Apply slicer on page 1 -> propagates to page 2!
        let col = QueryColumn(table: "Sales", column: "Region")
        let sel = SlicerSelection([[.string("South")]])
        state.interaction.setSlicer(page: p1, visualID: s1ID, columns: [col], selection: sel)
        #expect(state.interaction.state(for: p2).slicers[s2ID]?.selection == sel)

        // Save PBIX & reopen verifies visual.syncGroup persisted!
        let src = FileManager.default.temporaryDirectory.appendingPathComponent("sync-src-\(UUID().uuidString).pbix")
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent("sync-dst-\(UUID().uuidString).pbix")
        defer {
            try? FileManager.default.removeItem(at: src)
            try? FileManager.default.removeItem(at: dst)
        }
        try blank.write(to: src)
        let changes = try state.layout.makeChanges(archive: workspace.pbix.archive)
        _ = try PBIXWriter.save(source: src, to: dst, changes: changes)
        let reopened = try Workspace(data: Data(contentsOf: dst))
        let reopenedS1 = reopened.report.pages.first(where: { $0.id == page1ID })?.visuals.first(where: { $0.id == s1ID })
        #expect(reopenedS1?.syncGroup == group)

        // Toggle Sync Slicers pane from Ribbon
        #expect(state.showSyncSlicers == false)
        #expect(RibbonActions.perform(.syncSlicers, state: state) == .performed)
        #expect(state.showSyncSlicers == true)
    }
}
