import XCTest

/// Phase I, US7 (T079): quét các loại visual. Mã ca (cột `test` của sổ phủ, `kind=visual`): UI-VIS-charts, UI-VIS-data, UI-VIS-more,
/// UI-VIS-unsupported.
/// Mỗi loại: chèn (từ Visualizations pane hoặc popover More visuals) → gán trường theo công thức chung (cột `operation`, rồi
/// cột số `amount`) → kiểm visual đã vẽ (hết dòng "Add fields to draw") → đổi sang loại khác, trường còn → xoá (`⌫`) → `⌘Z`.
/// Mỗi loại in một dòng `VISUAL|loại|cách chèn|chèn|vẽ|đổi|xoá|hoàn tác|giây`; `scripts/ui_visual_import.py` nạp vào sổ.
final class VisualSweepTests: BIProTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = true
    }

    // MARK: Nhóm loại

    /// Có ô ở Visualizations pane, nhận trường như biểu đồ.
    static let charts = ["barChart", "columnChart", "clusteredBarChart", "clusteredColumnChart", "hundredPercentStackedBarChart",
                         "hundredPercentStackedColumnChart", "lineChart", "areaChart", "stackedAreaChart", "lineStackedColumnComboChart",
                         "lineClusteredColumnComboChart", "ribbonChart", "waterfallChart", "funnel", "scatterChart", "pieChart",
                         "donutChart", "treemap"]
    /// Có ô ở Visualizations pane, nhận trường nhưng không phải biểu đồ trục.
    static let dataVisuals = ["map", "filledMap", "gauge", "cardVisual", "multiRowCard", "kpi", "slicer", "tableEx", "pivotTable"]
    /// Không có ô ở Visualizations pane: chèn qua popover More visuals.
    static let moreVisuals = ["card", "advancedSlicerVisual", "listSlicer", "textSlicer", "hundredPercentStackedAreaChart",
                              "shapeMap", "textbox", "shape", "actionButton", "pageNavigator", "bookmarkNavigator", "image"]
    /// Ô có trong pane nhưng BI Pro chưa hỗ trợ: phải vô hiệu kèm tooltip.
    static let unsupported = ["azureMap", "rScript", "pythonScript", "keyInfluencers", "decompositionTree", "qa", "smartNarrative",
                              "paginatedReport", "powerApps", "powerAutomate", "arcGIS", "moreVisuals"]

    // MARK: Hỗ trợ

    private func canvasVisuals() -> [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.visual.'")).allElementsBoundByIndex
    }

    private func visualCount() -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.visual.'")).count
    }

    private func tickField(_ table: String, _ column: String) {
        let row = require(IDs.dataPaneField(table: table, column: column))
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 44, dy: 0)).click()
    }

    private func expandTable(_ table: String) {
        require(IDs.dataPaneTable(table)).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    /// Mở Nhom6 ở Report view và bung hai bảng dùng cho công thức trường.
    private func prepare() throws {
        try openNhom6()
        expandTable("Dim_Trans_Type")
        _ = require(IDs.dataPaneField(table: "Dim_Trans_Type", column: "operation"))
        expandTable("Fact_Transaction")
        _ = require(IDs.dataPaneField(table: "Fact_Transaction", column: "amount"))
    }

    /// Một truy vấn có điều kiện (không duyệt từng chữ: visual bảng có hàng trăm chữ, mỗi lần đọc ~4 giây).
    private func placeholderShown(in visual: XCUIElement) -> Bool {
        visual.descendants(matching: .staticText)
            .matching(NSPredicate(format: "value CONTAINS 'Add fields to' OR label CONTAINS 'Add fields to'")).count > 0
    }

    /// Chèn một loại; trả mã visual mới (phần tử `bipro.canvas.visual.*` chưa có trước đó).
    private func insert(_ type: String, viaMore: Bool) -> String? {
        let before = Set(canvasVisuals().map(\.identifier))
        if viaMore {
            // Popover còn mở từ lần trước (chèn hỏng) thì đóng trước, kẻo bấm nút lần nữa lại đóng nó.
            if app.popovers.count > 0 {
                app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
                _ = app.popovers.firstMatch.waitUntilGone(Timeouts.quick)
            }
            // Bấm lại tab đang chọn sẽ thu gọn Ribbon: chỉ bấm khi chưa chọn, rồi chờ nút hiện.
            let tab = require(IDs.ribbonTab("insert"))
            if !tab.isSelected { tab.click() }
            var more = element(IDs.ribbonCommand("moreVisuals"))
            if !more.waitForExistence(timeout: Timeouts.quick) {
                tab.click()
                more = require(IDs.ribbonCommand("moreVisuals"))
            }
            more.click()
            let item = element(IDs.visualMore(type))
            let scroll = app.popovers.firstMatch.scrollViews.firstMatch
            guard scroll.waitForExistence(timeout: Timeouts.dialog) else { return nil }
            // Lưới trong popover cuộn được và dựng lười (ô cuối chưa tồn tại tới khi cuộn tới): cuộn cho tới khi ô nằm trọn trong khung cuộn.
            var direction: CGFloat = -80
            var lastY = CGFloat.nan
            for _ in 0..<24 {
                if item.exists {
                    let area = scroll.frame, frame = item.frame
                    if frame.minY >= area.minY && frame.maxY <= area.maxY { break }
                    if frame.minY == lastY { direction = -direction }
                    lastY = frame.minY
                    scroll.scroll(byDeltaX: 0, deltaY: frame.minY < area.minY ? abs(direction) : -abs(direction))
                } else {
                    scroll.scroll(byDeltaX: 0, deltaY: direction)
                }
            }
            guard item.exists else { return nil }
            item.click()
        } else {
            let slot = element(IDs.visualGallery(type))
            guard slot.waitForExistence(timeout: Timeouts.ui) else { return nil }
            slot.click()
        }
        var created: String?
        _ = waitFor(Timeouts.ui) {
            created = self.canvasVisuals().map(\.identifier).first { !before.contains($0) }
            return created != nil
        }
        return created
    }

    /// Chạy một loại và in dòng kết quả.
    private func sweep(_ type: String, viaMore: Bool, fields: Bool) {
        let start = Date()
        var inserted = "no", drawn = "na", changed = "na", deleted = "no", undone = "no"
        defer {
            print("VISUAL|\(type)|\(viaMore ? "more" : "gallery")|\(inserted)|\(drawn)|\(changed)|\(deleted)|\(undone)|\(Int(Date().timeIntervalSince(start)))")
        }
        let countBefore = visualCount()
        guard let id = insert(type, viaMore: viaMore) else {
            XCTFail("Không chèn được visual loại \(type)")
            return
        }
        inserted = "yes"
        let visual = element(id)
        if fields {
            tickField("Dim_Trans_Type", "operation")
            tickField("Fact_Transaction", "amount")
            drawn = waitFor(Timeouts.ui) { !self.placeholderShown(in: visual) && (visual.label.contains("operation") || visual.label.contains("amount")) } ? "yes" : "no"
            if drawn == "yes", placeholderShown(in: visual) { drawn = "no" }
            // Đổi loại (khi visual đang chọn): trường phải được giữ.
            let target = type == "clusteredBarChart" ? "lineChart" : "clusteredBarChart"
            if viaMore == false, type != target {
                let slot = element(IDs.visualGallery(target))
                if slot.exists {
                    slot.click()
                    // Ô đích chuyển sang trạng thái chọn (không so nhãn: hai loại thanh/cột có thể trùng tên hiển thị).
                    changed = waitFor(Timeouts.ui) { slot.isSelected } ? "yes" : "no"
                }
            }
        }
        // Xoá bằng ⌫ (cần tiêu điểm ở canvas) rồi hoàn tác.
        // Visual vừa chèn đang được chọn: thử xoá ngay (bấm vào visual như pageNavigator có thể trúng nút trang bên trong);
        // chỉ khi tiêu điểm không ở canvas (vừa tích trường ở Data pane) mới bấm lấy tiêu điểm.
        app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        if !waitFor(Timeouts.quick, { self.visualCount() == countBefore }) {
            element(id).coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
            app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        }
        if waitFor(Timeouts.ui, { self.visualCount() == countBefore }) {
            deleted = "yes"
            app.typeKey("z", modifierFlags: .command)
            if waitFor(Timeouts.ui, { self.visualCount() == countBefore + 1 }) {
                undone = "yes"
                // Dọn: xoá lại để trang không đầy dần.
                app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
                if !waitFor(Timeouts.quick, { self.visualCount() == countBefore }) {
                    element(id).coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
                    app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
                    _ = waitFor(Timeouts.ui) { self.visualCount() == countBefore }
                }
            }
        }
        XCTAssertEqual(deleted, "yes", "\(type): ⌫ không xoá visual")
        XCTAssertEqual(undone, "yes", "\(type): ⌘Z không đưa visual đã xoá về")
    }

    // MARK: Ca

    /// Bộ khói (T080): mỗi họ một loại: thẻ, slicer, cột nhóm, đường, combo, tròn, bảng, bản đồ, đồng hồ, KPI.
    func testSmokeOnePerFamily() throws {
        try prepare()
        for type in ["cardVisual", "slicer", "clusteredColumnChart", "lineChart", "lineClusteredColumnComboChart", "pieChart",
                     "tableEx", "map", "gauge", "kpi"] {
            sweep(type, viaMore: false, fields: true)
        }
    }

    func testCharts() throws {
        try prepare()
        for type in Self.charts { sweep(type, viaMore: false, fields: true) }
    }

    func testDataVisuals() throws {
        try prepare()
        for type in Self.dataVisuals { sweep(type, viaMore: false, fields: true) }
    }

    func testMoreVisuals() throws {
        try prepare()
        for type in Self.moreVisuals { sweep(type, viaMore: true, fields: false) }
    }

    /// Ô chưa hỗ trợ: tồn tại, vô hiệu, tooltip nêu lý do.
    func testUnsupportedSlotsAreDisabledWithTooltip() throws {
        try prepare()
        for type in Self.unsupported {
            let slot = element(IDs.visualGallery(type))
            guard slot.waitForExistence(timeout: Timeouts.ui) else { XCTFail("Không thấy ô \(type)"); continue }
            XCTAssertFalse(slot.isEnabled, "Ô \(type) chưa hỗ trợ mà vẫn bật")
            let tip = tooltip(of: slot) ?? ""
            let ok = TooltipText.matches(tip, "doesn't support this visual yet")
            print("TOOLTIP|visual|gallery|\(type)|\(ok ? "ok" : "mismatch")|\(tip)")
            XCTAssertTrue(ok, "Ô \(type): tooltip phải nêu BI Pro chưa hỗ trợ; đọc được \"\(tip)\"")
        }
    }
}
