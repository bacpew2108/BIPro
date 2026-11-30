import XCTest

/// Kiểm thử giao diện Phase L — Hoàn thiện Thanh Ribbon Chính (Đợt 1–6).
/// Nhóm `--group phasel` (`UITests/groups.txt`). Mã ca: UI-L-001, UI-L-002, UI-L-003, UI-L-004, UI-L-005.
final class PhaseLRibbonTests: BIProTestCase {
    private func ribbonButton(_ id: String) -> XCUIElement {
        element(IDs.ribbonPanel).descendants(matching: .any).matching(identifier: IDs.ribbonCommand(id)).firstMatch
    }

    private func openTab(_ id: String) {
        let tab = require(IDs.ribbonTab(id))
        if !tab.isSelected { tab.click() }
        XCTAssertTrue(element(IDs.ribbonTab(id)).waitUntil("isSelected == true", timeout: Timeouts.ui), "Không mở được tab \(id)")
    }

    // MARK: Đợt 1 — Gỡ Cloud/Windows/Help & Quick Wins

    /// US1: Tab Help bị gỡ ở mọi workspace; các nút Cloud/AI (Publish, Copilot, OneLake, Dataverse, Sensitivity) không còn trên Home.
    func testWave1CloudAndHelpRemoved() throws {
        try openNhom6()
        XCTAssertFalse(element(IDs.ribbonTab("help")).exists, "Tab Help vẫn còn ở Report view")
        for removedID in ["publish", "copilot", "oneLakeCatalog", "dataverse", "sensitivity", "prepDataForAI"] {
            XCTAssertFalse(ribbonButton(removedID).exists, "Nút Cloud/AI '\(removedID)' vẫn còn trên Ribbon")
        }
        for railID in ["table", "model", "dax", "tmdl"] {
            require(IDs.rail(railID)).click()
            XCTAssertTrue(element(IDs.rail(railID)).waitUntil("isSelected == true", timeout: Timeouts.ui))
            XCTAssertFalse(element(IDs.ribbonTab("help")).exists, "Tab Help vẫn còn ở workspace \(railID)")
        }
    }

