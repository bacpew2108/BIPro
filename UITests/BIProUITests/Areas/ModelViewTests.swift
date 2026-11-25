import XCTest

/// Model view và hộp Manage relationships (Phase I, US8, T082). Mã ca: UI-MODEL-001…003
/// (ledger: model-view, model-relationships, model-manage-relationships, dialog manageRelationships).
final class ModelViewTests: BIProTestCase {
    private func relationshipRows() -> [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.model.relationship.'")).allElementsBoundByIndex
    }

    private func openManageRelationships() {
        let tab = require(IDs.ribbonTab("modeling"))
        if !tab.isSelected { tab.click() }
        let button = app.buttons["Manage relationships"].firstMatch
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút Manage relationships")
        button.click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "Hộp Manage relationships không mở")
    }

    /// UI-MODEL-001: Model view hiện thẻ của các bảng (Dim_Trans_Type, Fact_Transaction).
    func testModelViewShowsTableCards() throws {
        try openNhom6()
        require(IDs.rail("model")).click()
        XCTAssertTrue(element(IDs.rail("model")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        _ = require(IDs.modelTable("Fact_Transaction"), timeout: Timeouts.load)
        XCTAssertTrue(element(IDs.modelTable("Dim_Trans_Type")).waitUntilExists(Timeouts.ui), "Model view không có thẻ Dim_Trans_Type")
    }

    /// UI-MODEL-002: Manage relationships liệt kê quan hệ; chọn một dòng bật nút Delete; Delete bớt một quan hệ; Undo đưa lại.
    func testManageRelationshipsDeleteAndUndo() throws {
        try openNhom6()
        openManageRelationships()
        XCTAssertTrue(waitFor(Timeouts.ui) { !self.relationshipRows().isEmpty }, "Hộp không liệt kê quan hệ nào")
        let count = relationshipRows().count
        relationshipRows()[0].click()
        let delete = app.sheets.firstMatch.buttons["Delete"].firstMatch
        XCTAssertTrue(delete.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Chọn quan hệ mà nút Delete không bật")
        delete.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.relationshipRows().count == count - 1 }, "Delete không bớt quan hệ (\(count) → \(self.relationshipRows().count))")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Manage relationships")
        element(IDs.titlebarUndo).click()
        openManageRelationships()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.relationshipRows().count == count }, "Undo không đưa quan hệ đã xoá về (\(self.relationshipRows().count) ≠ \(count))")
    }

    /// UI-MODEL-003: "Edit in diagram" chuyển sang Model view với quan hệ được chọn (bảng thuộc tính hiện).
    func testEditInDiagramOpensRelationshipPanel() throws {
        try openNhom6()
        openManageRelationships()
        XCTAssertTrue(waitFor(Timeouts.ui) { !self.relationshipRows().isEmpty })
        relationshipRows()[0].click()
        let edit = app.sheets.firstMatch.buttons["Edit in diagram"].firstMatch
        XCTAssertTrue(edit.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Edit in diagram vẫn tắt")
        edit.click()
        XCTAssertTrue(element(IDs.rail("model")).waitUntil("isSelected == true", timeout: Timeouts.ui), "Không chuyển sang Model view")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value == 'Relationship properties' OR label == 'Relationship properties'")).firstMatch
            .waitUntilExists(Timeouts.ui), "Bảng thuộc tính quan hệ không hiện")
    }
}
