import XCTest

/// Phase J, US2 (`specs/018-j-chinh-giao-dien`): Power Query Editor chiếm ~97% cửa sổ, Ribbon 5 tab (đã bỏ Help ở Phase K) và hiện hết nút, nút chưa làm
/// xám kèm tooltip, khung Queries / Query Settings / thanh công thức / thanh trạng thái.
/// Mã ca (khớp cột `test` của sổ phủ): UI-J-010 (cỡ cửa sổ), UI-J-011 (5 tab đủ nút), UI-J-012 (nút vô hiệu), UI-J-013 (khung).
final class PhaseJPowerQueryTests: BIProTestCase {
    private struct Row { let id: String, tab: String, enabled: Bool, reason: String }

    private static let groups: [(tab: String, names: [String])] = [
        ("home", ["Close", "New Query", "Data Sources", "Parameters", "Output Data", "Query", "Manage Columns", "Reduce Rows", "Sort",
                  "Transform", "Combine"]),
        ("transform", ["Table", "Any Column", "Text Column", "Number Column", "Date & Time Column", "Scripts"]),
        ("addColumn", ["General", "From Number", "From Date & Time"]),
        ("view", ["Layout", "Data Preview", "Parameters", "Columns", "Advanced", "Dependencies"]),
        ("tools", ["Step Diagnostics", "Session Diagnostics", "Diagnostic Options"]),
    ]

    /// Mục `pqribbon` của sổ phủ (danh sách nút sinh từ catalog của app).
    private static func ledger() throws -> [Row] {
        let url = AppLauncher.repoRoot.appendingPathComponent("docs/ui-test/COVERAGE.tsv")
        let text = try String(contentsOf: url, encoding: .utf8)
        return text.split(separator: "\n").dropFirst().compactMap { line in
            let c = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard c.count >= 7, c[0] == "pqribbon" else { return nil }
            let reason = c[6].hasPrefix("tooltip:") ? String(c[6].dropFirst("tooltip:".count)) : ""
            return Row(id: c[1], tab: c[2], enabled: c[3] == "covered", reason: reason)
        }
    }

    private func openEditor() throws {
        _ = try loadFileSource(kind: "csv", file: "sales_100.csv")
        let home = require(IDs.ribbonTab("home"))
        if !home.isSelected { home.click() }
        require(IDs.ribbonCommand("transformData")).click()
        XCTAssertTrue(element(IDs.pqTab("home")).waitUntilExists(Timeouts.load), "Power Query Editor không mở")
        XCTAssertTrue(element(IDs.pqStatusRight).waitUntilExists(Timeouts.load), "Bản xem trước không tính xong")
    }

    private func selectTab(_ tab: String) {
        require(IDs.pqTab(tab)).click()
        XCTAssertTrue(element(IDs.pqTab(tab)).waitUntil("isSelected == true", timeout: Timeouts.ui), "Không chọn được tab \(tab)")
    }

    /// UI-J-010: sheet rộng và cao 95–99% cửa sổ chính.
    func testEditorCoversNearlyWholeWindow() throws {
        try openEditor()
        let window = app.windows.firstMatch.frame
        let sheet = app.sheets.firstMatch.frame
        let width = sheet.width / window.width, height = sheet.height / window.height
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "power-query-size"; shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue((0.95...0.99).contains(width), "Rộng \(width) (sheet \(sheet), cửa sổ \(window))")
        XCTAssertTrue((0.95...0.99).contains(height), "Cao \(height) (sheet \(sheet), cửa sổ \(window))")
    }

    private func checkSizeAndItems(_ label: String) throws {
        let window = app.windows.firstMatch.frame
        let sheet = app.sheets.firstMatch.frame
        let width = sheet.width / window.width, height = sheet.height / window.height
        XCTAssertTrue((0.95...0.99).contains(width) && (0.95...0.99).contains(height),
                      "\(label): tỉ lệ \(width) × \(height) (sheet \(sheet), cửa sổ \(window))")
        let rows = try Self.ledger()
        let items = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.pq.cmd.'"))
        for (tab, _) in Self.groups {
            selectTab(tab)
            let shown = items.allElementsBoundByIndex.map { ($0.identifier, $0.frame) }
            let missing = rows.filter { $0.tab == tab }.filter { row in !shown.contains { $0.0 == IDs.pqCommand(row.id) } }
            XCTAssertTrue(missing.isEmpty, "\(label) tab \(tab) thiếu nút: \(missing.map(\.id))")
            let outside = shown.filter { $0.1.minX < sheet.minX - 1 || $0.1.maxX > sheet.maxX + 1 }.map(\.0)
            XCTAssertTrue(outside.isEmpty, "\(label) tab \(tab): nút tràn khỏi cửa sổ \(sheet): \(outside)")
        }
        selectTab("home")
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = "power-query-\(label)"; shot.lifetime = .keepAlways
        add(shot)
    }

