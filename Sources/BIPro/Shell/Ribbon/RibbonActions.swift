import AppKit
import Connectors
import Foundation
import PBIXKit

/// Phân loại một `RibbonCommandID` có hành động thực thi hay không có hành động (`X`/`P`/container).
enum RibbonActionKind: Equatable, Sendable {
    case active
    case noop
}

/// Kết quả thực thi một lệnh Ribbon.
enum RibbonActionResult: Equatable, Sendable {
    case performed
    case noop
}

/// Ánh xạ `RibbonCommandID` sang các hàm `DocumentState` / `LayoutEditor` hiện có.
/// KHÔNG viết lại logic nghiệp vụ; chỉ gọi lại hàm hiện có để bảo toàn hành vi v1.2 (kể cả hoàn tác ⌘Z và lưu T2).
enum RibbonActions {
    static func actionKind(for id: RibbonCommandID) -> RibbonActionKind {
        switch id {
        case .paste, .cut, .copy, .formatPainter,
             .getData, .excelWorkbook, .sqlServer, .enterData, .recentSources, .transformData, .refresh,
             .newPage, .newVisual, .textBox, .moreVisuals, .buttons, .shapes, .image,
             .manageRelationships, .newMeasure, .quickMeasure, .newColumn, .newTable,
             .markAsDateTable, .manageRoles, .viewAs,
             .themeGallery6, .themeGallery, .customizeTheme, .downloadTheme, .importTheme, .pageSize, .pageBackground, .wallpaper,
             .pageView, .gridlines, .snapToGrid, .lockObjects, .showFilters, .showBookmarks, .showSelection, .syncSlicers,
             .pauseVisuals, .refreshVisuals, .optimizationPresets, .applyAllSlicers, .performanceAnalyzer,
             .editInteractions, .selectionPane, .align, .group, .bringForward, .sendBackward,
             .visualTable, .dataPointTable, .applyDrillFiltersTo, .switchToNextLevel, .expandNextLevel, .drillUp, .drillDown, .drillThrough,
             .tableName, .columnName, .dataType, .format, .currencyFormat, .percentFormat, .thousandsFormat, .decimalFormat, .decimalPlaces,
             .summarization, .dataCategory, .sortByColumn,
             .daxFormat, .tmdlFormat, .comment, .uncomment, .find, .replace, .commandPalette,
             .dataGroups, .groups, .newParameter, .calculationGroup,
             .keyInfluencers, .decompositionTree, .narrative, .addSparkline,
             .newVisualCalculation, .mobileLayout, .findAnomalies:
            return .active

        case .clipboardStack, .themeActionsStack, .drillActionsStackLeft, .drillActionsStackRight, .formattingQuickRow:
            return .noop
        }
    }