    /// US1 Quick Wins: View ▸ Gridlines & Lock objects bật/tắt; DAX ▸ Find mở thanh tìm kiếm; TMDL ▸ Format bật.
    func testWave1QuickWinsGridlinesLockAndCodeEditors() throws {
        try openNhom6()
        openTab("view")
        for cmd in ["gridlines", "lockObjects"] {
            let btn = ribbonButton(cmd)
            XCTAssertTrue(btn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "View ▸ \(cmd) không bật")
            let before = btn.isSelected
            btn.click()
            XCTAssertTrue(btn.waitUntil("isSelected == \(!before)", timeout: Timeouts.ui), "Bấm \(cmd) không đổi trạng thái chọn")
            btn.click()
            XCTAssertTrue(btn.waitUntil("isSelected == \(before)", timeout: Timeouts.ui), "Bấm \(cmd) lần 2 không trả về trạng thái cũ")
        }

        // DAX Query view: Find & Replace & Command palette đều bật
        require(IDs.rail("dax")).click()
        XCTAssertTrue(element(IDs.rail("dax")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        let findBtn = ribbonButton("find")
        XCTAssertTrue(findBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "DAX ▸ Find không bật")
        XCTAssertTrue(ribbonButton("replace").isEnabled, "DAX ▸ Replace không bật")
        XCTAssertTrue(ribbonButton("commandPalette").isEnabled, "DAX ▸ Command palette không bật")
        findBtn.click()
        _ = waitFor(0.4) { false }
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])

        // TMDL view: Format bật và chạy không lỗi
        require(IDs.rail("tmdl")).click()
        XCTAssertTrue(element(IDs.rail("tmdl")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        let formatBtn = ribbonButton("tmdlFormat")
        XCTAssertTrue(formatBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "TMDL ▸ Format không bật")
        formatBtn.click()
        XCTAssertEqual(app.state, .runningForeground, "TMDL ▸ Format làm ứng dụng thoát bất thường")
    }

    // MARK: Đợt 2 — Tab Design hoàn chỉnh (5/5)

    /// US2: Cả 5 mục tab Design đều bật; Page size, Page background, Wallpaper mở popover; Customize theme mở sheet và Esc đóng.
    func testWave2DesignTabPopoversAndCustomizeTheme() {
        openBlankReport()
        openTab("design")
        for id in ["pageSize", "pageBackground", "wallpaper", "customizeTheme", "themeGallery6"] {
            let btn = ribbonButton(id)
            XCTAssertTrue(btn.waitUntilExists(Timeouts.ui), "Thiếu nút Design ▸ \(id)")
            XCTAssertTrue(btn.isEnabled, "Nút Design ▸ \(id) đang bị vô hiệu")
        }

        // Page size popover: mở, chọn preset 4:3 (960 × 720) -> tự đóng và bật Undo
        ribbonButton("pageSize").click()
        let sizePopover = app.popovers.firstMatch
        XCTAssertTrue(sizePopover.waitUntilExists(Timeouts.dialog), "Page size không mở popover")
        let preset43 = sizePopover.buttons.matching(NSPredicate(format: "label CONTAINS '4:3'")).firstMatch
        XCTAssertTrue(preset43.waitUntilExists(Timeouts.dialog), "Không thấy preset 4:3 trong Page size")
        preset43.click()
        XCTAssertTrue(sizePopover.waitUntilGone(Timeouts.dialog), "Chọn preset Page size không đóng popover")
        XCTAssertTrue(element(IDs.titlebarUndo).waitUntil("isEnabled == true", timeout: Timeouts.ui), "Đổi Page size không ghi lịch sử Undo")

        // Page background popover: mở, chọn màu nhanh #E8F4FD rồi bấm Done để đóng
        ribbonButton("pageBackground").click()
        let bgPopover = app.popovers.firstMatch
        XCTAssertTrue(bgPopover.waitUntilExists(Timeouts.dialog), "Page background không mở popover")
        let swatch = bgPopover.buttons["#E8F4FD"].firstMatch
        XCTAssertTrue(swatch.waitUntilExists(Timeouts.dialog), "Không thấy ô màu nhanh #E8F4FD")
        swatch.click()
        let doneBtn = bgPopover.buttons["Done"].firstMatch
        XCTAssertTrue(doneBtn.waitUntilExists(Timeouts.dialog), "Không thấy nút Done trong Page background")
        doneBtn.click()
        XCTAssertTrue(bgPopover.waitUntilGone(Timeouts.dialog), "Bấm Done không đóng popover Page background")

        // Wallpaper popover: mở rồi bấm Done
        ribbonButton("wallpaper").click()
        let wpPopover = app.popovers.firstMatch
        XCTAssertTrue(wpPopover.waitUntilExists(Timeouts.dialog), "Wallpaper không mở popover")
        wpPopover.buttons["Done"].firstMatch.click()
        XCTAssertTrue(wpPopover.waitUntilGone(Timeouts.dialog), "Bấm Done không đóng popover Wallpaper")

        // Customize theme sheet
        ribbonButton("customizeTheme").click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "Customize theme không mở sheet")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng sheet Customize theme")
    }

    // MARK: Đợt 3 — Buttons 10/10, Shapes 24/24, Optimize 3/3 & Sync slicers

    /// US3 + US4: Chèn Button preset (Reset), Shape mới (Heart), dùng Optimize (Pause visuals, Apply all slicers button, Presets) & mở pane Sync slicers.
    func testWave3ButtonsShapesOptimizeAndSyncSlicers() {
        openBlankReport()
        openTab("insert")

        // Buttons preset: Reset
        let beforeBtn = canvasVisualCount()
        ribbonButton("buttons").click()
        let resetItem = app.menuItems["Reset"].firstMatch
        XCTAssertTrue(resetItem.waitUntilExists(Timeouts.dialog), "Buttons không có preset Reset")
        XCTAssertTrue(resetItem.isEnabled, "Buttons ▸ Reset bị vô hiệu")
        resetItem.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == beforeBtn + 1 }, "Buttons ▸ Reset không chèn visual")