    /// UI-J-014 (SC-002, SC-002a): cửa sổ nhỏ nhất và toàn màn hình — sheet 95–99% và mọi nút của 6 tab nằm trọn trong đó.
    func testEditorFitsSmallestAndFullScreen() throws {
        try openEditor()
        let close = IDs.dialog("queryEditor", "close")
        require(close).click()
        moveMainWindowToTopLeft()
        resizeMainWindow(to: CGSize(width: 1100, height: 680))
        XCTAssertLessThan(abs(app.windows.firstMatch.frame.width - 1100), 12, "Không đổi được cửa sổ về cỡ nhỏ nhất")
        require(IDs.ribbonCommand("transformData")).click()
        XCTAssertTrue(element(IDs.pqTab("home")).waitUntilExists(Timeouts.load))
        try checkSizeAndItems("smallest")
        require(close).click()
        app.windows.firstMatch.buttons[XCUIIdentifierFullScreenWindow].firstMatch.click()
        XCTAssertTrue(waitFor(Timeouts.load) { self.app.windows.firstMatch.frame.width > 1500 }, "Không vào được toàn màn hình")
        require(IDs.ribbonCommand("transformData")).click()
        XCTAssertTrue(element(IDs.pqTab("home")).waitUntilExists(Timeouts.load))
        try checkSizeAndItems("fullscreen")
    }

    /// UI-J-011: năm tab, mỗi tab đủ nhãn nhóm và đủ nút theo sổ, nút nào cũng nằm trọn trong cửa sổ Power Query (không cuộn).
    func testSixTabsShowGroupsAndItems() throws {
        let rows = try Self.ledger()
        XCTAssertGreaterThan(rows.count, 85, "Sổ phủ thiếu mục pqribbon")
        try openEditor()
        for (tab, names) in Self.groups {
            selectTab(tab)
            for name in names {
                let label = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", name, name)).firstMatch
                XCTAssertTrue(label.waitUntilExists(Timeouts.ui), "Tab \(tab) thiếu nhóm \(name)")
            }
            let sheet = app.sheets.firstMatch.frame
            for row in rows where row.tab == tab {
                let item = element(IDs.pqCommand(row.id))
                XCTAssertTrue(item.waitUntilExists(Timeouts.quick), "Tab \(tab) thiếu nút \(row.id)")
                let frame = item.frame
                XCTAssertTrue(frame.minX >= sheet.minX && frame.maxX <= sheet.maxX, "Nút \(row.id) tràn khỏi cửa sổ: \(frame) ngoài \(sheet)")
            }
            let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
            shot.name = "power-query-\(tab)"; shot.lifetime = .keepAlways
            add(shot)
        }
    }

    /// UI-J-012: mọi nút chưa làm đều xám; tooltip nêu đúng lý do (sau Phase K chỉ còn 2 nút R/Python).
    func testDisabledItemsHaveTooltips() throws {
        let rows = try Self.ledger().filter { !$0.enabled }
        XCTAssertEqual(rows.count, 2, "Sau Phase K chỉ còn đúng 2 nút vô hiệu (Run R script, Run Python script)")
        try openEditor()
        var checked = Set<String>()
        for (tab, _) in Self.groups {
            let inTab = rows.filter { $0.tab == tab }
            guard !inTab.isEmpty else { continue }
            selectTab(tab)
            for row in inTab {
                let button = element(IDs.pqCommand(row.id))
                guard button.waitUntilExists(Timeouts.ui) else { XCTFail("Không thấy \(row.id)"); continue }
                XCTAssertFalse(button.isEnabled, "\(row.id) đang bật dù sổ ghi vô hiệu có chủ ý")
                guard checked.insert("\(tab)|\(row.reason)").inserted else { continue }
                let tip = tooltip(of: button) ?? ""
                XCTAssertTrue(TooltipText.matchesIgnoringShortcuts(tip, String(row.reason.prefix(32))),
                              "Tooltip của \(row.id) là \"\(tip)\", chờ \"\(row.reason)\"")
            }
        }
    }

    /// UI-J-013: thu gọn Queries, đóng/mở Query Settings, mở rộng thanh công thức, ô chọn tab View, thanh trạng thái hai đầu.
    func testPanesFormulaBarAndStatus() throws {
        try openEditor()
        func text(_ value: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", value, value)).firstMatch
        }
        XCTAssertTrue(text("Queries [1]").waitUntilExists(Timeouts.ui), "Không thấy \"Queries [1]\"")
        require(IDs.pqQueriesCollapse).click()
        XCTAssertTrue(text("Queries [1]").waitUntilGone(Timeouts.ui), "Nút < không thu gọn khung Queries")
        require(IDs.pqQueriesCollapse).click()
        XCTAssertTrue(text("Queries [1]").waitUntilExists(Timeouts.ui), "Không mở lại được khung Queries")

        XCTAssertTrue(text("APPLIED STEPS").waitUntilExists(Timeouts.ui))
        require(IDs.pqSettingsClose).click()
        XCTAssertTrue(text("APPLIED STEPS").waitUntilGone(Timeouts.ui), "✕ không đóng Query Settings")
        selectTab("view")
        require(IDs.pqCommand("view.querySettings")).click()
        XCTAssertTrue(text("APPLIED STEPS").waitUntilExists(Timeouts.ui), "Ô Query Settings không mở lại khung")
        XCTAssertFalse(element(IDs.pqCommand("view.columnQuality")).isSelected, "Column quality phải tắt sẵn như Power BI")

        let expand = require(IDs.pqFormulaBarExpand)
        expand.click()
        XCTAssertTrue(expand.waitUntil("isSelected == true", timeout: Timeouts.ui), "Không mở rộng được thanh công thức")

        let left = require(IDs.pqStatusLeft), right = require(IDs.pqStatusRight)
        let leftText = (left.value as? String) ?? left.label, rightText = (right.value as? String) ?? right.label
        XCTAssertTrue(leftText.contains("COLUMNS") && leftText.contains("ROWS"), "Đầu trái thanh trạng thái: \(leftText)")
        XCTAssertTrue(rightText.contains("PREVIEW DOWNLOADED AT"), "Đầu phải thanh trạng thái: \(rightText)")
    }
}
