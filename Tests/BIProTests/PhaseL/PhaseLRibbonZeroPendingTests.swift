import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// Phase L Đợt 6 (T051 & T053): Cổng hợp đồng cuối cùng — 0 mục pending, 0 mục unsupported,
/// 100% lệnh lá active, 100% RibbonMenus enabled, và xuất tệp PBIX tổng hợp Đợt 1–5 round-trip hoàn hảo.
@Suite("Phase L Đợt 6 — Zero Pending Gate & Comprehensive PBIX Round-Trip")
struct PhaseLRibbonZeroPendingTests {

    @Test func ribbonCatalogHasZeroPendingZeroUnsupportedAndAllLeafCommandsActive() {
        let containers: Set<RibbonCommandID> = [
            .clipboardStack, .themeActionsStack, .drillActionsStackLeft, .drillActionsStackRight, .formattingQuickRow,
        ]
        var pendingIDs: [String] = []
        var unsupportedIDs: [String] = []
        var inactiveLeaves: [String] = []

        // Hai ngữ cảnh đầy đủ (1 visual vs nhiều visual) để phát hiện bất kỳ nút `.pending` (predicate luôn false) hoặc `.unsupported` nào còn sót.
        let singleVisualContext = RibbonContext(
            mode: .report,
            hasModel: true,
            hasData: true,
            canEditModel: true,
            canEditCanvas: true,
            viewOnly: false,
            visualSelected: true,
            multiSelected: false,
            groupSelected: true,
            tableSelected: true,
            columnSelected: true,
            measureSelected: true,
            clipboardHasVisual: true,
            pageCount: 2,
            canEditLayout: true,
            hasBaseMeasures: true,
            isFormatPainterActive: false,
            isEditingInteractions: false,
            canDrillUp: true,
            canDrillDown: true,
            visualHasData: true,
            isSelectedTableDateTable: false,
            isNumericColumnSelected: true,
            hasActiveDAXQuery: true,
            hasTMDLDocument: true,
            canUngroup: true,
            canMerge: true,
            isRefreshing: false,
            hasDataPointSelected: true,
            hasDrillThroughTargets: true
        )
        let multiVisualContext = RibbonContext(
            mode: .report,
            hasModel: true,
            hasData: true,
            canEditModel: true,
            canEditCanvas: true,
            viewOnly: false,
            visualSelected: true,
            multiSelected: true,
            groupSelected: true,
            tableSelected: true,
            columnSelected: true,
            measureSelected: true,
            clipboardHasVisual: true,
            pageCount: 2,
            canEditLayout: true,
            hasBaseMeasures: true,
            isFormatPainterActive: false,
            isEditingInteractions: false,
            canDrillUp: true,
            canDrillDown: true,
            visualHasData: true,
            isSelectedTableDateTable: false,
            isNumericColumnSelected: true,
            hasActiveDAXQuery: true,
            hasTMDLDocument: true,
            canUngroup: true,
            canMerge: true,
            isRefreshing: false,
            hasDataPointSelected: true,
            hasDrillThroughTargets: true
        )

        func inspect(_ item: RibbonItemSpec, context: String) {
            switch item.availability {
            case .unsupported:
                unsupportedIDs.append("\(context)/\(item.id.rawValue)")
            case .when(let pred, _):
                if !containers.contains(item.id) && !pred(singleVisualContext) && !pred(multiVisualContext) {
                    pendingIDs.append("\(context)/\(item.id.rawValue)")
                }
            case .always:
                break
            }
            if !containers.contains(item.id), RibbonActions.actionKind(for: item.id) != .active {
                inactiveLeaves.append("\(context)/\(item.id.rawValue)")
            }
            if case .smallStack(let children) = item.kind {
                for child in children { inspect(child, context: context) }
            }
        }

        for spec in RibbonCatalog.allRegisteredSpecs() {
            let ctx = spec.id.rawValue
            for group in spec.groups {
                for item in group.items {
                    inspect(item, context: ctx)
                }
            }
        }

        #expect(pendingIDs.isEmpty, "Còn mục .pending trên Ribbon: \(pendingIDs)")
        #expect(unsupportedIDs.isEmpty, "Còn mục .unsupported trên Ribbon: \(unsupportedIDs)")
        #expect(inactiveLeaves.isEmpty, "Còn lệnh lá chưa .active: \(inactiveLeaves)")
    }