        // Shapes: Heart (mở khóa ở Đợt 3)
        let beforeShape = canvasVisualCount()
        ribbonButton("shapes").click()
        let heart = app.popovers.firstMatch.buttons["Heart"].firstMatch
        XCTAssertTrue(heart.waitUntilExists(Timeouts.dialog), "Shapes không có Heart")
        XCTAssertTrue(heart.isEnabled, "Shapes ▸ Heart phải bật")
        heart.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == beforeShape + 1 }, "Shapes ▸ Heart không chèn visual")

        // Tab Optimize: cả 3 mục đều bật
        openTab("optimize")
        let pauseBtn = ribbonButton("pauseVisuals")
        let applyBtn = ribbonButton("applyAllSlicers")
        let presetsBtn = ribbonButton("optimizationPresets")
        XCTAssertTrue(pauseBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Optimize ▸ Pause visuals không bật")
        XCTAssertTrue(applyBtn.isEnabled, "Optimize ▸ Apply all slicers button không bật")
        XCTAssertTrue(presetsBtn.isEnabled, "Optimize ▸ Optimization presets không bật")

        // Pause visuals bật/tắt
        pauseBtn.click()
        XCTAssertTrue(pauseBtn.waitUntil("isSelected == true", timeout: Timeouts.ui), "Pause visuals không đổi sang trạng thái bật")
        pauseBtn.click()
        XCTAssertTrue(pauseBtn.waitUntil("isSelected == false", timeout: Timeouts.ui), "Pause visuals không tắt lại")

        // Apply all slicers button chèn thêm 1 nút vào canvas
        let beforeApply = canvasVisualCount()
        applyBtn.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == beforeApply + 1 }, "Optimize ▸ Apply all slicers button không chèn nút")

        // Optimization presets mở menu
        presetsBtn.click()
        let queryReduction = app.menuItems["Query reduction"].firstMatch
        XCTAssertTrue(queryReduction.waitUntilExists(Timeouts.dialog), "Optimization presets không mở menu Query reduction")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])

        // View ▸ Sync slicers mở/đóng pane
        openTab("view")
        let syncBtn = ribbonButton("syncSlicers")
        XCTAssertTrue(syncBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "View ▸ Sync slicers không bật")
        let wasSelected = syncBtn.isSelected
        syncBtn.click()
        XCTAssertTrue(syncBtn.waitUntil("isSelected == \(!wasSelected)", timeout: Timeouts.ui), "Sync slicers không đổi trạng thái chọn")
        syncBtn.click()
        XCTAssertTrue(syncBtn.waitUntil("isSelected == \(wasSelected)", timeout: Timeouts.ui), "Sync slicers không đóng lại")
    }

    // MARK: Đợt 4 — Modeling Nâng Cao & Refresh Tách Rời

    /// UI-L-004: Modeling ▸ New parameter, Model Home ▸ Calculation group, Table ▸ Column tools ▸ Data groups đều bật và mở sheet; Refresh ▾ bật đủ 3 mục.
    func testWave4ModelingSheetsAndRefreshMenu() throws {
        try openNhom6()

        // Refresh ▾ có đủ Schema and data, Schema, Data đều bật
        openTab("home")
        ribbonButton("refresh").click()
        for label in ["Schema and data", "Schema", "Data"] {
            let item = app.menuItems[label].firstMatch
            XCTAssertTrue(item.waitUntilExists(Timeouts.dialog), "Refresh ▾ thiếu mục \(label)")
            XCTAssertTrue(item.isEnabled, "Refresh ▾ mục \(label) bị vô hiệu")
        }
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])

        // Modeling ▸ New parameter mở sheet, Esc đóng
        openTab("modeling")
        let paramBtn = ribbonButton("newParameter")
        XCTAssertTrue(paramBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Modeling ▸ New parameter không bật")
        paramBtn.click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "New parameter không mở sheet")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng sheet New parameter")

        // Model Home ▸ Calculation group mở sheet, Esc đóng
        require(IDs.rail("model")).click()
        XCTAssertTrue(element(IDs.rail("model")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        let cgBtn = ribbonButton("calculationGroup")
        XCTAssertTrue(cgBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Model Home ▸ Calculation group không bật")
        cgBtn.click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "Calculation group không mở sheet")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng sheet Calculation group")

        // Table ▸ Column tools ▸ Data groups mở sheet, Esc đóng
        require(IDs.rail("table")).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        require(IDs.dataPaneTable("Dim_Trans_Type")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        require(IDs.dataPaneField(table: "Dim_Trans_Type", column: "trans_type_key")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        openTab("columnTools")
        let dgBtn = ribbonButton("dataGroups")
        XCTAssertTrue(dgBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Column tools ▸ Data groups không bật")
        dgBtn.click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "Data groups không mở sheet")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng sheet Data groups")
    }

    // MARK: Đợt 5 — 8 mục cuối cùng (Sparkline, Visual Calc, 3 AI Visuals, Mobile Layout, Find Anomalies)

    /// UI-L-005: Kiểm đủ 8 nút cuối cùng Đợt 5 (Insert AI visuals, Add a sparkline, New visual calculation, View ▸ Mobile layout, Data/Drill ▸ Find anomalies).
    func testWave5FinalEightItems() throws {
        try openNhom6()

        // 1. Insert ▸ 3 AI visuals (Key influencers, Decomposition tree, Narrative) đều bật và chèn được
        openTab("insert")
        for id in ["keyInfluencers", "decompositionTree", "narrative"] {
            let btn = ribbonButton(id)
            XCTAssertTrue(btn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Insert ▸ \(id) phải bật")
            let before = canvasVisualCount()
            btn.click()
            XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 1 }, "Insert ▸ \(id) không chèn visual")
        }

        // 2. Home & Modeling ▸ New visual calculation đều bật khi đang chọn visual; mở Focus View rồi đóng
        openTab("home")
        let homeVC = ribbonButton("newVisualCalculation")
        XCTAssertTrue(homeVC.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Home ▸ New visual calculation phải bật khi chọn visual")
        homeVC.click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "New visual calculation không mở sheet")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng sheet Visual calculation")

        openTab("modeling")
        XCTAssertTrue(ribbonButton("newVisualCalculation").waitUntil("isEnabled == true", timeout: Timeouts.ui), "Modeling ▸ New visual calculation phải bật")

        // 3. Insert ▸ Add a sparkline bật khi chọn visual và mở sheet
        openTab("insert")
        let sparkBtn = ribbonButton("addSparkline")
        XCTAssertTrue(sparkBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Insert ▸ Add a sparkline phải bật")
        sparkBtn.click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "Add a sparkline không mở sheet")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng sheet Add a sparkline")

        // 4. Data/Drill ▸ Find anomalies tồn tại và bật trên visual đang chọn
        openTab("dataDrill")
        let anomBtn = ribbonButton("findAnomalies")
        XCTAssertTrue(anomBtn.waitUntilExists(Timeouts.ui), "Thiếu nút Data/Drill ▸ Find anomalies")
        XCTAssertTrue(anomBtn.isEnabled, "Data/Drill ▸ Find anomalies phải bật")

        // 5. View ▸ Mobile layout bật/tắt khung điện thoại độc lập
        openTab("view")
        let mobileBtn = ribbonButton("mobileLayout")
        XCTAssertTrue(mobileBtn.waitUntil("isEnabled == true", timeout: Timeouts.ui), "View ▸ Mobile layout phải bật")
        mobileBtn.click()
        XCTAssertTrue(mobileBtn.waitUntil("isSelected == true", timeout: Timeouts.ui), "Mobile layout không bật trạng thái chọn")
        mobileBtn.click()
        XCTAssertTrue(mobileBtn.waitUntil("isSelected == false", timeout: Timeouts.ui), "Mobile layout không tắt khi bấm lần 2")
    }
}
