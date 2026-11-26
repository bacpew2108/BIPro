import AppKit
import XCTest

/// Nút Ribbon mà bộ quét chung phân loại "bấm không phản hồi" (Phase I, T116; `evidence/ribbon-noresponse.md`): mỗi nút kiểm
/// đúng hiệu ứng riêng của nó (thêm visual, mở hộp, mở hộp chọn tệp, mở menu, ghi clipboard, đổi trạng thái chọn).
/// Mã ca: UI-RIB-EFF-report, UI-RIB-EFF-arrange, UI-RIB-EFF-table, UI-RIB-EFF-model, UI-RIB-EFF-tmdl.
final class RibbonEffectTests: BIProTestCase {
    private func ribbonButton(_ id: String) -> XCUIElement {
        element(IDs.ribbonPanel).descendants(matching: .any).matching(identifier: IDs.ribbonCommand(id)).firstMatch
    }

    private func tab(_ id: String) {
        let t = require(IDs.ribbonTab(id))
        if !t.isSelected { t.click() }      // bấm lại tab đang chọn sẽ thu gọn Ribbon
    }

    private func press(_ id: String, in tabID: String) {
        tab(tabID)
        let button = ribbonButton(id)
        XCTAssertTrue(button.waitUntil("isEnabled == true", timeout: Timeouts.ui), "\(tabID)/\(id) không bật")
        button.click()
    }

