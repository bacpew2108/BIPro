import Foundation

/// Mã định danh phần tử, bản sao phía UI test của `Sources/BIPro/DesignSystem/AccessibilityID.swift` (test không import được app).
/// Nguồn sự thật: `specs/017-i-ui-test-xcode/contracts/accessibility-identifiers.md`.
/// `Tests/BIProTests/PhaseI/AXIDContractTests` kiểm hai tệp này có cùng tập mã; sửa cả hai cùng lúc.
enum IDs {
    // MARK: Cửa sổ và thanh tiêu đề
    static let windowMain = "bipro.window.main"
    static let titlebarSave = "bipro.titlebar.save"
    static let titlebarUndo = "bipro.titlebar.undo"
    static let titlebarRedo = "bipro.titlebar.redo"
    static let titlebarSettings = "bipro.titlebar.settings"
    static let titlebarTheme = "bipro.titlebar.theme"

    // MARK: Ribbon, Rail
    static func ribbonTab(_ tab: String) -> String { "bipro.ribbon.tab.\(tab)" }
    static func ribbonCommand(_ commandID: String) -> String { "bipro.ribbon.cmd.\(commandID)" }
    static func rail(_ workspace: String) -> String { "bipro.rail.\(workspace)" }
    static let ribbonPanel = "bipro.ribbon.panel"

    // MARK: Màn hình Khởi động, Backstage, Options
    static func startCard(_ card: String) -> String { "bipro.start.card.\(card)" }
    static let startRecentList = "bipro.start.recent.list"
    static func startRecentItem(_ index: Int) -> String { "bipro.start.recent.item.\(index)" }
    static func backstageItem(_ item: String) -> String { "bipro.backstage.item.\(item)" }
    static let backstageRecentList = "bipro.backstage.recent.list"
    static func backstageRecentItem(_ index: Int) -> String { "bipro.backstage.recent.item.\(index)" }
    static func optionsSection(_ section: String) -> String { "bipro.options.section.\(section)" }

    // MARK: Cài đặt
    static let settingsWindow = "bipro.settings.window"
    static func settingsAppearance(_ value: String) -> String { "bipro.settings.appearance.\(value)" }
    static func settingsLanguage(_ value: String) -> String { "bipro.settings.language.\(value)" }

    // MARK: Canvas, trang
    static let canvasPage = "bipro.canvas.page"
    static func canvasVisual(_ visualID: String) -> String { "bipro.canvas.visual.\(visualID)" }
    static func canvasInteraction(target: String, effect: String) -> String { "bipro.canvas.interaction.\(target).\(effect)" }
    static func canvasHandle(_ handle: String) -> String { "bipro.canvas.handle.\(handle)" }
    static func pageTab(_ pageID: String) -> String { "bipro.pages.tab.\(pageID)" }

    // MARK: Pane
    static func dataPaneTable(_ table: String) -> String { "bipro.datapane.table.\(table)" }
    static func dataPaneField(table: String, column: String) -> String { "bipro.datapane.field.\(table).\(column)" }
    static let dataPaneSearch = "bipro.datapane.search"
    static func dataPaneMeasure(table: String, name: String) -> String { "bipro.datapane.measure.\(table).\(name)" }
    static func dataPaneHierarchy(table: String, name: String) -> String { "bipro.datapane.hierarchy.\(table).\(name)" }
    static func buildWell(_ name: String) -> String { "bipro.buildpane.well.\(name)" }
    /// Dòng một trường đã nằm trong ô (`role` viết thường, `index` từ 0).
    static func buildField(_ role: String, _ index: Int) -> String { "bipro.buildpane.field.\(role).\(index)" }
    static let filtersPane = "bipro.filters.pane"
    static func visualGallery(_ type: String) -> String { "bipro.vis.gallery.\(type)" }
    static func filterAdd(_ level: String) -> String { "bipro.filters.add.\(level)" }
    static func filterCard(_ title: String) -> String { "bipro.filters.card.\(title)" }
    static func filterRemove(_ title: String) -> String { "bipro.filters.remove.\(title)" }
    static let bookmarksAdd = "bipro.bookmarks.add"
    static func bookmarkRow(_ id: String) -> String { "bipro.bookmarks.row.\(id)" }
    static func visualMore(_ type: String) -> String { "bipro.vis.more.\(type)" }
    static func formatCard(_ name: String) -> String { "bipro.format.card.\(name)" }
    static let formatSearch = "bipro.format.search"
    static func analytics(_ item: String) -> String { "bipro.analytics.\(item)" }

    // MARK: DAX, Model, Table, Power Query, Get Data, Export
    static let daxEditor = "bipro.dax.editor"
    static let daxRun = "bipro.dax.run"
    static let daxResults = "bipro.dax.results"
    static func modelRelationship(_ id: String) -> String { "bipro.model.relationship.\(id)" }
    static func modelTable(_ table: String) -> String { "bipro.model.table.\(table)" }
    static let tableGrid = "bipro.table.grid"
    static let tableFilter = "bipro.table.filter"
    static let tableCell = "bipro.table.cell"
    static func tableHeader(_ column: String) -> String { "bipro.table.header.\(column)" }
    static func pqStep(_ n: Int) -> String { "bipro.pq.step.\(n)" }
    static func pqAdvanced(_ part: String) -> String { "bipro.pq.advanced.\(part)" }
    static func getDataConnector(_ kind: String) -> String { "bipro.getdata.connector.\(kind)" }
    static func export(_ format: String) -> String { "bipro.export.\(format)" }