    @MainActor
    @discardableResult
    static func perform(_ id: RibbonCommandID, state: DocumentState, tab: RibbonTabID? = nil) -> RibbonActionResult {
        switch id {
        // MARK: Clipboard
        case .paste:
            if state.mode == .daxQuery {
                return state.daxPaste() ? .performed : .noop
            }
            if state.mode == .tmdl {
                return state.tmdlPaste() ? .performed : .noop
            }
            guard state.editMode && state.canEditCanvas && state.layout.hasClipboard else { return .noop }
            _ = state.layout.paste()
            state.visualID = state.layout.primary
            return .performed

        case .cut:
            if state.mode == .daxQuery {
                return state.daxCut() ? .performed : .noop
            }
            if state.mode == .tmdl {
                return state.tmdlCut() ? .performed : .noop
            }
            guard state.editMode && state.canEditCanvas && !state.layout.selection.isEmpty else { return .noop }
            state.layout.cut()
            state.visualID = state.layout.primary
            return .performed

        case .copy:
            if state.mode == .table {
                return state.copyTableSelectionToPasteboard() ? .performed : .noop
            }
            if state.mode == .daxQuery {
                return state.daxCopy() ? .performed : .noop
            }
            if state.mode == .tmdl {
                return state.tmdlCopy() ? .performed : .noop
            }
            guard state.editMode && state.canEditCanvas && !state.layout.selection.isEmpty else { return .noop }
            state.layout.copy()
            return .performed

        case .formatPainter:
            if state.layout.isFormatPainterActive {
                state.layout.cancelFormatPainter()
                return .performed
            }
            guard state.editMode && state.canEditCanvas && state.layout.selection.count == 1 else { return .noop }
            state.layout.beginFormatPainter()
            return .performed

        // MARK: Data & Queries
        case .getData:
            state.showGetData()
            return .performed

        case .excelWorkbook:
            state.showGetData(kind: .excel)
            return .performed

        case .sqlServer:
            // Mở luồng kết nối CSDL (PostgreSQL) làm hành động chính khi bấm trực tiếp; menu chi tiết chọn PostgreSQL / SQLite.
            state.showGetData(kind: .postgres)
            return .performed

        case .enterData:
            state.showEnterData()
            return .performed

        case .recentSources:
            // Mở qua menu thả xuống trong RibbonItemViews.
            return .performed

        case .transformData:
            state.showQueryEditor()
            return .performed

        case .refresh:
            state.startRefreshAll()
            return .performed

        // MARK: Insert
        case .newPage:
            state.addPage()
            return .performed

        case .newVisual:
            let visualType = (tab == .insert) ? "clusteredColumnChart" : "cardVisual"
            state.insertVisual(visualType)
            return .performed

        case .textBox:
            state.insertVisual("textbox")
            return .performed

        case .image:
            state.pickAndInsertImage()
            return .performed

        case .moreVisuals, .buttons, .shapes:
            // Mở qua menu / popover trong RibbonItemViews & RibbonMenus.
            return .performed

        // MARK: Modeling & Calculations
        case .manageRelationships:
            state.showManageRelationshipsSheet = true
            return .performed

        case .newMeasure:
            guard let table = state.table ?? state.workspace.userTables.first?.name else { return .noop }
            if state.mode == .report || state.mode == .model {
                state.newMeasureInTableView(table: table)
            } else {
                state.beginNewMeasure(table: table)
            }
            return .performed

        case .quickMeasure:
            guard state.modelEditingBlocker == nil,
                  !(state.workspace.metadata?.measures.isEmpty ?? true) else { return .noop }
            state.showQuickMeasureSheet = true
            return .performed

        case .newColumn:
            guard let table = state.table else { return .noop }
            state.beginNewColumn(table: table)
            return .performed

        case .newTable:
            state.beginNewTable()
            return .performed

        case .markAsDateTable:
            guard state.modelEditingBlocker == nil, state.table != nil else { return .noop }
            state.showMarkDateTableSheet = true
            return .performed

        case .manageRoles:
            guard state.modelEditingBlocker == nil else { return .noop }
            state.showManageRolesSheet = true
            return .performed

        case .viewAs:
            guard state.workspace.metadata != nil else { return .noop }
            state.showViewAsRoleSheet = true
            return .performed

        // MARK: Design
        case .themeGallery:
            state.showThemeGallerySheet = true
            return .performed

        case .customizeTheme:
            state.showCustomizeThemeSheet = true
            return .performed

        case .themeGallery6, .downloadTheme, .importTheme, .pageSize, .pageBackground, .wallpaper:
            // Xử lý trực tiếp bởi popover / file panel ở RibbonItemViews & ThemePickerPopover.
            return .performed

        // MARK: View & Optimize
        case .pageView:
            state.fitsWidth = false
            state.zoom = nil
            return .performed

        case .snapToGrid:
            AppPreferences.shared.snapToGrid.toggle()
            return .performed

        case .gridlines:
            AppPreferences.shared.showGridlines.toggle()
            return .performed

        case .lockObjects:
            state.layout.isObjectsLocked.toggle()
            return .performed

        case .showFilters:
            state.showFilters.toggle()
            return .performed

        case .showBookmarks:
            state.showBookmarks.toggle()
            return .performed

        case .showSelection, .selectionPane:
            state.showSelection.toggle()
            return .performed

        case .performanceAnalyzer:
            state.showPerformanceAnalyzer.toggle()
            return .performed

        case .syncSlicers:
            state.showSyncSlicers.toggle()
            return .performed

        case .pauseVisuals:
            state.interaction.isVisualsPaused.toggle()
            return .performed

        case .refreshVisuals:
            state.interaction.refreshVisualsOnce()
            return .performed

        case .optimizationPresets:
            // Mở qua menu thả xuống trong RibbonItemViews.
            return .performed

        case .applyAllSlicers:
            guard state.insertActionButton("applyAllSlicers") != nil else { return .noop }
            return .performed

        // MARK: Format & Data / Drill
        case .editInteractions:
            state.layout.isEditingInteractions.toggle()
            return .performed

        case .align:
            // Mở qua menu AlignCommand.
            return .performed

        case .bringForward:
            state.reorder(.forward)
            return .performed

        case .sendBackward:
            state.reorder(.backward)
            return .performed

        case .group:
            state.groupSelection()
            return .performed

        case .visualTable:
            guard let visual = state.visual,
                  state.interaction.loadedDataViews[visual.id] != nil else { return .noop }
            state.showDataTableVisualID = visual.id
            return .performed

        case .applyDrillFiltersTo:
            // Menu thả xuống ở `RibbonColumnFieldControlView` tự đặt phạm vi (Entire page / Selected visual).
            return .performed

        case .dataPointTable:
            guard let page = state.page, !state.interaction.state(for: page).selection.points.isEmpty else { return .noop }
            state.showDataPointTable = true
            return .performed

        case .drillUp:
            guard let page = state.page, let visual = state.visual else { return .noop }
            state.interaction.drillUp(page: page, visual: visual)
            return .performed

        case .drillDown:
            guard let visual = state.visual else { return .noop }
            state.interaction.toggleDrillMode(visual)
            return .performed

        case .switchToNextLevel:
            guard let visual = state.visual,
                  let spec = state.interaction.loadedSpecs[visual.id] else { return .noop }
            state.interaction.switchToNextLevel(visual: visual, spec: spec)
            return .performed

        case .expandNextLevel:
            guard let visual = state.visual,
                  let spec = state.interaction.loadedSpecs[visual.id] else { return .noop }
            state.interaction.nextLevel(visual: visual, spec: spec)
            return .performed

        case .drillThrough:
            guard let page = state.page,
                  let first = state.interaction.selectedPointDrillthroughTargets(on: page).first else { return .noop }
            state.interaction.applyDrillthrough(to: first.page, values: first.values)
            state.pageID = first.page.id
            return .performed

        // MARK: Table / Column Tools (chủ yếu qua field control; nút nhanh format gọi ColumnFormatShortcut)
        case .currencyFormat:
            return applyColumnQuickFormat(state: state) { ColumnFormatShortcut.currency(current: $0) }

        case .percentFormat:
            return applyColumnQuickFormat(state: state) { ColumnFormatShortcut.percent(current: $0) }

        case .thousandsFormat:
            return applyColumnQuickFormat(state: state) { ColumnFormatShortcut.toggleThousandsSeparator(current: $0) }

        case .decimalFormat:
            return applyColumnQuickFormat(state: state) { ColumnFormatShortcut.toggleTwoDecimals(current: $0) }

        case .tableName, .columnName, .dataType, .format, .decimalPlaces, .summarization, .dataCategory, .sortByColumn:
            return .performed

        // MARK: DAX & TMDL Editing
        case .daxFormat:
            guard state.daxQueries.indices.contains(state.daxSelection) else { return .noop }
            state.formatActiveDAXQuery()
            return .performed

        case .tmdlFormat:
            return state.formatActiveTMDL() ? .performed : .noop

        case .find:
            state.codeFindReplace.open(replace: false)
            return .performed

        case .replace:
            state.codeFindReplace.open(replace: true)
            return .performed

        case .commandPalette:
            state.searchFocusRequestToken += 1
            return .performed

        case .comment:
            guard state.daxQueries.indices.contains(state.daxSelection) else { return .noop }
            let lines = state.daxQueries[state.daxSelection].text.components(separatedBy: "\n")
            state.daxQueries[state.daxSelection].text = lines.map { line in
                line.isEmpty ? line : "// " + line
            }.joined(separator: "\n")
            return .performed

        case .uncomment:
            guard state.daxQueries.indices.contains(state.daxSelection) else { return .noop }
            let lines = state.daxQueries[state.daxSelection].text.components(separatedBy: "\n")
            state.daxQueries[state.daxSelection].text = lines.map { line in
                if line.hasPrefix("// ") { return String(line.dropFirst(3)) }
                if line.hasPrefix("//") { return String(line.dropFirst(2)) }
                return line
            }.joined(separator: "\n")
            return .performed

        // MARK: Phase L Đợt 4 — Data Groups, New Parameter, Calculation Group
        case .dataGroups, .groups:
            guard state.modelEditingBlocker == nil else { return .noop }
            state.showDataGroupsSheet = true
            return .performed

        case .newParameter:
            guard state.modelEditingBlocker == nil else { return .noop }
            state.showNewParameterSheet = true
            return .performed

        case .calculationGroup:
            guard state.modelEditingBlocker == nil else { return .noop }
            state.showCalculationGroupSheet = true
            return .performed

        // MARK: Phase L Đợt 5 + REA Desktop 2.160 — Sparkline, Visual Calc, 3 AI Visuals, Mobile Layout, Find Anomalies
        case .keyInfluencers:
            return state.insertVisual("keyDriversVisual") != nil ? .performed : .noop

        case .decompositionTree:
            return state.insertVisual("decompositionTreeVisual") != nil ? .performed : .noop

        case .narrative:
            return state.insertVisual("aiNarratives") != nil ? .performed : .noop

        case .addSparkline:
            guard state.canEditCanvas, state.editMode, state.visual != nil else { return .noop }
            state.showAddSparklineSheet = true
            return .performed

        case .newVisualCalculation:
            guard state.canEditCanvas, state.editMode, state.visual != nil else { return .noop }
            state.showVisualCalcSheet = true
            return .performed

        case .mobileLayout:
            guard state.canEditLayout else { return .noop }
            state.isMobileLayout.toggle()
            return .performed

        case .findAnomalies:
            guard state.canEditCanvas, state.editMode, let vis = state.visual else { return .noop }
            let current = AnomalyDetectionConfig.load(from: vis)
            let next = AnomalyDetectionConfig(isEnabled: !current.isEnabled, sensitivity: current.sensitivity)
            state.layout.setVisualAnnotation(
                name: AnomalyDetectionConfig.annotationName,
                value: AnomalyDetectionConfig.encodeAnnotationJSON(next),
                dropLegacyObjectKey: AnomalyDetectionConfig.pbirObjectName,
                visual: vis.id
            )
            return .performed

        // MARK: No-op (Stack containers)
        case .clipboardStack, .themeActionsStack, .drillActionsStackLeft, .drillActionsStackRight, .formattingQuickRow:
            return .noop
        }
    }

    @MainActor
    private static func applyColumnQuickFormat(state: DocumentState, transform: (String?) -> String) -> RibbonActionResult {
        guard state.modelEditingBlocker == nil,
              let table = state.table,
              let colName = state.column,
              let col = state.workspace.column(table: table, name: colName),
              col.dataType.isNumeric else { return .noop }
        let next = transform(col.formatString)
        if let reason = state.updateColumn(table: col.tableName, name: col.name, patch: ColumnPatch(formatString: .set(next)),
                                           coalesceKey: "column-\(col.id)-format") {
            state.layout.noteFieldRefusal(reason)
        }
        return .performed
    }
}