    @Test func ribbonMenusHaveZeroDisabledEntries() {
        #expect(RibbonMenus.buttonsEntries.allSatisfy { $0.enabled })
        #expect(RibbonMenus.navigatorSubmenuEntries.allSatisfy { $0.enabled })
        #expect(RibbonMenus.shapeSections.flatMap(\.items).allSatisfy { $0.enabled })
        #expect(RibbonMenus.refreshEntries.allSatisfy { $0.enabled })
        #expect(RibbonMenus.pageViewEntries.allSatisfy { $0.enabled })
        #expect(RibbonMenus.newPageEntries.allSatisfy { $0.enabled })
    }

    @Test @MainActor func comprehensivePhaseLPBIXRoundTripsAllWave1To5Objects() async throws {
        let blank = try NewDocument.blank()
        let workspace = try Workspace(data: blank)
        let state = DocumentState(workspace: workspace, fileName: "PhaseL-Complete.pbix")
        state.editMode = true

        // Nạp dữ liệu nền
        var enter = EnterDataTable(name: "Sales")
        _ = try enter.paste("Region\tAmount\tMonth\nNorth\t100\t1\nSouth\t250\t2\nNorth\t300\t3\nSouth\t900\t4")
        #expect(await state.loadEnterData(enter) == nil)
        #expect(state.modelEditor.apply(.addMeasure(NewMeasure(table: "Sales", name: "Total Sales", expression: "SUM(Sales[Amount])"))) == nil)

        let pageID = try #require(state.pageID)

        // Đợt 2: Page size, background, wallpaper, custom theme
        state.layout.setPageSize(width: 1280, height: 720, displayOption: "FitToPage", on: pageID)
        state.layout.setPageBackground(PageBackgroundEdit(colorHex: "#F8FAFC", transparency: 10), on: pageID)
        state.layout.setPageWallpaper(PageBackgroundEdit(colorHex: "#E5E7EB", transparency: 0), on: pageID)
        state.applyTheme(name: ThemeCatalog.presets[2].fileName, data: ThemeCatalog.presets[2].jsonData)

        // Đợt 3: Shapes (Heart), Buttons (Reset), Sync Slicers
        RibbonMenus.performShape("heart", state: state)
        RibbonMenus.performButton("reset", state: state)
        let slicerID = try #require(state.insertVisual("slicer"))
        state.layout.setVisualSyncGroup(VisualSyncGroup(groupName: "RegionSync", fieldChanges: true, filterChanges: true), visualID: slicerID, on: pageID)

        // Đợt 4: Data Group, Numeric Parameter, Fields Parameter, Calculation Group
        #expect(await state.createDataGroup(DataGroupSpec(name: "Region Grp", sourceTable: "Sales", sourceColumn: "Region", mode: .list(groups: [.init(name: "Top", values: ["North"])], includeOther: true, otherLabel: "Other"))) == nil)
        #expect(await state.createModelParameter(.numericRange(name: "WhatIf", dataType: .int64, min: 0, max: 10, increment: 2, defaultValue: 4, addSlicer: false)) == nil)
        #expect(await state.createModelParameter(.fields(name: "FieldParam", items: [.init(displayName: "Sales", table: "Sales", field: "Total Sales", isMeasure: true, ordinal: 0)], addSlicer: false)) == nil)
        #expect(state.upsertCalculationGroup(previousName: nil, group: .init(tableName: "CalcGrp", columnName: "Calc", precedence: 10, items: [.init(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0)]), discouragingImplicitMeasures: true) == nil)

        // Đợt 5: Sparkline, Visual Calc, 3 Analytical Visuals, Mobile Layout, Find Anomalies (lưu qua annotations chuẩn visualContainer_2.15.0 & page_2.1.0)
        let tableID = try #require(state.insertVisual("tableEx"))
        let sp = SparklineSpec(yTable: "Sales", yField: "Total Sales", yIsMeasure: true, xTable: "Sales", xField: "Month")
        state.layout.setVisualAnnotation(name: SparklineSpec.annotationName, value: SparklineSpec.encodeAnnotationJSON([sp]), dropLegacyObjectKey: SparklineSpec.pbirObjectName, visual: tableID)
        let vc = VisualCalculationSpec(name: "Running", expression: "RUNNINGSUM([Total Sales])")
        state.layout.setVisualAnnotation(name: VisualCalculationSpec.annotationName, value: VisualCalculationSpec.encodeAnnotationJSON([vc]), dropLegacyObjectKey: VisualCalculationSpec.pbirObjectName, visual: tableID)

        let lineID = try #require(state.insertVisual("lineChart"))
        state.layout.setVisualAnnotation(name: AnomalyDetectionConfig.annotationName, value: AnomalyDetectionConfig.encodeAnnotationJSON(AnomalyDetectionConfig(isEnabled: true, sensitivity: 75)), dropLegacyObjectKey: AnomalyDetectionConfig.pbirObjectName, visual: lineID)

        _ = try #require(state.insertVisual("decompositionTreeVisual"))
        _ = try #require(state.insertVisual("narrative"))
        _ = try #require(state.insertVisual("keyInfluencers"))

        let mobile = MobileLayoutState(gridColumns: 12, placements: [
            MobileVisualPlacement(visualID: tableID, row: 0, col: 0, rowSpan: 6, colSpan: 12, zOrder: 0),
            MobileVisualPlacement(visualID: lineID, row: 6, col: 0, rowSpan: 6, colSpan: 12, zOrder: 1),
        ])
        state.layout.setMobileLayout(mobile, on: pageID)

        // Lưu ra .pbix và mở lại kiểm chứng 100% đối tượng
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-phasel-gate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("src.pbix")
        let dst = dir.appendingPathComponent("PhaseL-Gate.pbix")
        try blank.write(to: src)
        var changes = try state.layout.makeChanges(archive: workspace.pbix.archive)
        changes.modelEdits = try TableLoader.writable(changes.modelEdits)
        _ = try PBIXWriter.save(source: src, to: dst, changes: changes)
        if let dumpPath = ProcessInfo.processInfo.environment["BIPRO_DUMP_PHASE_L_PBIX"], !dumpPath.isEmpty {
            let outURL = URL(fileURLWithPath: dumpPath)
            try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: outURL)
            try FileManager.default.copyItem(at: dst, to: outURL)
        }

