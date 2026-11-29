import XCTest

/// Power Query (Home ▸ Transform data): mở editor, Advanced Editor (Esc/Enter, M sai), Close & Apply, Close (Esc) (Phase I, US8, T088).
/// Mã ca: UI-PQ-001 (Close & Apply), UI-PQ-002 (Esc đóng), UI-PQ-003 (Advanced Editor Esc/Done), UI-PQ-004 (M sai), UI-PQ-005 (⌘Z/⇧⌘Z ở Applied Steps),
/// UI-PQ-006/007 (NB-013: Advanced Editor, Custom Column giữ dấu nháy thẳng), UI-PQ-008 (bước Text/Date/Replace Errors/Split)
/// (ledger: power-query, advanced-editor, close-and-apply, dialogs queryEditor, advancedEditor).
final class PowerQueryTests: BIProTestCase {
    private func openEditor() throws -> XCUIElement {
        let (_, table) = try loadFileSource(kind: "csv", file: "sales_100.csv")
        let tab = require(IDs.ribbonTab("home"))
        if !tab.isSelected { tab.click() }
        let button = element(IDs.ribbonCommand("transformData"))
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút Transform data")
        button.click()
        XCTAssertTrue(app.buttons["Close & Apply"].firstMatch.waitUntilExists(Timeouts.load), "Power Query Editor không mở (không thấy Close & Apply)")
        return table
    }

