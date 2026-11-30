import XCTest

/// Nút Ribbon vô hiệu có chủ ý (Phase I, US8, T095): với mọi mục `ribbon` đang `disabled-by-design` trong
/// `docs/ui-test/COVERAGE.tsv`, tìm nút theo mã, kiểm `isEnabled == false` và tooltip nêu lý do (cột `expect`,
/// `tooltip:<chuỗi tiếng Anh>`, so khớp mờ đoạn đầu). Ô visual chưa hỗ trợ kiểm ở `VisualSweepTests` (UI-VIS-unsupported).
/// Mã ca (khớp cột `test` của sổ phủ): UI-RIB-DIS-report, UI-RIB-DIS-table, UI-RIB-DIS-model, UI-RIB-DIS-daxQuery, UI-RIB-DIS-tmdl.
final class DisabledByDesignTests: BIProTestCase {
    struct Row { let id: String, tab: String, reason: String }

    /// Mục `ribbon` `disabled-by-design` của một workspace, theo thứ tự trong sổ.
    static func rows(workspace: String) throws -> [Row] {
        let url = AppLauncher.repoRoot.appendingPathComponent("docs/ui-test/COVERAGE.tsv")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { throw XCTSkip("Thiếu docs/ui-test/COVERAGE.tsv") }
        return text.split(separator: "\n").dropFirst().compactMap { line in
            let c = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard c.count >= 7, c[0] == "ribbon", c[3] == "disabled-by-design" else { return nil }
            let context = c[2].split(separator: "/").map(String.init)
            guard context.count == 2, context[0] == workspace else { return nil }
            let reason = c[6].hasPrefix("tooltip:") ? String(c[6].dropFirst("tooltip:".count)) : ""
            return Row(id: c[1], tab: context[1], reason: reason)
        }
    }

    private func ribbonButton(_ id: String) -> XCUIElement {
        element(IDs.ribbonPanel).descendants(matching: .any).matching(identifier: IDs.ribbonCommand(id)).firstMatch
    }

    /// Mở Nhom6, thêm trang trống (trang Nhom6 có hàng trăm phần tử trợ năng), sang workspace.
    private func prepare(workspace: String) throws {
        try openNhom6()
        let addPage = app.buttons.matching(NSPredicate(format: "label == 'New page' AND NOT (identifier BEGINSWITH 'bipro.')")).firstMatch
        XCTAssertTrue(addPage.waitUntilExists(Timeouts.ui), "Không thấy nút + của thanh trang")
        addPage.click()
        let railID = IDs.rail(workspace == "daxQuery" ? "dax" : workspace)
        require(railID).click()
        XCTAssertTrue(element(railID).waitUntil("isSelected == true", timeout: Timeouts.ui), "Không chuyển được sang workspace \(workspace)")
        if workspace == "report" {
            // Tab Data/Drill chỉ hiện khi đang chọn một visual: thêm một Card rỗng (nó được chọn sẵn).
            require(IDs.ribbonTab("home")).click()
            require(IDs.ribbonCommand("newVisual")).click()
            _ = require(IDs.canvasHandle("se"))
        }
        if workspace == "table" {
            // Bảng nhỏ (14 hàng) để Table view nhẹ.
            require(IDs.dataPaneTable("Dim_Trans_Type")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        }
    }

    func check(workspace: String) throws {
        let rows = try Self.rows(workspace: workspace)
        XCTAssertFalse(rows.isEmpty, "Sổ không có nút vô hiệu có chủ ý nào ở \(workspace)")
        try prepare(workspace: workspace)
        var currentTab = ""
        for row in rows {
            if row.tab != currentTab {
                if row.tab == "columnTools" {
                    // Tab Column tools chỉ hiện khi đang chọn một cột.
                    let column = app.descendants(matching: .any)
                        .matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.datapane.field.Dim_Trans_Type.'")).firstMatch
                    XCTAssertTrue(column.waitUntilExists(Timeouts.ui), "Không thấy cột của Dim_Trans_Type")
                    column.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
                }
                let tab = element(IDs.ribbonTab(row.tab))
                XCTAssertTrue(tab.waitUntilExists(Timeouts.ui), "Không thấy tab \(row.tab) ở \(workspace)")
                if !tab.isSelected { tab.click() }      // bấm lại tab đang chọn sẽ thu gọn Ribbon
                currentTab = row.tab
            }
            let button = ribbonButton(row.id)
            guard button.waitUntilExists(Timeouts.ui) else { XCTFail("\(workspace)/\(row.tab): không thấy nút \(row.id)"); continue }
            XCTAssertFalse(button.isEnabled, "\(workspace)/\(row.tab): nút \(row.id) đang bật dù sổ ghi vô hiệu có chủ ý")
            guard !row.reason.isEmpty else { continue }
            let tip = tooltip(of: button) ?? ""
            XCTAssertTrue(TooltipText.matchesIgnoringShortcuts(tip, String(row.reason.prefix(32))),
                          "\(workspace)/\(row.tab): tooltip của \(row.id) là \"\(tip)\", chờ \"\(row.reason)\"")
        }
    }

    func testReportHasNoDisabledByDesign() throws {
        let rows = try Self.rows(workspace: "report")
        XCTAssertTrue(rows.isEmpty, "Phase L Đợt 5 đã mở đủ 8 mục cuối cùng: Report view không còn disabled-by-design")
    }
    func testTableHasNoDisabledByDesign() throws {
        let rows = try Self.rows(workspace: "table")
        XCTAssertTrue(rows.isEmpty, "Phase L Đợt 4 đã mở Data groups: Table view không còn disabled-by-design")
    }
    func testModelHasNoDisabledByDesign() throws {
        let rows = try Self.rows(workspace: "model")
        XCTAssertTrue(rows.isEmpty, "Phase L Đợt 4 đã mở Calculation group & New parameter: Model view không còn disabled-by-design")
    }
    func testDaxQueryHasNoDisabledByDesign() throws {
        let rows = try Self.rows(workspace: "daxQuery")
        XCTAssertTrue(rows.isEmpty, "Phase L Đợt 1 đã mở đủ lệnh DAX query view: không còn disabled-by-design")
    }
    func testTmdlHasNoDisabledByDesign() throws {
        let rows = try Self.rows(workspace: "tmdl")
        XCTAssertTrue(rows.isEmpty, "Phase L Đợt 1 đã mở đủ lệnh TMDL view: không còn disabled-by-design")
    }
}
