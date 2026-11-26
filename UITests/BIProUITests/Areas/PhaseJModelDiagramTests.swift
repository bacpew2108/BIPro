import XCTest

/// Phase J, US5 (`specs/018-j-chinh-giao-dien`): sơ đồ Model kiểu dbdiagram — thẻ có dòng cột kèm kiểu dữ liệu, đường nối rê
/// chuột hiện nhãn `1` / `0..*`, bấm mở bảng thuộc tính quan hệ.
/// Mã ca (ledger: model-diagram): UI-J-030 (thẻ), UI-J-031 (đường nối), UI-J-032 (chế độ tối), UI-J-033 (kéo thẻ, kéo cột),
/// UI-J-034 (cuộn trong thẻ thì đường nối bám theo dòng).
final class PhaseJModelDiagramTests: BIProTestCase {
    private func openModelView(_ options: LaunchOptions = LaunchOptions()) throws {
        try openNhom6(options)
        require(IDs.rail("model")).click()
        XCTAssertTrue(element(IDs.rail("model")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        _ = require(IDs.modelTable("Fact_Transaction"), timeout: Timeouts.load)
    }

    private var lines: XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.model.line.'"))
    }

    private func text(_ value: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", value, value)).firstMatch
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }

    /// UI-J-030: mỗi cột của bảng là một dòng trong thẻ, có chữ kiểu dữ liệu TMDL.
    func testTableCardsListColumnsWithTypes() throws {
        try openModelView()
        let rows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.model.card.Dim_Trans_Type.row.'"))
        XCTAssertTrue(waitFor(Timeouts.ui) { rows.count >= 2 }, "Thẻ Dim_Trans_Type không có dòng cột (\(rows.count))")
        XCTAssertTrue(text("int64").waitUntilExists(Timeouts.ui), "Không thấy kiểu dữ liệu int64")
        XCTAssertTrue(text("string").exists, "Không thấy kiểu dữ liệu string")
        XCTAssertGreaterThan(lines.count, 0, "Sơ đồ không có đường nối nào")
        attach("model-diagram-light")
    }

    /// UI-J-031: rê chuột lên điểm giữa một đường nối thì hiện nhãn `1` và `0..*`; bấm mở bảng thuộc tính quan hệ.
    func testHoverAndSelectRelationshipLine() throws {
        try openModelView()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.lines.count > 0 })
        let window = app.windows.firstMatch.frame
        var hovered: XCUIElement?
        for line in lines.allElementsBoundByIndex.prefix(8) where window.contains(line.frame) {
            line.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).hover()
            if text("0..*").waitUntilExists(Timeouts.quick) { hovered = line; break }
        }
        let line = try XCTUnwrap(hovered, "Rê chuột lên đường nối mà không hiện nhãn 0..*")
        XCTAssertTrue(text("1").exists, "Không hiện nhãn 1")
        attach("model-diagram-hover")
        line.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(text("Relationship properties").waitUntilExists(Timeouts.ui), "Bấm đường nối mà không mở bảng thuộc tính")
    }

    /// UI-J-033: kéo đầu thẻ dời thẻ (một bước hoàn tác); kéo cột thả lên cột bảng khác tới được bước đề xuất quan hệ.
    func testDragCardAndDragColumn() throws {
        try openModelView()
        let title = require(IDs.modelTable("Dim_CRM_Issue"))
        let before = title.frame
        let start = title.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).withOffset(CGVector(dx: 120, dy: 0))
        start.click(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: 60, dy: 40)))
        XCTAssertTrue(waitFor(Timeouts.ui) { abs(title.frame.minX - before.minX - 60) < 12 && abs(title.frame.minY - before.minY - 40) < 12 },
                      "Kéo đầu thẻ mà thẻ không dời đúng: \(before) → \(title.frame)")
        require(IDs.titlebarUndo).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { abs(title.frame.minX - before.minX) < 3 }, "Hoàn tác không trả thẻ về chỗ cũ")

        let from = require(IDs.modelCardRow(table: "Dim_CRM_Issue", column: "product"))
        let to = require(IDs.modelCardRow(table: "Dim_CRM_Channel_Response", column: "submitted_via"))
        from.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.6, thenDragTo: to.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        // Hai cột đều trùng giá trị: BI Pro từ chối quan hệ nhiều-nhiều và nêu lý do ở dải thông báo dưới sơ đồ.
        let refusal = app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'many-to-many' OR label CONTAINS 'many-to-many'")).firstMatch
        XCTAssertTrue(refusal.waitUntilExists(Timeouts.ui), "Kéo cột thả lên cột khác mà không có thông báo")
    }

    /// UI-J-034: thẻ nhiều dòng cuộn được; đầu đường nối đi theo dòng cột nên điểm giữa đường đổi chỗ.
    func testLinesFollowCardScroll() throws {
        try openModelView()
        let connected = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.model.line.Fact_CRM_Complaint.'"))
        XCTAssertTrue(waitFor(Timeouts.ui) { connected.count > 0 }, "Không thấy đường nối của Fact_CRM_Complaint")
        let before = connected.allElementsBoundByIndex.map(\.frame.midY)
        let row = require(IDs.modelCardRow(table: "Fact_CRM_Complaint", column: "received_date_key"))
        let rowBefore = row.frame.midY
        row.scroll(byDeltaX: 0, deltaY: -150)
        XCTAssertTrue(waitFor(Timeouts.ui) { abs(row.frame.midY - rowBefore) > 40 }, "Thẻ không cuộn: \(rowBefore) → \(row.frame.midY)")
        XCTAssertTrue(waitFor(Timeouts.ui) {
            let after = connected.allElementsBoundByIndex.map(\.frame.midY)
            return after.count == before.count && zip(before, after).contains { abs($0 - $1) > 8 }
        }, "Cuộn thẻ mà đường nối đứng yên: \(before)")
        attach("model-diagram-scrolled")
    }

    /// UI-J-032: sơ đồ ở chế độ tối (ảnh để người dùng duyệt độ tương phản).
    func testDarkModeDiagram() throws {
        var options = LaunchOptions()
        options.appearance = "dark"
        try openModelView(options)
        XCTAssertTrue(text("int64").waitUntilExists(Timeouts.ui))
        attach("model-diagram-dark")
    }
}