        let reopened = try Workspace(data: Data(contentsOf: dst))
        let meta = try #require(reopened.metadata)
        let page = try #require(reopened.report.pages.first(where: { $0.id == pageID }))

        #expect(page.objects.color("background", "color") == .string("#F8FAFC"))
        #expect(page.objects.color("outspace", "color") == .string("#E5E7EB"))
        #expect(PBIRPagePatch.readPageMobileState(from: page) == mobile)
        #expect(page.visuals.first(where: { $0.id == slicerID })?.syncGroup?.groupName == "RegionSync")
        let reopenedTable = try #require(page.visuals.first(where: { $0.id == tableID }))
        let reopenedLine = try #require(page.visuals.first(where: { $0.id == lineID }))
        #expect(SparklineSpec.loadAll(from: reopenedTable).count == 1)
        #expect(VisualCalculationSpec.loadAll(from: reopenedTable).count == 1)
        #expect(AnomalyDetectionConfig.load(from: reopenedLine).isEnabled == true)
        // Xác nhận sạch visual.objects (không ghi khoá lạ làm lệch schema Desktop 2.160)
        #expect(reopenedTable.objects.json[SparklineSpec.pbirObjectName] == nil)
        #expect(reopenedTable.objects.json[VisualCalculationSpec.pbirObjectName] == nil)
        #expect(reopenedLine.objects.json[AnomalyDetectionConfig.pbirObjectName] == nil)
        #expect(page.visuals.contains(where: { $0.type == "decompositionTreeVisual" }))
        #expect(page.visuals.contains(where: { $0.type == "narrative" }))
        #expect(page.visuals.contains(where: { $0.type == "keyInfluencers" }))
        #expect(meta.calculationGroupDefinitions.count == 1)
        #expect(FieldsParameterDefinition.loadAll(from: meta).count == 1)
        #expect(meta.userTables.contains(where: { $0.name == "WhatIf" }))
        #expect(meta.columns.contains(where: { $0.name == "Region Grp" }))
    }
}
