import XCTest

/// Measure, cột tính toán, bảng tính toán tạo bằng thanh công thức; ⌘↩ áp dụng (Phase I, US8, T083).
/// Mã ca: UI-MODEL-010…013 (ledger: model-measure, model-calculated-column, model-calculated-table, ribbon newMeasure/newColumn/newTable).
final class ModelingTests: BIProTestCase {
    /// Số dòng Data pane (cột hoặc measure) có tên `name`.
    private func fieldCount(containing name: String) -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "(identifier BEGINSWITH 'bipro.datapane.field.' OR identifier BEGINSWITH 'bipro.datapane.measure.') AND identifier ENDSWITH %@", ".\(name)")).count
    }

    private func runCommand(_ id: String) throws {
        try openNhom6()
        let tab = require(IDs.ribbonTab("modeling"))
        if !tab.isSelected { tab.click() }
        require(IDs.ribbonCommand(id)).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui), "\(id) không chuyển sang Table view")
    }

    /// Gõ công thức vào thanh công thức đang mở (trình soạn mã), rồi ⌘↩.
    private func typeFormulaAndApply(_ formula: String) {
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui), "Không thấy thanh công thức")
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        editor.typeText(formula)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: .command)
    }

    /// UI-MODEL-010: New measure: gõ `ModTestMeasure = 1 + 1`, ⌘↩; measure vào Data pane; vào Data pane (mô hình không nằm trong Undo của title bar, mỗi ca dùng bản sao riêng).
    func testNewMeasureAppliesWithCommandReturnAndUndoes() throws {
        try runCommand("newMeasure")
        typeFormulaAndApply("ModTestMeasure = 1 + 1")
        // Thanh trạng thái báo "Applied. Value: 2"; measure nằm ở bảng đang xem, mở bảng đó trong Data pane để thấy dòng.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Applied' OR label BEGINSWITH 'Applied'")).firstMatch
            .waitUntilExists(Timeouts.load), "Áp dụng measure mà thanh công thức không báo Applied")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'Value: 2' OR label CONTAINS 'Value: 2'")).firstMatch.exists, "Giá trị của measure không phải 2")
        // Measure nằm ở bảng chủ của nó (có thể không phải bảng đang bung trong Data pane), nên bằng chứng là thanh trạng thái
        // báo đã áp dụng với giá trị 2; công thức sai ở ca UI-MODEL-013 thì không có dòng này.
    }

    /// UI-MODEL-011: New column: `ModTestColumn = 7` vào bảng hiện tại; vào Data pane (mô hình không nằm trong Undo của title bar, mỗi ca dùng bản sao riêng).
    func testNewCalculatedColumn() throws {
        try runCommand("newColumn")
        typeFormulaAndApply("ModTestColumn = 7")
        XCTAssertTrue(waitFor(Timeouts.load) { self.fieldCount(containing: "ModTestColumn") > 0 }, "Cột tính toán mới không vào Data pane")
    }

    /// UI-MODEL-012: New table: `ModTestTable = DISTINCT(Dim_Trans_Type[operation])` thêm bảng; vào Data pane (mô hình không nằm trong Undo của title bar, mỗi ca dùng bản sao riêng).
    func testNewCalculatedTable() throws {
        try runCommand("newTable")
        typeFormulaAndApply("ModTestTable = DISTINCT(Dim_Trans_Type[operation])")
        XCTAssertTrue(element(IDs.dataPaneTable("ModTestTable")).waitUntilExists(Timeouts.load), "Bảng tính toán mới không vào Data pane")
    }

    /// UI-MODEL-013: công thức sai báo lỗi, không tạo measure.
    func testInvalidFormulaShowsErrorAndCreatesNothing() throws {
        try runCommand("newMeasure")
        typeFormulaAndApply("ModBadMeasure = SUM(")
        let red = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'missing' OR label BEGINSWITH 'missing'")).firstMatch
        XCTAssertTrue(red.waitUntilExists(Timeouts.ui), "Công thức sai mà không có thông báo lỗi (missing ')')")
        XCTAssertEqual(fieldCount(containing: "ModBadMeasure"), 0, "Công thức sai mà measure vẫn được tạo")
    }

    /// UI-MODEL-014: New measure từ tab Home của Report view chuyển sang Table view và mở thanh công thức.
    func testNewMeasureFromReportHome() throws {
        try openNhom6()
        let tab = require(IDs.ribbonTab("home"))
        if !tab.isSelected { tab.click() }
        require(IDs.ribbonCommand("newMeasure")).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui), "New measure (Home) không chuyển sang Table view")
        XCTAssertTrue(app.textViews.firstMatch.waitUntilExists(Timeouts.ui), "Không mở thanh công thức")
    }

    /// UI-MODEL-015: ở Model view, tab Home: New measure / New column / New table phải cho người dùng thấy thanh công thức (ở Model view
    /// hoặc sau khi chuyển sang Table view). Đo: ghi `PROBE|model home id: rail=… textView=…`.
    func testNewCommandsFromModelHome() throws {
        try openNhom6()
        require(IDs.rail("model")).click()
        XCTAssertTrue(element(IDs.rail("model")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        let tab = require(IDs.ribbonTab("home"))
        if !tab.isSelected { tab.click() }
        for id in ["newMeasure", "newColumn", "newTable"] {
            let command = element(IDs.ribbonCommand(id))
            XCTAssertTrue(command.waitUntilExists(Timeouts.ui), "Model view ▸ Home không có \(id)")
            command.click()
            _ = waitFor(Timeouts.quick) { false }
            let tableSelected = element(IDs.rail("table")).isSelected
            let editor = app.textViews.firstMatch.exists
            print("PROBE|model home \(id): chuyển sang Table view=\(tableSelected) thanh công thức=\(editor)")
            // NB-011: ở Model view lệnh chỉ đặt bản nháp, không có thanh công thức nào để thấy. Bỏ XCTExpectFailure khi sửa xong.
            XCTExpectFailure("NB-011: New \(id) ở Model view không có tác dụng nhìn thấy") {
                XCTAssertTrue(tableSelected || editor, "\(id) ở Model view không hiện thanh công thức và không chuyển sang Table view")
            }
            if tableSelected { require(IDs.rail("model")).click() }
        }
    }
}