    // MARK: Phase J (specs/018-j-chinh-giao-dien/contracts/ui-contracts.md §1)
    static let needDataBanner = "bipro.report.needDataBanner"
    static let needDataBannerClose = "bipro.report.needDataBanner.close"
    static func pqTab(_ tab: String) -> String { "bipro.pq.tab.\(tab)" }
    static func pqCommand(_ id: String) -> String { "bipro.pq.cmd.\(id)" }
    static let pqQueriesCollapse = "bipro.pq.queries.collapse"
    static let pqSettingsClose = "bipro.pq.settings.close"
    static let pqFormulaBarExpand = "bipro.pq.formulabar.expand"
    static let pqPivotValues = "bipro.pq.pivot.values"
    static let pqPivotAggregation = "bipro.pq.pivot.aggregation"
    static let pqStatusLeft = "bipro.pq.status.left"
    static let pqStatusRight = "bipro.pq.status.right"
    static func pqPending(_ action: String) -> String { "bipro.pq.pending.\(action)" }
    static let pqGridCorner = "bipro.pq.grid.corner"
    static func pqNavigation(_ action: String) -> String { "bipro.pq.navigation.\(action)" }
    static func pqInsertStep(_ action: String) -> String { "bipro.pq.insertstep.\(action)" }
    static func pqSavedFilter(_ action: String) -> String { "bipro.pq.savedfilter.\(action)" }
    static func pqColumnTypeMenu(_ column: String) -> String { "bipro.pq.col.type.\(column)" }
    static func pqColumnFilterButton(_ column: String) -> String { "bipro.pq.col.filter.\(column)" }
    static func pqGoToColumn(_ part: String) -> String { "bipro.pq.gotocolumn.\(part)" }
    static func pqColumnFilter(_ part: String) -> String { "bipro.pq.colfilter.\(part)" }
    static func pqFilterRows(_ part: String) -> String { "bipro.pq.filterrows.\(part)" }
    static func modelCardRow(table: String, column: String) -> String { "bipro.model.card.\(table).row.\(column)" }
    static func modelLine(from: String, fromColumn: String, to: String, toColumn: String) -> String {
        "bipro.model.line.\(from).\(fromColumn).\(to).\(toColumn)"
    }

    // MARK: Phase O (specs/020-o-hoan-thien-04-beta/contracts/phase-o-contracts.md §1)
    static let pageTabsDesktopLayout = "bipro.pagetabs.desktopLayout"
    static let pageTabsMobileLayout = "bipro.pagetabs.mobileLayout"
    static let qnaConvertToVisual = "bipro.qna.convertToVisual"
    static func pqRunScript(_ part: String) -> String { "bipro.pq.runScript.\(part)" }
    static let tmdlPreviewDiff = "bipro.tmdl.previewDiff"
    static let tmdlDiffApply = "bipro.tmdl.diff.apply"
    static let tmdlNewScript = "bipro.tmdl.newScript"
    static let upgradeLegacyPBIR = "bipro.report.upgradeLegacyPBIR"
    static func azureMapBaseStyle(_ style: String) -> String { "bipro.azureMap.baseStyle.\(style)" }

    // MARK: Phase P (specs/021-p-nang-cap-05-beta/contracts/phase-p-contracts.md §1)
    static func pqStepFolding(_ n: Int) -> String { "bipro.pq.step.folding.\(n)" }
    static let pqViewNativeQuery = "bipro.pq.viewNativeQuery"
    static let perfCopyQuery = "bipro.perf.copyQuery"
    static let perfRunInDax = "bipro.perf.runInDax"
    static let perfExportJson = "bipro.perf.exportJson"
    static let daxFormat = "bipro.dax.format"
    static let visImportPbiviz = "bipro.vis.importPbiviz"
    static let pbipReloadBanner = "bipro.pbip.reloadBanner"
    static let pbitParameterPrompt = "bipro.pbit.parameterPrompt"
    static let moreVisualsFromFile = "bipro.ribbon.cmd.moreVisuals.fromFile"
    static func cvCaution(_ part: String? = nil) -> String { part.map { "bipro.cv.caution.\($0)" } ?? "bipro.cv.caution" }
    static let cvImportSuccess = "bipro.cv.importSuccess"
    static func cvReimport(_ part: String? = nil) -> String { part.map { "bipro.cv.reimport.\($0)" } ?? "bipro.cv.reimport" }
    static let pbipSaveConflict = "bipro.pbip.saveConflict"
    static let calcGroupImplicitPrompt = "bipro.calcgroup.implicitPrompt"
    static let pbipOpenWarnings = "bipro.pbip.openWarnings"
    static let pbipRewrittenFiles = "bipro.pbip.rewrittenFiles"
    static func visCustom(_ guid: String) -> String { "bipro.vis.custom.\(guid)" }
    static func cvHost(_ part: String? = nil) -> String { part.map { "bipro.cv.host.\($0)" } ?? "bipro.cv.host" }
    static let pbipReloadBannerApply = "bipro.pbip.reloadBanner.apply"
    static let pbipReloadBannerDismiss = "bipro.pbip.reloadBanner.dismiss"
    static let pbipOpenError = "bipro.pbip.openError"
    static let pbitParameterLoad = "bipro.pbit.parameterPrompt.load"
    static let pbitParameterCancel = "bipro.pbit.parameterPrompt.cancel"
    static func pbitParameter(_ name: String) -> String { "bipro.pbit.parameterPrompt.param.\(name)" }

    // MARK: Thẻ trạng thái trống, hộp thoại
    static func emptyCard(_ kind: String) -> String { "bipro.empty.card.\(kind)" }
    /// `kind`: `default`, `cancel` hoặc `close`.
    static func dialog(_ name: String, _ kind: String) -> String { "bipro.dialog.\(name).\(kind)" }
}