    /// Nút Advanced Editor của ribbon editor (nhãn xuống dòng: "Advanced\nEditor").
    private var advancedButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Advanced' AND label CONTAINS 'Editor'")).firstMatch
    }

    private var closeAndApply: XCUIElement { app.buttons["Close & Apply"].firstMatch }

    /// UI-PQ-001: Close & Apply đóng editor và áp dụng; bảng vẫn có 100 dòng.
    func testCloseAndApplyKeepsData() throws {
        let table = try openEditor()
        closeAndApply.click()
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.load), "Close & Apply không đóng editor")
        XCTAssertEqual(tableRowCount(table), 100, "Sau Close & Apply số dòng đổi")
    }

    /// UI-PQ-010: Apply ghi thay đổi vào mô hình và vẫn giữ editor mở.
    func testApplyKeepsEditorOpen() throws {
        let table = try openEditor()
        let closeApply = closeAndApply
        let home = app.buttons["Home"].firstMatch
        app.buttons["Transform"].firstMatch.click()
        let reverse = app.buttons["Reverse Rows"].firstMatch
        XCTAssertTrue(reverse.waitUntilExists(Timeouts.ui))
        reverse.click()
        XCTAssertTrue(stepLabel("Reversed Rows").waitUntilExists(Timeouts.load))
        home.click()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(element(IDs.pqPending("later")).waitUntilExists(Timeouts.dialog))
        require(IDs.pqPending("cancel")).click()
        XCTAssertTrue(stepLabel("Reversed Rows").exists)
        menu("More close options", item: "Apply")
        XCTAssertTrue(waitFor(Timeouts.load) { closeApply.exists && closeApply.isEnabled })
        XCTAssertTrue(stepLabel("Reversed Rows").exists, "Apply làm mất bước vừa thêm")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.load), "Close hỏi lại thay đổi sau Apply")
        XCTAssertEqual(tableRowCount(table), 100)
    }

    /// UI-PQ-018: Chưa áp dụng giữ bản nháp và cho áp dụng từ cửa sổ báo cáo.
    func testNotNowKeepsDraftAndAppliesFromReport() throws {
        _ = try openEditor()
        require(IDs.pqTab("transform")).click()
        require(IDs.pqCommand("transform.reverseRows")).click()
        let step = stepLabel("Reversed Rows")
        XCTAssertTrue(step.waitUntilExists(Timeouts.load))
        let transform = element(IDs.ribbonCommand("transformData"))
        let applyDraft = element(IDs.pqPending("apply"))

        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        require(IDs.pqPending("later")).click()
        XCTAssertTrue(applyDraft.waitUntilExists(Timeouts.load))
        XCTAssertTrue(element(IDs.pqPending("discard")).exists)
        transform.click()
        XCTAssertTrue(step.waitUntilExists(Timeouts.load))

        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        require(IDs.pqPending("later")).click()
        XCTAssertTrue(applyDraft.waitUntilExists(Timeouts.load))
        applyDraft.click()
        XCTAssertTrue(applyDraft.waitUntilGone(Timeouts.load))
        transform.click()
        XCTAssertTrue(step.waitUntilExists(Timeouts.load))
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.load))
    }

    /// UI-PQ-002: Esc (nút Close, chưa sửa gì) đóng editor ngay.
    func testEscClosesUnchangedEditor() throws {
        _ = try openEditor()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.dialog), "Esc không đóng Power Query Editor chưa sửa")
    }

    /// UI-PQ-003: Advanced Editor hiện mã M có `let`; Esc huỷ; mở lại, Enter (Done) đóng.
    func testAdvancedEditorEscAndEnter() throws {
        _ = try openEditor()
        let advanced = advancedButton
        XCTAssertTrue(advanced.waitUntilExists(Timeouts.ui), "Không thấy nút Advanced Editor")
        advanced.click()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitUntilExists(Timeouts.dialog), "Advanced Editor không mở")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(done.waitUntilGone(Timeouts.dialog), "Esc không đóng Advanced Editor")
        advanced.click()
        XCTAssertTrue(done.waitUntilExists(Timeouts.dialog))
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: .command)   // Enter trong ô soạn thảo xuống dòng; ⌘↩ không dùng
        done.click()
        XCTAssertTrue(done.waitUntilGone(Timeouts.dialog), "Done không đóng Advanced Editor")
    }

    /// UI-PQ-005: thêm bước Reverse Rows; ⌘Z gỡ bước khỏi Applied Steps, ⇧⌘Z đưa lại.
    func testAppliedStepsUndoRedo() throws {
        _ = try openEditor()
        let step = app.staticTexts.matching(NSPredicate(format: "value == 'Reversed Rows' OR label == 'Reversed Rows'")).firstMatch
        XCTAssertFalse(step.exists, "Chưa làm gì mà đã có bước Reversed Rows")
        let transform = app.buttons["Transform"].firstMatch
        XCTAssertTrue(transform.waitUntilExists(Timeouts.ui), "Không thấy tab Transform của editor")
        transform.click()
        let reverse = app.buttons["Reverse Rows"].firstMatch
        XCTAssertTrue(reverse.waitUntilExists(Timeouts.ui), "Không thấy nút Reverse Rows")
        reverse.click()
        XCTAssertTrue(step.waitUntilExists(Timeouts.load), "Reverse Rows mà Applied Steps không thêm bước")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(step.waitUntilGone(Timeouts.ui), "⌘Z không gỡ bước vừa thêm")
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertTrue(step.waitUntilExists(Timeouts.ui), "⇧⌘Z không đưa bước về")
    }

    /// UI-PQ-006 (NB-013): gõ chuỗi M có dấu nháy kép vào Advanced Editor, chữ giữ nguyên `"` (không đổi thành “ ”).
    /// Esc đóng bỏ nội dung vừa gõ.
    func testAdvancedEditorKeepsStraightQuotes() throws {
        _ = try openEditor()
        XCTAssertTrue(advancedButton.waitUntilExists(Timeouts.ui), "Không thấy nút Advanced Editor")
        advancedButton.click()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitUntilExists(Timeouts.dialog))
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui), "Không thấy ô soạn M")
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        let source = "let a = \"x\" in a"
        editor.typeText(source)
        XCTAssertEqual(editor.value as? String, source, "Advanced Editor đổi dấu nháy khi gõ")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(done.waitUntilGone(Timeouts.dialog), "Esc không đóng Advanced Editor")
    }

    /// UI-PQ-007 (NB-013): ô công thức của Custom Column giữ nguyên dấu nháy kép.
    func testCustomColumnFormulaKeepsStraightQuotes() throws {
        _ = try openEditor()
        let tab = app.buttons["Add Column"].firstMatch
        XCTAssertTrue(tab.waitUntilExists(Timeouts.ui), "Không thấy tab Add Column của editor")
        tab.click()
        let custom = app.buttons["Custom Column"].firstMatch
        XCTAssertTrue(custom.waitUntilExists(Timeouts.ui), "Không thấy nút Custom Column")
        custom.click()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.dialog), "Không thấy ô công thức Custom Column")
        editor.click()
        let formula = "\"a\" & \"b\""
        editor.typeText(formula)
        XCTAssertEqual(editor.value as? String, formula, "Ô công thức Custom Column đổi dấu nháy khi gõ")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(editor.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Custom Column")
    }

    /// UI-PQ-009 (NB-013): thanh công thức mở rộng giữ dấu nháy thẳng trong mã M.
    func testExpandedFormulaBarKeepsStraightQuotes() throws {
        _ = try openEditor()
        app.buttons["Transform"].firstMatch.click()
        let reverse = app.buttons["Reverse Rows"].firstMatch
        XCTAssertTrue(reverse.waitUntilExists(Timeouts.ui))
        reverse.click()
        XCTAssertTrue(stepLabel("Reversed Rows").waitUntilExists(Timeouts.load))
        require(IDs.pqFormulaBarExpand).click()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui))
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        let formula = #"= Table.SelectRows(#"Changed Type", each [Region] = "North")"#
        editor.typeText(formula)
        XCTAssertEqual(editor.value as? String, formula)
    }

    private func stepLabel(_ name: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", name, name)).firstMatch
    }

    /// Chọn một cột ở lưới xem trước bằng cách bấm chữ tiêu đề cột.
    private func selectColumn(_ name: String) {
        let header = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", name, name)).firstMatch
        XCTAssertTrue(header.waitUntilExists(Timeouts.ui), "Không thấy tiêu đề cột \(name)")
        header.click()
    }

    /// Mở menu của Ribbon editor (Format, Split Column, Date) rồi chọn mục. Menu kiểu `borderlessButton` lộ ra là menuButton,
    /// popUpButton hoặc chỉ chữ của nhãn tuỳ phiên bản: thử lần lượt.
    private func menu(_ title: String, item: String) {
        let match = NSPredicate(format: "label == %@ OR title == %@ OR value == %@", title, title, title)
        let candidates = [app.menuButtons.matching(match).firstMatch, app.popUpButtons.matching(match).firstMatch,
                          app.staticTexts.matching(match).firstMatch]
        XCTAssertTrue(waitFor(Timeouts.ui) { candidates.contains { $0.exists } }, "Không thấy menu \(title)")
        guard let button = candidates.first(where: { $0.exists }) else { return }
        let entry = app.menuItems[item].firstMatch
        // Trong ribbon cuộn, tâm phần tử AX đôi khi rơi vào khoảng trống giữa biểu tượng và nhãn.
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        if !entry.waitUntilExists(Timeouts.quick) {
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5)).click()
        }
        XCTAssertTrue(entry.waitUntilExists(Timeouts.ui), "Menu \(title) không có mục \(item) (menu tắt hoặc bấm trượt)")
        entry.click()
    }

    /// UI-PQ-011: Choose Columns, Move và Duplicate Column tạo bước và cập nhật lưới.
    func testChooseMoveAndDuplicateColumns() throws {
        _ = try openEditor()
        let choose = app.buttons["Choose Columns"].firstMatch
        XCTAssertTrue(choose.waitUntilExists(Timeouts.ui))
        choose.click()
        let product = app.checkBoxes["Product"].firstMatch
        XCTAssertTrue(product.waitUntilExists(Timeouts.dialog))
        product.click()
        app.buttons["OK"].firstMatch.click()
        XCTAssertTrue(stepLabel("Removed Other Columns").waitUntilExists(Timeouts.load))

        app.buttons["Transform"].firstMatch.click()
        selectColumn("Region")
        menu("Move", item: "To Beginning")
        XCTAssertTrue(stepLabel("Reordered Columns").waitUntilExists(Timeouts.load))

        app.buttons["Add Column"].firstMatch.click()
        selectColumn("Region")
        let duplicate = app.buttons["Duplicate Column"].firstMatch
        XCTAssertTrue(duplicate.waitUntilExists(Timeouts.ui))
        duplicate.click()
        XCTAssertTrue(stepLabel("Duplicated Column").waitUntilExists(Timeouts.load))
        XCTAssertTrue(app.staticTexts["Region - Copy"].firstMatch.waitUntilExists(Timeouts.ui))
    }

    /// UI-PQ-012: chọn một cột, chọn Values Column và phép tổng hợp rồi kiểm công thức M.
    func testPivotColumnChoosesValuesAndAggregation() throws {
        _ = try openEditor()
        require(IDs.pqTab("transform")).click()
        selectColumn("Region")
        let pivot = require(IDs.pqCommand("transform.pivot"))
        XCTAssertTrue(pivot.isEnabled)
        let values = element(IDs.pqPivotValues)
        let window = app.windows.firstMatch
        // Đích cuộn có thể báo vùng chạm khác vùng vẽ. Bấm theo khung cửa sổ
        // để XCUITest giữ đúng vị trí trên Ribbon khi chọn cột.
        let frame = pivot.frame
        let origin = window.frame.origin
        window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - origin.x - 12, dy: frame.midY - origin.y))
            .click()
        XCTAssertTrue(values.waitUntilExists(Timeouts.dialog), "Pivot Column không mở bộ chọn cột giá trị")
        guard values.exists else { return }
        values.click()
        let qty = app.menuItems["Qty"].firstMatch
        XCTAssertTrue(qty.waitUntilExists(Timeouts.dialog))
        qty.click()
        let aggregation = element(IDs.pqPivotAggregation)
        XCTAssertTrue(aggregation.waitUntilExists(Timeouts.dialog))
        guard aggregation.exists else { return }
        aggregation.click()
        let maximum = app.menuItems["Maximum"].firstMatch
        XCTAssertTrue(maximum.waitUntilExists(Timeouts.dialog))
        maximum.click()
        app.buttons["OK"].firstMatch.click()

        XCTAssertTrue(stepLabel("Pivoted Column").waitUntilExists(Timeouts.load))
        let formula = app.textFields.matching(NSPredicate(format: "value CONTAINS %@ AND value CONTAINS %@",
                                                           "\"Region\", \"Qty\"", "List.Max")).firstMatch
        XCTAssertTrue(formula.waitUntilExists(Timeouts.ui))
    }

    /// UI-PQ-013: các mục Unpivot sinh đúng lời gọi M và có thể hoàn tác.
    func testUnpivotColumnsIncludesFutureColumns() throws {
        try checkUnpivot(column: "Qty", item: "Unpivot Columns", step: "Unpivoted Columns", function: "Table.UnpivotOtherColumns(",
                         expectedColumns: 9, expectedRows: 100)
    }

    func testUnpivotOtherColumnsKeepsSelectedColumn() throws {
        try checkUnpivot(column: "Region", item: "Unpivot Other Columns", step: "Unpivoted Other Columns", function: "Table.UnpivotOtherColumns(",
                         expectedColumns: 3, expectedRows: 700)
    }

    func testUnpivotOnlySelectedColumnsLocksColumnList() throws {
        try checkUnpivot(column: "Qty", item: "Unpivot Only Selected Columns", step: "Unpivoted Columns", function: "Table.Unpivot(",
                         expectedColumns: 9, expectedRows: 100)
    }

    private func checkUnpivot(column: String, item: String, step: String, function: String,
                              expectedColumns: Int, expectedRows: Int) throws {
        _ = try openEditor()
        require(IDs.pqTab("transform")).click()
        selectColumn(column)
        menu("Unpivot Columns", item: item)
        let appliedStep = stepLabel(step)
        XCTAssertTrue(appliedStep.waitUntilExists(Timeouts.load))
        let formula = app.textFields.matching(NSPredicate(format: "value CONTAINS %@", function)).firstMatch
        XCTAssertTrue(formula.waitUntilExists(Timeouts.ui))
        let status = app.staticTexts[IDs.pqStatusLeft].firstMatch
        XCTAssertTrue(waitFor(Timeouts.load) {
            status.exists && (status.value as? String ?? status.label) == "\(expectedColumns) COLUMNS, \(expectedRows) ROWS"
        })
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(appliedStep.waitUntilGone(Timeouts.ui))
    }

    /// UI-PQ-014: nhập phạm vi dòng bắt đầu tại dòng thứ ba, sinh offset 2 trong mã M.
    func testKeepRangeOfRowsConvertsOneBasedPosition() throws {
        _ = try openEditor()
        menu("Keep Rows", item: "Keep Range of Rows…")
        enterParameter("First row", "3")
        enterParameter("Number of rows", "2")
        app.buttons["OK"].firstMatch.click()
        checkRowStep("Kept Range of Rows", expression: "Table.Range", arguments: ",2,2)", rows: 2)
    }

    /// UI-PQ-015: giữ các dòng lẻ bằng cách xoá xen kẽ từ dòng thứ hai.
    func testRemoveAlternateRowsUsesRepeatingPattern() throws {
        _ = try openEditor()
        menu("Remove Rows", item: "Remove Alternate Rows…")
        enterParameter("First row to remove", "2")
        XCTAssertTrue(app.textFields["Number of rows to remove"].firstMatch.exists)
        XCTAssertTrue(app.textFields["Number of rows to keep"].firstMatch.exists)
        app.buttons["OK"].firstMatch.click()
        checkRowStep("Removed Alternate Rows", expression: "Table.AlternateRows", arguments: ",1,1,1)", rows: 50)
    }

    private func enterParameter(_ title: String, _ value: String) {
        let field = app.textFields[title].firstMatch
        XCTAssertTrue(field.waitUntilExists(Timeouts.dialog))
        field.click()
        app.typeKey("a", modifierFlags: .command)
        field.typeText(value)
    }

    private func checkRowStep(_ name: String, expression: String, arguments: String, rows: Int) {
        XCTAssertTrue(stepLabel(name).waitUntilExists(Timeouts.load))
        let formula = app.textFields.matching(NSPredicate(format: "value CONTAINS %@ AND value CONTAINS %@", expression, arguments)).firstMatch
        XCTAssertTrue(formula.waitUntilExists(Timeouts.ui))
        let status = app.staticTexts[IDs.pqStatusLeft].firstMatch
        XCTAssertTrue(waitFor(Timeouts.ui) {
            status.exists && (status.value as? String ?? status.label) == "8 COLUMNS, \(rows) ROWS"
        })
    }

    /// UI-PQ-016: tách theo vị trí tạo ba cột và giữ nguyên số dòng.
    func testSplitByPositionsCreatesThreeColumns() throws {
        _ = try openEditor()
        require(IDs.pqTab("transform")).click()
        selectColumn("Region")
        menu("Split Column", item: "By Positions…")
        enterParameter("Positions", "0,2,4")
        app.buttons["OK"].firstMatch.click()
        checkSplitPreview(step: "Split Column by Positions", column: "Region.3", columns: 10)
    }

    /// UI-PQ-017: tách văn bản tiếng Việt tại chỗ chuyển từ chữ hoa sang chữ thường.
    func testSplitByCharacterTransitionUpdatesPreview() throws {
        _ = try openEditor()
        require(IDs.pqTab("transform")).click()
        selectColumn("Product")
        menu("Split Column", item: "By Uppercase to Lowercase")
        checkSplitPreview(step: "Split Column by Uppercase to Lowercase", column: "Product.2", columns: 9)
    }

    private func checkSplitPreview(step: String, column: String, columns: Int) {
        XCTAssertTrue(stepLabel(step).waitUntilExists(Timeouts.load))
        XCTAssertTrue(app.staticTexts[column].firstMatch.waitUntilExists(Timeouts.ui))
        let status = app.staticTexts[IDs.pqStatusLeft].firstMatch
        XCTAssertTrue(waitFor(Timeouts.load) {
            status.exists && (status.value as? String ?? status.label) == "\(columns) COLUMNS, 100 ROWS"
        })
    }

    /// UI-PQ-008: bước Text (UPPERCASE), Date (Year), Replace Errors và Split Column vào Applied Steps; hộp tham số nhận Enter (OK).
    func testTextDateReplaceErrorsSplitSteps() throws {
        _ = try openEditor()
        let transform = app.buttons["Transform"].firstMatch
        XCTAssertTrue(transform.waitUntilExists(Timeouts.ui), "Không thấy tab Transform của editor")
        transform.click()

        selectColumn("Product")
        menu("Format", item: "UPPERCASE")
        XCTAssertTrue(stepLabel("Uppercased Text").waitUntilExists(Timeouts.load), "UPPERCASE không thêm bước Uppercased Text")

        selectColumn("OrderDate")
        menu("Date", item: "Year")
        XCTAssertTrue(stepLabel("Extracted Year").waitUntilExists(Timeouts.load), "Date ▸ Year không thêm bước Extracted Year")

        selectColumn("Qty")
        menu("Replace Values", item: "Replace Errors…")   // Phase J: như Power BI, Replace Errors nằm trong menu Replace Values
        XCTAssertTrue(app.buttons["OK"].firstMatch.waitUntilExists(Timeouts.dialog), "Replace Errors không mở hộp tham số")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(stepLabel("Replaced Errors").waitUntilExists(Timeouts.load), "Replace Errors không thêm bước Replaced Errors")

        selectColumn("Region")
        menu("Split Column", item: "By Delimiter…")
        XCTAssertTrue(app.buttons["OK"].firstMatch.waitUntilExists(Timeouts.dialog), "Split Column không mở hộp tham số")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(stepLabel("Split Column by Delimiter").waitUntilExists(Timeouts.load), "Split không thêm bước Split Column by Delimiter")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value == 'Region.2' OR label == 'Region.2'")).firstMatch.waitUntilExists(Timeouts.ui),
                      "Tách Region theo dấu cách mà không có cột Region.2")
    }

    /// UI-PQ-004: M sai: Done báo lỗi và giữ hộp mở; Esc đóng.
    func testAdvancedEditorRejectsInvalidM() throws {
        _ = try openEditor()
        XCTAssertTrue(advancedButton.waitUntilExists(Timeouts.ui), "Không thấy nút Advanced Editor")
        advancedButton.click()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitUntilExists(Timeouts.dialog))
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui), "Không thấy ô soạn M")
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        editor.typeText("let Source = in")
        done.click()
        XCTAssertTrue(done.exists, "M sai mà Advanced Editor vẫn đóng")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(done.waitUntilGone(Timeouts.dialog))
    }

    /// UI-K1-001 (K1R-B03): ⌘Z / ⇧⌘Z vẫn chạy khi đóng khung Query Settings và không cướp undo của ô nhập thanh công thức.
    func testUndoRedoWorksWithQuerySettingsClosedAndPreservesTextInputUndo() throws {
        _ = try openEditor()
        require(IDs.pqTab("transform")).click()
        require(IDs.pqCommand("transform.reverseRows")).click()
        let step = stepLabel("Reversed Rows")
        XCTAssertTrue(step.waitUntilExists(Timeouts.load), "Reverse Rows không thêm bước")

        // Đóng khung Query Settings rồi kiểm ⌘Z và ⇧⌘Z
        require(IDs.pqSettingsClose).click()
        XCTAssertTrue(step.waitUntilGone(Timeouts.ui), "Khung Query Settings không đóng")

        app.typeKey("z", modifierFlags: .command)
        require(IDs.pqTab("view")).click()
        require(IDs.pqCommand("view.querySettings")).click()
        XCTAssertFalse(step.waitUntilExists(Timeouts.quick), "⌘Z khi đóng Query Settings không gỡ bước Reversed Rows")

        require(IDs.pqSettingsClose).click()
        app.typeKey("z", modifierFlags: [.command, .shift])
        require(IDs.pqCommand("view.querySettings")).click()
        XCTAssertTrue(step.waitUntilExists(Timeouts.ui), "⇧⌘Z khi đóng Query Settings không khôi phục bước Reversed Rows")

        // Khi ô nhập công thức có tiêu điểm, ⌘Z hoàn tác chữ đang gõ, không xoá bước Reversed Rows
        let formulaField = app.textFields.matching(NSPredicate(format: "value CONTAINS 'Table.ReverseRows'")).firstMatch
        XCTAssertTrue(formulaField.waitUntilExists(Timeouts.ui), "Không thấy ô công thức bước Reversed Rows")
        formulaField.click()
        formulaField.typeText(" ")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(step.exists, "⌘Z trong ô nhập đã cướp hoàn tác và xoá bước của Applied Steps")
    }

    /// UI-K1-002 (K2-B05): chọn cột bằng bấm/⌘/⇧, chép TSV bằng ⌘C và xoá cột bằng phím Delete.
    func testColumnMultiSelectShiftDeleteAndCopyTSV() throws {
        _ = try openEditor()
        selectColumn("Region")

        // ⇧+bấm chọn dải cột rồi ⌘C chép TSV
        let qtyHeader = app.staticTexts.matching(NSPredicate(format: "value == 'Qty' OR label == 'Qty'")).firstMatch
        XCTAssertTrue(qtyHeader.waitUntilExists(Timeouts.ui))
        XCUIElement.perform(withKeyModifiers: .shift) {
            qtyHeader.click()
        }
        app.typeKey("c", modifierFlags: .command)
        let copied = NSPasteboard.general.string(forType: .string) ?? ""
        XCTAssertTrue(copied.contains("Region") && copied.contains("\t") && copied.contains("\r\n"),
                      "⌘C không chép đúng định dạng TSV có tiêu đề và CRLF: \(copied.prefix(120))")

        // Chọn một cột rồi bấm Delete -> sinh bước Removed Columns, ⌘Z hoàn tác được
        selectColumn("Product")
        app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        let removedStep = stepLabel("Removed Columns")
        XCTAssertTrue(removedStep.waitUntilExists(Timeouts.load), "Phím Delete không tạo bước Removed Columns")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(removedStep.waitUntilGone(Timeouts.ui), "⌘Z không hoàn tác bước Removed Columns")
    }

    /// UI-K1-004 (G-4): Delete chỉ xoá cột vừa bấm tiêu đề. Chưa bấm tiêu đề, bấm ô dữ liệu, bấm bước ở Applied Steps hay
    /// hoàn tác thì Delete không xoá cột.
    func testDeleteOnlyRemovesAColumnJustClickedOnItsHeader() throws {
        _ = try openEditor()
        let removedStep = stepLabel("Removed Columns")
        func pressDelete() { app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: []) }
        func expectNothingRemoved(_ context: String) {
            pressDelete()
            XCTAssertFalse(removedStep.waitUntilExists(Timeouts.quick), "\(context): Delete vẫn xoá cột")
        }
        XCTAssertTrue(stepLabel("Changed Type").waitUntilExists(Timeouts.load), "Không thấy bước Changed Type")
        expectNothingRemoved("Chưa bấm tiêu đề cột")

        selectColumn("Product")
        let cell = stepLabel("Đồng hồ")
        XCTAssertTrue(cell.waitUntilExists(Timeouts.ui), "Không thấy ô dữ liệu Đồng hồ")
        cell.click()
        expectNothingRemoved("Sau khi bấm ô dữ liệu")

        selectColumn("Product")
        stepLabel("Changed Type").click()
        expectNothingRemoved("Sau khi bấm bước ở Applied Steps")

        selectColumn("Product")
        pressDelete()
        XCTAssertTrue(removedStep.waitUntilExists(Timeouts.load), "Bấm tiêu đề cột rồi Delete không xoá cột")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(removedStep.waitUntilGone(Timeouts.ui), "⌘Z không hoàn tác bước Removed Columns")
        expectNothingRemoved("Sau khi hoàn tác")
    }

    /// UI-K1-005 (G-8): menu Edit ▸ Undo và Paste Visual bấm khi Power Query Editor đang mở không đổi báo cáo phía sau;
    /// đóng editor thì Paste Visual dán như thường. (⌘V trong editor không tới các lệnh này nên không kiểm được lỗi.)
    func testReportMenuCommandsDoNotRunBehindTheEditor() throws {
        try openNhom6()
        guard let card = visual(labelPrefix: "Card: Tổng khách hàng", timeout: Timeouts.ui) else { return XCTFail("Không thấy thẻ") }
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        let tab = require(IDs.ribbonTab("home"))
        if !tab.isSelected { tab.click() }
        let before = canvasVisualCount()
        element(IDs.ribbonCommand("cut")).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before - 1 }, "Cut không gỡ thẻ khỏi trang")
        func editMenu(_ title: String) {
            app.menuBars.menuBarItems["Edit"].click()
            let item = app.menuBars.menus.menuItems[title].firstMatch
            XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Menu Edit không có \(title)")
            XCTAssertTrue(item.isEnabled, "Mục \(title) bị tắt nên ca này không kiểm được gì")
            item.click()
        }

        element(IDs.ribbonCommand("transformData")).click()
        XCTAssertTrue(closeAndApply.waitUntilExists(Timeouts.load), "Power Query Editor không mở")
        editMenu("Undo")
        editMenu("Paste Visual")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.load), "Esc không đóng editor")
        XCTAssertFalse(waitFor(Timeouts.quick) { self.canvasVisualCount() != before - 1 },
                       "Menu trong editor đã đổi báo cáo (\(before - 1) → \(canvasVisualCount()) visual)")

        editMenu("Paste Visual")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before }, "Đóng editor rồi mà Paste Visual không dán lại thẻ")
    }

    /// UI-K1-006 (V-1, V-2, V-11): lọc từ danh sách ở bước giữa chèn bước mà không hỏi; lọc tiếp sửa chính bước đó; Replace Values
    /// ở bước giữa hỏi Insert Step trước khi mở hộp.
    func testValueFilterEditsItsStepAndOnlyReplaceValuesAsks() throws {
        _ = try openEditor()
        require(IDs.pqTab("transform")).click()
        require(IDs.pqCommand("transform.reverseRows")).click()
        XCTAssertTrue(stepLabel("Reversed Rows").waitUntilExists(Timeouts.load), "Reverse Rows không thêm bước")
        stepLabel("Changed Type").click()
        let insert = element(IDs.pqInsertStep("insert"))

        func uncheck(_ value: String) {
            require(IDs.pqColumnFilterButton("Region")).click()
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", value)).firstMatch
            XCTAssertTrue(row.waitUntilExists(Timeouts.ui), "Hộp lọc không có giá trị \(value)")
            row.click()
            let ok = require(IDs.pqColumnFilter("ok"))
            ok.click()
            XCTAssertTrue(ok.waitUntilGone(Timeouts.ui), "OK không đóng hộp lọc")
        }

        uncheck("North")
        XCTAssertTrue(stepLabel("Filtered Rows").waitUntilExists(Timeouts.load), "Lọc ở bước giữa không chèn Filtered Rows")
        XCTAssertFalse(insert.waitUntilExists(Timeouts.quick), "Lọc từ danh sách ở bước giữa vẫn hỏi Insert Step")
        uncheck("West")
        XCTAssertFalse(stepLabel("Filtered Rows1").waitUntilExists(Timeouts.quick), "Lọc tiếp thêm bước mới thay vì sửa bước lọc")
        let merged = "[Region] <> \"North\" and [Region] <> \"West\""
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value CONTAINS %@", merged)).firstMatch.waitUntilExists(Timeouts.ui),
                      "Thanh công thức không có điều kiện gộp \(merged)")

        require(IDs.pqTab("home")).click()
        selectColumn("Region")
        require(IDs.pqCommand("home.replaceValues")).click()
        XCTAssertTrue(insert.waitUntilExists(Timeouts.ui), "Replace Values ở bước giữa không hỏi Insert Step")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "value == 'Find:' OR label == 'Find:'")).firstMatch.exists,
                       "Hộp Replace Values mở trước khi hỏi")
        insert.click()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value == 'Find:' OR label == 'Find:'")).firstMatch.waitUntilExists(Timeouts.ui),
                      "Đồng ý Insert Step mà hộp Replace Values không mở")
    }

    /// UI-K1-007 (V-12 và bước lọc đã lưu): đang sửa công thức thì lệnh Ribbon mờ; mở hộp lọc trên bước lọc đã lưu thì hỏi trước
    /// khi đọc lại nguồn.
    func testFormulaEditingBlocksTheRibbonAndSavedFilterStepsAskBeforeReadingTheSource() throws {
        _ = try openEditor()
        require(IDs.pqTab("transform")).click()
        let reverse = require(IDs.pqCommand("transform.reverseRows"))
        reverse.click()
        XCTAssertTrue(stepLabel("Reversed Rows").waitUntilExists(Timeouts.load), "Reverse Rows không thêm bước")
        let formula = app.textFields.matching(NSPredicate(format: "value CONTAINS 'Table.ReverseRows'")).firstMatch
        XCTAssertTrue(formula.waitUntilExists(Timeouts.ui), "Không thấy ô công thức")
        formula.click()
        formula.typeText(" ")
        XCTAssertTrue(reverse.waitUntil("isEnabled == false", timeout: Timeouts.ui), "Đang sửa công thức mà Reverse Rows vẫn bấm được")
        app.buttons["Discard formula changes"].firstMatch.click()
        XCTAssertTrue(reverse.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Huỷ sửa mà Reverse Rows vẫn mờ")

        require(IDs.pqColumnFilterButton("Region")).click()
        let north = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'North'")).firstMatch
        XCTAssertTrue(north.waitUntilExists(Timeouts.ui), "Hộp lọc không có giá trị North")
        north.click()
        require(IDs.pqColumnFilter("ok")).click()
        XCTAssertTrue(stepLabel("Filtered Rows").waitUntilExists(Timeouts.load), "Lọc không thêm Filtered Rows")
        require(IDs.pqTab("home")).click()
        closeAndApply.click()
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.load), "Close & Apply không đóng editor")

        element(IDs.ribbonCommand("transformData")).click()
        XCTAssertTrue(closeAndApply.waitUntilExists(Timeouts.load), "Không mở lại được editor")
        require(IDs.pqColumnFilterButton("Region")).click()
        let read = element(IDs.pqSavedFilter("read"))
        XCTAssertTrue(read.waitUntilExists(Timeouts.ui), "Bước lọc đã lưu mà không hỏi trước khi đọc lại nguồn")
        read.click()
        XCTAssertTrue(element(IDs.pqColumnFilter("ok")).waitUntilExists(Timeouts.load), "Đọc lại nguồn mà hộp lọc không mở")
        XCTAssertTrue(north.waitUntilExists(Timeouts.ui), "Danh sách đọc từ nguồn không có giá trị đã bỏ")
        require(IDs.pqColumnFilter("cancel")).click()
    }

    /// UI-K1-008 (V-7): menu con Year của cột ngày chạy ngay; In the Next… mở Filter Rows với ô số.
    func testDateFilterMenuRunsPeriodsAndOpensTheNextDialog() throws {
        _ = try openEditor()
        func openDateFilters() {
            require(IDs.pqColumnFilterButton("OrderDate")).click()
            require(IDs.pqColumnFilter("typeFilters")).click()
        }
        func formula(contains text: String) -> Bool {
            app.textFields.matching(NSPredicate(format: "value CONTAINS %@", text)).firstMatch.waitUntilExists(Timeouts.load)
        }

        openDateFilters()
        let year = app.menuItems["Year"].firstMatch
        XCTAssertTrue(year.waitUntilExists(Timeouts.ui), "Date Filters không có menu con Year")
        year.hover()
        let thisYear = app.menuItems["This Year"].firstMatch
        XCTAssertTrue(thisYear.waitUntilExists(Timeouts.ui), "Menu con Year không có This Year")
        thisYear.click()
        XCTAssertTrue(formula(contains: "Date.IsInCurrentYear([OrderDate])"), "This Year không ghi đúng công thức")

        openDateFilters()
        let next = app.menuItems["In the Next…"].firstMatch
        XCTAssertTrue(next.waitUntilExists(Timeouts.ui), "Date Filters không có In the Next…")
        next.click()
        let count = require(IDs.pqFilterRows("value.0"))
        count.click()
        count.typeText("3")
        require(IDs.pqFilterRows("ok")).click()
        XCTAssertTrue(formula(contains: "Date.IsInNextNDays([OrderDate], 3)"), "In the Next… không ghi đúng công thức")
    }

    /// UI-K1-003 (K2-B07): View ▸ Go to Column mở hộp tìm cột, đảo A-Z và chọn cột.
    func testGoToColumnSearchesAndSelectsColumn() throws {
        _ = try openEditor()
        require(IDs.pqTab("view")).click()
        let goToButton = require(IDs.pqCommand("view.goToColumn"))
        XCTAssertTrue(goToButton.isEnabled, "Nút View ▸ Go to Column phải bật")
        goToButton.click()

        let search = element(IDs.pqGoToColumn("search"))
        XCTAssertTrue(search.waitUntilExists(Timeouts.dialog), "Hộp Go to Column không mở")
        search.click()
        search.typeText("qty")
        require(IDs.pqGoToColumn("sort")).click()
        require(IDs.pqGoToColumn("ok")).click()
        XCTAssertTrue(search.waitUntilGone(Timeouts.dialog), "OK không đóng hộp Go to Column")
    }
}