    /// Nút mở sheet (Enter data, Manage relationships): sheet hiện, Esc đóng.
    private func expectSheet(_ id: String, in tabID: String) {
        press(id, in: tabID)
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "\(tabID)/\(id) không mở hộp")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp của \(tabID)/\(id)")
    }

    /// Nút mở hộp chọn tệp của hệ thống (Excel workbook): hộp hiện, Esc huỷ.
    private func expectOpenPanel(_ id: String, in tabID: String) {
        press(id, in: tabID)
        XCTAssertTrue(waitFor(Timeouts.dialog) { self.app.dialogs.firstMatch.exists || self.app.sheets.count > 0 || self.app.windows.count > 1 },
                      "\(tabID)/\(id) không mở hộp chọn tệp")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(waitFor(Timeouts.dialog) { !self.app.dialogs.firstMatch.exists && self.app.sheets.count == 0 && self.app.windows.count == 1 },
                      "Esc không đóng hộp chọn tệp của \(tabID)/\(id)")
    }

    /// Ô chọn dạng menu (Format, Summarization, …): bấm nút menu có nhãn `label` trong vùng Ribbon thì hiện mục `item`, Esc đóng.
    /// (Mã `bipro.ribbon.cmd.<id>` của mục dạng ô chọn rơi vào biểu tượng đầu dòng, không phải nút menu: tìm nút menu theo nhãn.)
    private func expectMenu(_ label: String, in tabID: String, item: String) {
        tab(tabID)
        let menu = element(IDs.ribbonPanel).menuButtons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(menu.waitUntilExists(Timeouts.ui), "Không thấy nút menu \(label) ở \(tabID)")
        menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let entry = app.menuItems[item].firstMatch
        XCTAssertTrue(entry.waitUntilExists(Timeouts.dialog), "\(tabID)/\(label) không mở menu (không thấy mục \(item))")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(entry.waitUntilGone(Timeouts.dialog), "Esc không đóng menu \(tabID)/\(label)")
    }

    private func addBlankPage() {
        let addPage = app.buttons.matching(NSPredicate(format: "label == 'New page' AND NOT (identifier BEGINSWITH 'bipro.')")).firstMatch
        XCTAssertTrue(addPage.waitUntilExists(Timeouts.ui), "Không thấy nút + của thanh trang")
        addPage.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == 0 }, "Trang mới không trống")
    }

    /// UI-RIB-EFF-report: Report view: New visual (Home, Insert) thêm visual; Enter data mở hộp; Excel workbook mở hộp chọn tệp;
    /// Snap to grid đổi trạng thái chọn. (Apply drill down filters to chỉ bật với visual có phân cấp: kiểm ở UI-DRILL-003.)
    func testReportButtons() throws {
        try openNhom6()
        addBlankPage()
        press("newVisual", in: "home")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == 1 }, "Home ▸ New visual không thêm visual")
        press("newVisual", in: "insert")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == 2 }, "Insert ▸ New visual không thêm visual")
        expectSheet("enterData", in: "home")
        expectOpenPanel("excelWorkbook", in: "home")
        tab("view")
        let snap = ribbonButton("snapToGrid")
        XCTAssertTrue(snap.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Snap to grid không bật")
        let before = snap.isSelected
        snap.click()
        XCTAssertTrue(snap.waitUntil("isSelected == \(!before)", timeout: Timeouts.ui), "Bấm Snap to grid mà trạng thái chọn không đổi")
        snap.click()
        XCTAssertTrue(snap.waitUntil("isSelected == \(before)", timeout: Timeouts.ui), "Bấm Snap to grid lần nữa không trả trạng thái cũ")
    }

    /// UI-RIB-EFF-arrange: hai visual mới chồng nhau; chọn visual thêm sau, Format ▸ Send backward ▸ Send backward. Thứ tự lớp không
    /// đọc được qua trợ năng, nên kiểm qua hoàn tác: Send backward là một bước riêng (⌘Z lần đầu trả thứ tự, hai visual vẫn còn).
    func testSendBackward() throws {
        try openNhom6()
        addBlankPage()
        press("newVisual", in: "home")
        press("newVisual", in: "home")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == 2 }, "Không thêm được hai visual")
        let ids = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.visual.'"))
            .allElementsBoundByIndex.map(\.identifier)
        element(ids[1]).coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        press("sendBackward", in: "format")
        let item = app.menuItems["Send backward"].firstMatch      // nút có menu thả: Send backward / Send to back
        XCTAssertTrue(item.waitUntilExists(Timeouts.dialog), "Send backward không mở menu")
        item.click()
        element(IDs.titlebarUndo).click()
        XCTAssertFalse(waitFor(Timeouts.quick) { self.canvasVisualCount() < 2 },
                       "⌘Z sau Send backward gỡ luôn visual: Send backward không ghi bước hoàn tác (không có tác dụng)")
    }

    /// UI-RIB-EFF-table: Table view: Home ▸ Enter data, Excel workbook, Manage relationships; chọn cột ▸ Column tools: Manage
    /// relationships, các ô chọn Format/Summarization/Data category mở menu, Data type chỉ đọc (tooltip), ô Name đổi tên mở hộp xác nhận.
    func testTableButtons() throws {
        try openNhom6()
        require(IDs.rail("table")).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        require(IDs.dataPaneTable("Dim_Trans_Type")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        expectSheet("enterData", in: "home")
        expectOpenPanel("excelWorkbook", in: "home")
        expectSheet("manageRelationships", in: "home")
        require(IDs.dataPaneField(table: "Dim_Trans_Type", column: "trans_type_key")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        expectSheet("manageRelationships", in: "columnTools")
        for (label, item) in [("Format", "General"), ("Summarization", "Sum"), ("Data category", "Uncategorized")] {
            expectMenu(label, in: "columnTools", item: item)
        }
        // Data type chỉ đọc có chủ ý: tooltip chỉ sang Power Query.
        // Tooltip gắn trên ô combo; ô combo không lộ thành phần tử riêng (mã của mục rơi vào biểu tượng đầu dòng): rê chuột từ biểu tượng
        // sang phải vào giữa ô combo (nhãn rộng 58 pt, ô rộng 132 pt).
        let icon = ribbonButton("dataType")
        XCTAssertTrue(icon.waitUntilExists(Timeouts.ui))
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: -0.15, dy: 0.5)).hover()
        _ = waitFor(1) { false }        // macOS cần ~1 s ngoài cửa sổ mới đặt lại tooltip
        let combo = icon.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 150, dy: 0))
        combo.hover()
        combo.withOffset(CGVector(dx: 10, dy: 0)).hover()
        let tip = app.helpTags.firstMatch
        var text = ""
        if tip.waitUntilExists(Timeouts.dialog) {
            _ = waitFor(Timeouts.quick) { text = TooltipText.recognize(tip.screenshot().image); return !text.isEmpty }
        }
        XCTAssertTrue(TooltipText.matches(text, "Change data type in Power Query"),
                      "Ô Data type không có tooltip chỉ sang Power Query")
        tab("columnTools")
        // Mã của mục rơi vào biểu tượng đầu dòng: tìm ô nhập theo tên cột đang chọn.
        let field = element(IDs.ribbonPanel).textFields.matching(NSPredicate(format: "value == 'trans_type_key'")).firstMatch
        XCTAssertTrue(field.waitUntilExists(Timeouts.ui), "Không thấy ô tên cột ở Column tools")
        field.click()
        app.typeKey("a", modifierFlags: .command)
        field.typeText("trans_type_key2")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Đổi tên cột ở Column tools mà không mở hộp xác nhận đổi tên")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog))
    }

    /// UI-RIB-EFF-model: Model view ▸ Home: Enter data, Excel workbook, Manage relationships.
    func testModelButtons() throws {
        try openNhom6()
        require(IDs.rail("model")).click()
        XCTAssertTrue(element(IDs.rail("model")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        expectSheet("enterData", in: "home")
        expectOpenPanel("excelWorkbook", in: "home")
        expectSheet("manageRelationships", in: "home")
    }

    /// UI-RIB-EFF-tmdl: TMDL view ▸ Home ▸ Copy chép vùng chọn của trình soạn vào clipboard.
    func testTmdlCopy() throws {
        try openNhom6()
        require(IDs.rail("tmdl")).click()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.load), "Không thấy trình soạn TMDL")
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        NSPasteboard.general.clearContents()
        press("copy", in: "home")
        XCTAssertTrue(waitFor(Timeouts.ui) { !(NSPasteboard.general.string(forType: .string) ?? "").isEmpty },
                      "TMDL ▸ Copy không chép gì vào clipboard")
    }
}
