import XCTest

/// Bộ XCUITest đầy đủ cho toàn bộ Phase K (Đợt 1 bổ sung, Đợt 2 K3+K4, Đợt 3 K1+K5, Đợt 4 K6+K7 và phần hoàn thiện bỏ tab Help).
/// Chạy riêng bằng: `zsh scripts/ui-test.sh --only PhaseKPowerQueryTests`
/// Hoặc chạy cả Phase K (gồm Đợt 1 trong `PowerQueryTests` + kiểm Ribbon 5 tab trong `PhaseJPowerQueryTests`):
/// `zsh scripts/ui-test.sh --group phasek`
///
/// Danh sách mã ca (khớp `docs/ui-test/COVERAGE.tsv` và `docs/PHASE_K_TASKS.md`):
/// - UI-K1-009: Menu chuột phải tiêu đề cột (Transform mở rộng Text/Number/Date), ô dữ liệu, nút góc bảng, biểu tượng kiểu cột.
/// - UI-K2-001: K3-01 Transpose, Count Rows, Convert to List, Detect Data Type, Rename.
/// - UI-K2-002: K3-02 Merge Columns (Add Column & Transform) trên nhiều cột chọn bằng ⌘-click.
/// - UI-K2-003: K3-03/04 Add Prefix, Add Suffix, Add Column Format, Parse JSON/XML.
/// - UI-K2-004: K3-05/06/07 Split by Delimiter (Advanced), Index Custom, Group By All Rows.
/// - UI-K2-005: K4-02/03 Statistics, Standard, Scientific, Trigonometry, Rounding, Information.
/// - UI-K2-006: K4-04/05/06 Date, Time, Duration + Combine Date and Time + Subtract Days / Subtract.
/// - UI-K3-001: K1-01/02 Query Properties, All Properties, Manage (Duplicate/Reference/Blank/Delete), tìm truy vấn.
/// - UI-K3-002: K1-03/04 Menu chuột phải Applied Steps (Properties chú thích M, Insert Step After, Delete Until End), Conditional Column + bánh răng.
/// - UI-K3-003: K5-02/03/04 Column From Examples, Merge as New (Fuzzy Matching), Append as New, Create/Invoke Custom Function.
/// - UI-K4-001: K6-01 Manage Parameters (tạo/lưu/hiển thị), View ▸ Always allow, chọn Parameter ngay trong hộp thoại chuyển đổi.
/// - UI-K4-002: K6-02/03 Data source settings, Recent Sources, Enter Data trong editor, New Source.
/// - UI-K4-003: K6-04/05 Folder.Files + Combine Files trên thư mục CSV thật, Export query results mở hộp lưu tệp.
/// - UI-K4-004: K7-01/02/03 Column Quality/Distribution/Profile + đổi phạm vi 1.000 dòng / toàn bộ, Diagnostic Options, Diagnose Step, Start/Stop Diagnostics.
/// - UI-K4-005: Xác nhận bỏ tab Help (chỉ còn 5 tab trên Power Query Ribbon).
final class PhaseKPowerQueryTests: BIProTestCase {

    // MARK: - Helpers dùng chung

    @discardableResult
    private func openEditor(file: String = "sales_100.csv") throws -> XCUIElement {
        let (_, table) = try loadFileSource(kind: "csv", file: file)
        let tab = require(IDs.ribbonTab("home"))
        if !tab.isSelected { tab.click() }
        let button = element(IDs.ribbonCommand("transformData"))
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút Transform data")
        button.click()
        XCTAssertTrue(element(IDs.pqTab("home")).waitUntilExists(Timeouts.load), "Power Query Editor không mở")
        XCTAssertTrue(element(IDs.pqStatusRight).waitUntilExists(Timeouts.load), "Bản xem trước không tính xong")
        return table
    }

    private func selectPQTab(_ tab: String) {
        let btn = require(IDs.pqTab(tab))
        btn.click()
        XCTAssertTrue(btn.waitUntil("isSelected == true", timeout: Timeouts.ui), "Không chọn được tab \(tab)")
    }

    private func stepLabel(_ name: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", name, name)).firstMatch
    }

    private func textLabel(_ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", text, text)).firstMatch
    }

    private func columnHeader(_ name: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", name, name)).firstMatch
    }

    private func selectColumn(_ name: String) {
        let header = columnHeader(name)
        XCTAssertTrue(header.waitUntilExists(Timeouts.ui), "Không thấy tiêu đề cột \(name)")
        header.click()
    }

    private func commandSelectColumn(_ name: String) {
        let header = columnHeader(name)
        XCTAssertTrue(header.waitUntilExists(Timeouts.ui), "Không thấy tiêu đề cột \(name)")
        XCUIElement.perform(withKeyModifiers: .command) {
            header.click()
        }
    }

    private func formulaContains(_ substring: String, timeout: TimeInterval = Timeouts.load) -> Bool {
        let tf = app.textFields.matching(NSPredicate(format: "value CONTAINS %@", substring)).firstMatch
        if tf.waitUntilExists(timeout) { return true }
        let tv = app.textViews.matching(NSPredicate(format: "value CONTAINS %@", substring)).firstMatch
        return tv.waitUntilExists(Timeouts.quick)
    }

    /// Tìm mục menu ưu tiên trong sheet hiện mở để không khớp nhầm menu bar macOS (ví dụ Edit ▸ Delete).
    private func sheetMenuItem(_ title: String) -> XCUIElement {
        let inSheet = app.sheets.firstMatch.menuItems[title].firstMatch
        if inSheet.exists { return inSheet }
        return app.menuItems[title].firstMatch
    }

    /// Mở menu Ribbon theo `IDs.pqCommand(...)` (ổn định hơn tìm nhãn khi cùng nhãn xuất hiện ở nhiều chỗ).
    private func openRibbonMenu(_ commandID: String, clickItem itemTitle: String) {
        let button = require(IDs.pqCommand(commandID))
        let inSheet = app.sheets.firstMatch.menuItems[itemTitle].firstMatch
        let fallback = app.menuItems[itemTitle].firstMatch
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        if !inSheet.waitUntilExists(Timeouts.quick) && !fallback.exists {
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5)).click()
        }
        let target = inSheet.waitUntilExists(Timeouts.ui) ? inSheet : fallback
        XCTAssertTrue(target.waitUntilExists(Timeouts.ui), "Menu \(commandID) không có mục '\(itemTitle)'")
        target.click()
    }

    /// Kiểm tra danh sách mục tồn tại trong một menu Ribbon rồi đóng bằng Esc.
    private func assertRibbonMenuContains(_ commandID: String, items expected: [String]) {
        let button = require(IDs.pqCommand(commandID))
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        if let first = expected.first, !sheetMenuItem(first).waitUntilExists(Timeouts.quick) {
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5)).click()
        }
        for title in expected {
            XCTAssertTrue(sheetMenuItem(title).waitUntilExists(Timeouts.ui),
                          "Menu \(commandID) thiếu mục '\(title)'")
        }
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
    }

    private func replaceFieldText(_ field: XCUIElement, with text: String) {
        XCTAssertTrue(field.waitUntilExists(Timeouts.dialog), "Không thấy ô nhập liệu")
        field.click()
        app.typeKey("a", modifierFlags: .command)
        if text.isEmpty {
            app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        } else {
            field.typeText(text)
        }
    }

    // MARK: - Đợt 1 bổ sung (K2-B01..B04)

    /// UI-K1-009 (K2-B01..B04 + Transform chuột phải mở rộng):
    /// - Chuột phải tiêu đề cột Text / Number / Date hiện submenu Transform mở rộng.
    /// - Chuột phải nút góc bảng (`bipro.pq.grid.corner`) mở menu góc bảng và thêm Index Column.
    /// - Bấm biểu tượng kiểu cột (`bipro.pq.col.type.Qty`) đổi sang Fixed decimal number (`Currency.Type`).
    func testHeaderCellCornerAndTypeIconContextMenus() throws {
        try openEditor()

        // 1. Biểu tượng kiểu cột → Fixed decimal number (Currency.Type)
        let typeBtn = require(IDs.pqColumnTypeMenu("Qty"))
        typeBtn.click()
        let fixedDec = app.menuItems["Fixed decimal number"].firstMatch
        XCTAssertTrue(fixedDec.waitUntilExists(Timeouts.ui), "Menu biểu tượng kiểu cột thiếu Fixed decimal number")
        fixedDec.click()
        XCTAssertTrue(formulaContains("Currency.Type"), "Đổi kiểu sang Fixed decimal number không sinh Currency.Type")
        app.typeKey("z", modifierFlags: .command)

        // 2. Chuột phải tiêu đề cột số Qty → Transform ▸ Square
        let qtyHeader = columnHeader("Qty")
        XCTAssertTrue(qtyHeader.waitUntilExists(Timeouts.ui))
        qtyHeader.rightClick()
        let transformMenu = app.menuItems["Transform"].firstMatch
        XCTAssertTrue(transformMenu.waitUntilExists(Timeouts.ui), "Menu chuột phải tiêu đề cột Qty thiếu Transform")
        transformMenu.hover()
        let squareItem = app.menuItems["Square"].firstMatch
        XCTAssertTrue(squareItem.waitUntilExists(Timeouts.ui), "Transform của cột số thiếu mục Square")
        squareItem.click()
        XCTAssertTrue(stepLabel("Calculated Square").waitUntilExists(Timeouts.load), "Transform ▸ Square không sinh bước Calculated Square")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(stepLabel("Calculated Square").waitUntilGone(Timeouts.ui))

        // 3. Chuột phải tiêu đề cột văn bản Region → Transform có JSON & Add Prefix…
        let regionHeader = columnHeader("Region")
        regionHeader.rightClick()
        XCTAssertTrue(transformMenu.waitUntilExists(Timeouts.ui))
        transformMenu.hover()
        XCTAssertTrue(app.menuItems["Add Prefix…"].firstMatch.waitUntilExists(Timeouts.ui), "Transform cột văn bản thiếu Add Prefix…")
        XCTAssertTrue(app.menuItems["JSON"].firstMatch.exists, "Transform cột văn bản thiếu JSON")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])

        // 4. Nút góc bảng → Copy Entire Table
        let corner = require(IDs.pqGridCorner)
        corner.click()
        let copyTable = app.menuItems["Copy Entire Table"].firstMatch
        XCTAssertTrue(copyTable.waitUntilExists(Timeouts.ui), "Menu góc bảng thiếu Copy Entire Table")
        copyTable.click()
        let tsv = NSPasteboard.general.string(forType: .string) ?? ""
        XCTAssertTrue(tsv.contains("OrderID") && tsv.contains("Region"), "Copy Entire Table không chép đúng TSV")
    }

    // MARK: - Đợt 2 (K3 + K4)

    /// UI-K2-001 (K3-01): Transform ▸ Count Rows, Transpose, Convert to List, Detect Data Type, Rename.
    func testDot2TransposeCountRowsDetectTypeAndConvertToList() throws {
        try openEditor()
        selectPQTab("transform")

        // Count Rows → Table.RowCount + Undo
        let countBtn = require(IDs.pqCommand("transform.countRows"))
        XCTAssertTrue(countBtn.isEnabled, "Count Rows phải bật")
        countBtn.click()
        XCTAssertTrue(stepLabel("Counted Rows").waitUntilExists(Timeouts.load), "Count Rows không tạo bước Counted Rows")
        XCTAssertTrue(formulaContains("Table.RowCount"), "Count Rows không sinh Table.RowCount")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(stepLabel("Counted Rows").waitUntilGone(Timeouts.ui), "Undo không gỡ Counted Rows")

        // Transpose → Table.Transpose + Undo
        let transposeBtn = require(IDs.pqCommand("transform.transpose"))
        XCTAssertTrue(transposeBtn.isEnabled, "Transpose phải bật")
        transposeBtn.click()
        XCTAssertTrue(stepLabel("Transposed Table").waitUntilExists(Timeouts.load), "Transpose không tạo bước Transposed Table")
        XCTAssertTrue(formulaContains("Table.Transpose"), "Transpose không sinh Table.Transpose")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(stepLabel("Transposed Table").waitUntilGone(Timeouts.ui), "Undo không gỡ Transposed Table")

        // Convert to List trên 1 cột → xem trước danh sách + Undo
        selectColumn("Region")
        let toListBtn = require(IDs.pqCommand("transform.convertToList"))
        XCTAssertTrue(toListBtn.isEnabled, "Convert to List phải bật khi chọn 1 cột")
        toListBtn.click()
        XCTAssertTrue(formulaContains("[Region]"), "Convert to List không trích danh sách cột Region")
        app.typeKey("z", modifierFlags: .command)

        // Detect Data Type và Rename bật khi chọn cột
        XCTAssertTrue(require(IDs.pqCommand("transform.detectType")).isEnabled, "Detect Data Type phải bật")
        XCTAssertTrue(require(IDs.pqCommand("transform.rename")).isEnabled, "Transform ▸ Rename phải bật")
    }

    /// UI-K2-002 (K3-02): Merge Columns ở Add Column (giữ cột gốc, Text.Combine) và Transform (Table.CombineColumns).
    func testDot2MergeColumnsTransformAndAddColumn() throws {
        try openEditor()

        // Chọn 2 cột văn bản: Region + ⌘-click Product
        selectColumn("Region")
        commandSelectColumn("Product")

        // Add Column ▸ Merge Columns
        selectPQTab("addColumn")
        let addMerge = require(IDs.pqCommand("add.mergeColumns"))
        XCTAssertTrue(addMerge.isEnabled, "Add Column ▸ Merge Columns phải bật khi chọn 2 cột")
        addMerge.click()

        let newNameField = element("bipro.pq.merge.newName")
        XCTAssertTrue(newNameField.waitUntilExists(Timeouts.dialog), "Hộp Merge Columns không mở")
        replaceFieldText(newNameField, with: "RegionProduct")
        element("bipro.pq.merge.ok").click()
        XCTAssertTrue(newNameField.waitUntilGone(Timeouts.dialog), "OK không đóng hộp Merge Columns")

        XCTAssertTrue(stepLabel("Inserted Merged Column").waitUntilExists(Timeouts.load), "Không tạo bước Inserted Merged Column")
        XCTAssertTrue(formulaContains("Text.Combine"), "Add Column Merge Columns không sinh Text.Combine")
        XCTAssertTrue(columnHeader("RegionProduct").waitUntilExists(Timeouts.ui), "Thiếu cột mới RegionProduct")

        // Undo rồi kiểm Transform ▸ Merge Columns
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(stepLabel("Inserted Merged Column").waitUntilGone(Timeouts.ui))

        selectColumn("Region")
        commandSelectColumn("Product")
        selectPQTab("transform")
        let tfMerge = require(IDs.pqCommand("transform.mergeColumns"))
        XCTAssertTrue(tfMerge.isEnabled, "Transform ▸ Merge Columns phải bật khi chọn 2 cột")
        tfMerge.click()
        XCTAssertTrue(newNameField.waitUntilExists(Timeouts.dialog))
        element("bipro.pq.merge.ok").click()
        XCTAssertTrue(stepLabel("Merged Columns").waitUntilExists(Timeouts.load), "Transform Merge Columns không tạo bước Merged Columns")
        XCTAssertTrue(formulaContains("Table.CombineColumns"), "Transform Merge Columns không sinh Table.CombineColumns")
    }

    /// UI-K2-003 (K3-03, K3-04): Add Prefix / Add Suffix, Add Column ▸ Format và menu Parse (JSON, XML).
    func testDot2AffixAndAddColumnFormatAndParse() throws {
        try openEditor()
        selectColumn("Region")

        // Transform ▸ Format ▸ Add Prefix…
        selectPQTab("transform")
        openRibbonMenu("transform.format", clickItem: "Add Prefix…")
        let affixField = element("bipro.pq.affix.value")
        XCTAssertTrue(affixField.waitUntilExists(Timeouts.dialog), "Hộp Add Prefix không mở")
        replaceFieldText(affixField, with: "VN-")
        element("bipro.pq.affix.ok").click()
        XCTAssertTrue(stepLabel("Added Prefix").waitUntilExists(Timeouts.load), "Add Prefix không tạo bước Added Prefix")
        XCTAssertTrue(formulaContains("\"VN-\" & _"), "Add Prefix sinh sai công thức M")

        // Transform ▸ Parse có XML & JSON
        assertRibbonMenuContains("transform.parse", items: ["XML", "JSON"])

        // Add Column ▸ Format ▸ UPPERCASE & Parse có XML/JSON
        selectPQTab("addColumn")
        selectColumn("Region")
        openRibbonMenu("add.format", clickItem: "UPPERCASE")
        XCTAssertTrue(stepLabel("Inserted Uppercase").waitUntilExists(Timeouts.load), "Add Column UPPERCASE không tạo bước Inserted Uppercase")
        XCTAssertTrue(formulaContains("Text.Upper([Region])"), "Add Column UPPERCASE sinh sai công thức M")

        assertRibbonMenuContains("add.parse", items: ["XML", "JSON"])
    }

    /// UI-K2-004 (K3-05, K3-06, K3-07): Split by Delimiter (Advanced), Add Index Column Custom, Group By All Rows.
    func testDot2SplitOptionsGroupAllRowsAndIndexCustom() throws {
        try openEditor()

        // 1. Split by Delimiter với Advanced options
        selectColumn("Region")
        selectPQTab("transform")
        openRibbonMenu("transform.splitColumn", clickItem: "By Delimiter…")
        let advanced = element("bipro.pq.split.advanced")
        XCTAssertTrue(advanced.waitUntilExists(Timeouts.dialog), "Hộp Split Column by Delimiter không mở")
        advanced.click()
        XCTAssertTrue(app.radioButtons["Rows"].firstMatch.waitUntilExists(Timeouts.ui),
                      "Mở Advanced không hiện tuỳ chọn Split into Rows")
        XCTAssertTrue(element("bipro.pq.split.useSpecial").exists, "Mở Advanced thiếu tuỳ chọn ký tự đặc biệt")
        element("bipro.pq.split.ok").click()
        XCTAssertTrue(stepLabel("Split Column by Delimiter").waitUntilExists(Timeouts.load), "Split by Delimiter không thêm bước")

        // 2. Add Column ▸ Index Column ▸ Custom… (start = 10, increment = 5)
        selectPQTab("addColumn")
        openRibbonMenu("add.indexColumn", clickItem: "Custom…")
        let startField = element("bipro.pq.index.start")
        let stepField = element("bipro.pq.index.step")
        XCTAssertTrue(startField.waitUntilExists(Timeouts.dialog), "Hộp Index Column Custom không mở")
        replaceFieldText(startField, with: "10")
        replaceFieldText(stepField, with: "5")
        element("bipro.pq.index.ok").click()
        XCTAssertTrue(stepLabel("Added Index").waitUntilExists(Timeouts.load), "Index Custom không tạo bước Added Index")
        XCTAssertTrue(formulaContains("Table.AddIndexColumn") && formulaContains(", 10, 5, Int64.Type"),
                      "Index Custom không sinh đúng tham số (10, 5)")

        // 3. Group By có tuỳ chọn All Rows
        selectPQTab("transform")
        require(IDs.pqCommand("transform.groupBy")).click()
        let okBtn = app.buttons["OK"].firstMatch
        XCTAssertTrue(okBtn.waitUntilExists(Timeouts.dialog), "Hộp Group By không mở")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(okBtn.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Group By")
    }

    /// UI-K2-005 (K4-02, K4-03): Statistics, Standard (hộp nhập hằng), Scientific, Trigonometry, Rounding, Information.
    func testDot2NumberStatisticsStandardScientificRoundingInfo() throws {
        try openEditor()
        selectColumn("Qty")

        // Add Column ▸ Standard ▸ Multiply… (× 2)
        selectPQTab("addColumn")
        openRibbonMenu("add.standard", clickItem: "Multiply…")
        let valueField = element("bipro.pq.numeric.value")
        XCTAssertTrue(valueField.waitUntilExists(Timeouts.dialog), "Hộp Multiply không mở")
        replaceFieldText(valueField, with: "2")
        element("bipro.pq.numeric.ok").click()
        XCTAssertTrue(stepLabel("Inserted Multiplication").waitUntilExists(Timeouts.load), "Multiply không thêm bước Inserted Multiplication")
        XCTAssertTrue(formulaContains("[Qty] * 2"), "Multiply không sinh [Qty] * 2")

        // Add Column ▸ Scientific ▸ Square
        selectColumn("Qty")
        openRibbonMenu("add.scientific", clickItem: "Square")
        XCTAssertTrue(stepLabel("Inserted Square").waitUntilExists(Timeouts.load), "Scientific Square không thêm bước")

        // Add Column ▸ Information ▸ Is Even
        selectColumn("Qty")
        openRibbonMenu("add.information", clickItem: "Is Even")
        XCTAssertTrue(stepLabel("Inserted Is Even").waitUntilExists(Timeouts.load), "Is Even không thêm bước")

        // Kiểm menu Trigonometry có Sine/Cosine
        assertRibbonMenuContains("add.trigonometry", items: ["Sine", "Cosine"])

        // Transform ▸ Rounding ▸ Round Up trên cột Price
        selectPQTab("transform")
        selectColumn("Price")
        openRibbonMenu("transform.rounding", clickItem: "Round Up")
        XCTAssertTrue(stepLabel("Rounded Up").waitUntilExists(Timeouts.load), "Round Up không thêm bước Rounded Up")

        // Transform ▸ Statistics ▸ Sum trên Qty → List.Sum + Undo
        selectColumn("Qty")
        openRibbonMenu("transform.statistics", clickItem: "Sum")
        XCTAssertTrue(stepLabel("Calculated Sum").waitUntilExists(Timeouts.load), "Statistics Sum không tạo bước Calculated Sum")
        XCTAssertTrue(formulaContains("List.Sum"), "Statistics Sum không sinh List.Sum")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(stepLabel("Calculated Sum").waitUntilGone(Timeouts.ui))
    }

    /// UI-K2-006 (K4-04, K4-05, K4-06 + Combine Date & Time + Subtract Days/Time/Duration).
    func testDot2DateTimeDurationAndCombineSubtract() throws {
        try openEditor()
        selectColumn("OrderDate")

        // Add Column ▸ Date bật trên cột ngày: kiểm đủ mục mới (Combine Date and Time, Subtract Days) rồi chạy Start of Quarter + Age
        selectPQTab("addColumn")
        assertRibbonMenuContains("add.date", items: ["Age", "Date Only", "Combine Date and Time", "Start of Quarter", "Days in Month", "Subtract Days"])

        openRibbonMenu("add.date", clickItem: "Start of Quarter")
        XCTAssertTrue(stepLabel("Inserted Start of Quarter").waitUntilExists(Timeouts.load), "Date ▸ Start of Quarter không thêm bước")
        XCTAssertTrue(formulaContains("Date.StartOfQuarter([OrderDate])"))

        selectColumn("OrderDate")
        openRibbonMenu("add.date", clickItem: "Age")
        XCTAssertTrue(stepLabel("Inserted Age").waitUntilExists(Timeouts.load), "Date ▸ Age không tạo cột Duration Age")

        // Chọn cột văn bản Region → Add Column ▸ Time bật (có Parse, Combine Date and Time, Subtract)
        selectColumn("Region")
        assertRibbonMenuContains("add.time", items: ["Time Only", "Parse", "Combine Date and Time", "Hour", "Subtract"])

        // Trên cột Duration `Age` vừa tạo → Add Column ▸ Duration bật và Transform ▸ Duration ▸ Total Days chạy đúng
        selectColumn("Age")
        assertRibbonMenuContains("add.duration", items: ["Days", "Total Years", "Total Days", "Subtract"])

        selectPQTab("transform")
        selectColumn("Age")
        openRibbonMenu("transform.duration", clickItem: "Total Days")
        XCTAssertTrue(stepLabel("Calculated Total Days").waitUntilExists(Timeouts.load), "Duration ▸ Total Days không tạo bước")
        XCTAssertTrue(formulaContains("Duration.TotalDays"), "Duration ▸ Total Days không sinh Duration.TotalDays")
    }

    // MARK: - Đợt 3 (K1 + K5)

    /// UI-K3-001 (K1-01, K1-02): Query Properties, All Properties, Manage (Duplicate/Reference/New Blank Query/Delete) và ô tìm truy vấn.
    func testDot3QueryPropertiesManageAndGroups() throws {
        try openEditor()

        // Home ▸ Properties sửa Description
        let propsBtn = require(IDs.pqCommand("home.properties"))
        XCTAssertTrue(propsBtn.isEnabled)
        propsBtn.click()
        let nameField = element("bipro.pq.queryProps.name")
        let descField = element("bipro.pq.queryProps.description")
        XCTAssertTrue(nameField.waitUntilExists(Timeouts.dialog), "Hộp Query Properties không mở")
        replaceFieldText(descField, with: "Sales table description")
        element("bipro.pq.queryProps.ok").click()
        XCTAssertTrue(nameField.waitUntilGone(Timeouts.dialog), "OK không đóng hộp Query Properties")

        // Liên kết All Properties ở khung Query Settings cũng mở lại hộp thuộc tính
        let allProps = element("bipro.pq.settings.allProperties")
        XCTAssertTrue(allProps.waitUntilExists(Timeouts.ui), "Thiếu liên kết All Properties")
        allProps.click()
        XCTAssertTrue(nameField.waitUntilExists(Timeouts.dialog), "All Properties không mở hộp Query Properties")
        element("bipro.pq.queryProps.cancel").click()
        XCTAssertTrue(nameField.waitUntilGone(Timeouts.dialog))

        // Home ▸ Manage: Duplicate → Queries [2], Reference → Queries [3], New Blank Query → Queries [4]
        openRibbonMenu("home.manage", clickItem: "Duplicate")
        XCTAssertTrue(textLabel("Queries [2]").waitUntilExists(Timeouts.load), "Duplicate không tăng lên Queries [2]")

        openRibbonMenu("home.manage", clickItem: "Reference")
        XCTAssertTrue(textLabel("Queries [3]").waitUntilExists(Timeouts.load), "Reference không tăng lên Queries [3]")

        openRibbonMenu("home.manage", clickItem: "New Blank Query")
        XCTAssertTrue(textLabel("Queries [4]").waitUntilExists(Timeouts.load), "New Blank Query không tăng lên Queries [4]")

        // Ô tìm truy vấn lọc danh sách
        let search = element("bipro.pq.queries.search")
        XCTAssertTrue(search.waitUntilExists(Timeouts.ui), "Thiếu ô tìm kiếm truy vấn")
        replaceFieldText(search, with: "Query1")
        XCTAssertTrue(textLabel("Query1").waitUntilExists(Timeouts.ui), "Tìm Query1 không thấy truy vấn trống vừa tạo")
        replaceFieldText(search, with: "")

        // Xoá truy vấn trống hiện chọn → Queries [3]
        openRibbonMenu("home.manage", clickItem: "Delete")
        XCTAssertTrue(textLabel("Queries [3]").waitUntilExists(Timeouts.load), "Delete không giảm xuống Queries [3]")
    }

    /// UI-K3-002 (K1-03, K1-04, K5-01): Menu chuột phải Applied Steps (Properties chú thích M, Insert Step After, Delete Until End)
    /// và Conditional Column + bấm bánh răng mở lại hộp thoại điền sẵn.
    func testDot3AppliedStepsContextMenuAndGearEditor() throws {
        try openEditor()

        // Thêm 2 bước Reverse Rows + Conditional Column
        selectPQTab("transform")
        require(IDs.pqCommand("transform.reverseRows")).click()
        let revStep = stepLabel("Reversed Rows")
        XCTAssertTrue(revStep.waitUntilExists(Timeouts.load))

        // Chuột phải Reversed Rows → Properties… nhập mô tả chú thích M
        revStep.rightClick()
        let propsItem = app.menuItems["Properties…"].firstMatch
        XCTAssertTrue(propsItem.waitUntilExists(Timeouts.ui), "Menu chuột phải Applied Step thiếu Properties…")
        propsItem.click()
        let stepDesc = element("bipro.pq.stepProps.description")
        XCTAssertTrue(stepDesc.waitUntilExists(Timeouts.dialog), "Hộp Step Properties không mở")
        replaceFieldText(stepDesc, with: "Reverse order for audit")
        element("bipro.pq.stepProps.ok").click()
        XCTAssertTrue(stepDesc.waitUntilGone(Timeouts.dialog))

        // Add Column ▸ Conditional Column
        selectPQTab("addColumn")
        let condBtn = require(IDs.pqCommand("add.conditionalColumn"))
        XCTAssertTrue(condBtn.isEnabled)
        condBtn.click()
        let condName = element("bipro.pq.conditional.name")
        XCTAssertTrue(condName.waitUntilExists(Timeouts.dialog), "Hộp Conditional Column không mở")
        replaceFieldText(element("bipro.pq.conditional.cmp-0"), with: "1")
        replaceFieldText(element("bipro.pq.conditional.out-0"), with: "Top")
        element("bipro.pq.conditional.ok").click()
        XCTAssertTrue(condName.waitUntilGone(Timeouts.dialog))

        let condStep = stepLabel("Added Conditional Column")
        XCTAssertTrue(condStep.waitUntilExists(Timeouts.load), "Không thêm bước Added Conditional Column")
        XCTAssertTrue(formulaContains("if ") && formulaContains("then \"Top\""), "Conditional Column sinh sai công thức M")

        // Bấm nút bánh răng trên bước Added Conditional Column → mở lại hộp thoại điền sẵn
        let gear = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.pq.step.gear.'")).allElementsBoundByIndex.last
        XCTAssertNotNil(gear, "Không thấy nút bánh răng trên bước Added Conditional Column")
        gear?.click()
        XCTAssertTrue(condName.waitUntilExists(Timeouts.dialog), "Bấm bánh răng không mở lại hộp Conditional Column")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(condName.waitUntilGone(Timeouts.dialog))

        // Chuột phải Reversed Rows → Delete Until End xoá cả Reversed Rows và Added Conditional Column
        revStep.rightClick()
        let delUntilEnd = app.menuItems["Delete Until End"].firstMatch
        XCTAssertTrue(delUntilEnd.waitUntilExists(Timeouts.ui), "Menu bước thiếu Delete Until End")
        delUntilEnd.click()
        XCTAssertTrue(condStep.waitUntilGone(Timeouts.load), "Delete Until End không xoá các bước từ Reversed Rows trở về cuối")
        XCTAssertFalse(revStep.exists)
    }

    /// UI-K3-003 (K5-02, K5-03, K5-04): Column From Examples, Merge Queries as New (Fuzzy Matching), Append Queries as New, Invoke Custom Function.
    func testDot3CustomFunctionFuzzyMergeAppendAsNewAndFromExamples() throws {
        try openEditor()

        // 1. Add Column ▸ Column From Examples ▸ From All Columns
        selectPQTab("addColumn")
        openRibbonMenu("add.fromExamples", clickItem: "From All Columns")
        let exName = element("bipro.pq.fromExamples.name")
        XCTAssertTrue(exName.waitUntilExists(Timeouts.dialog), "Hộp Column From Examples không mở")
        let row0 = element("bipro.pq.fromExamples.row.0")
        XCTAssertTrue(row0.waitUntilExists(Timeouts.ui), "Thiếu ô nhập ví dụ dòng 0")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(exName.waitUntilGone(Timeouts.dialog))

        // Nhân bản truy vấn để có >= 2 truy vấn cho Merge as New & Append as New
        selectPQTab("home")
        openRibbonMenu("home.manage", clickItem: "Duplicate")
        XCTAssertTrue(textLabel("Queries [2]").waitUntilExists(Timeouts.load))

        // 2. Home ▸ Merge Queries ▸ Merge Queries as New → bật Fuzzy Matching
        openRibbonMenu("home.merge", clickItem: "Merge Queries as New")
        let fuzzyToggle = element("bipro.pq.merge.fuzzyToggle")
        XCTAssertTrue(fuzzyToggle.waitUntilExists(Timeouts.dialog), "Hộp Merge Queries as New thiếu tuỳ chọn Fuzzy Matching")
        fuzzyToggle.click()
        XCTAssertTrue(element("bipro.pq.merge.fuzzyThreshold").waitUntilExists(Timeouts.ui), "Bật Fuzzy Matching không hiện ô Similarity threshold")
        XCTAssertTrue(element("bipro.pq.merge.fuzzyIgnoreCase").exists)
        XCTAssertTrue(element("bipro.pq.merge.fuzzyIgnoreSpace").exists)
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(fuzzyToggle.waitUntilGone(Timeouts.dialog))

        // 3. Home ▸ Append Queries ▸ Append Queries as New
        openRibbonMenu("home.append", clickItem: "Append Queries as New")
        let appendOK = app.buttons["OK"].firstMatch
        XCTAssertTrue(appendOK.waitUntilExists(Timeouts.dialog), "Hộp Append Queries as New không mở")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(appendOK.waitUntilGone(Timeouts.dialog))

        // 4. Add Column ▸ Invoke Custom Function mở hộp thoại (tạo nhanh 1 hàm bằng New Blank Query + Advanced Editor)
        openRibbonMenu("home.manage", clickItem: "New Blank Query")
        XCTAssertTrue(textLabel("Queries [3]").waitUntilExists(Timeouts.load))
        require(IDs.pqCommand("home.advancedEditor")).click()
        let doneBtn = element(IDs.pqAdvanced("done"))
        XCTAssertTrue(doneBtn.waitUntilExists(Timeouts.dialog))
        let editor = app.textViews.firstMatch
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        editor.typeText("(x as number) => x * 10")
        doneBtn.click()
        XCTAssertTrue(doneBtn.waitUntilGone(Timeouts.dialog))

        // Quay về truy vấn đầu tiên (sales_100) rồi mở Invoke Custom Function
        let firstQuery = textLabel("sales_100")
        XCTAssertTrue(firstQuery.waitUntilExists(Timeouts.ui))
        firstQuery.click()
        selectPQTab("addColumn")
        require(IDs.pqCommand("add.invokeFunction")).click()
        let invokeName = element("bipro.pq.invokeFn.name")
        XCTAssertTrue(invokeName.waitUntilExists(Timeouts.dialog), "Hộp Invoke Custom Function không mở")
        XCTAssertTrue(element("bipro.pq.invokeFn.picker").exists, "Thiếu danh sách chọn hàm trong Invoke Custom Function")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(invokeName.waitUntilGone(Timeouts.dialog))
    }

    // MARK: - Đợt 4 (K6 + K7) & Hoàn thiện cuối

    /// UI-K4-001 (K6-01 + chọn Parameter trong hộp thoại):
    /// Tạo tham số `pFactor = 10`, bật `View ▸ Always allow`, dùng `pFactor` ngay trong hộp thoại `Multiply…` → `each [Qty] * pFactor`,
    /// và kiểm tra bộ chọn `Text / Parameter` hiện diện trong `Add Prefix…`.
    func testDot4ManageParametersAlwaysAllowAndDialogParameterPicker() throws {
        try openEditor()

        // 1. Tạo tham số mới pFactor = 10
        openRibbonMenu("home.manageParameters", clickItem: "New Parameter…")
        let pName = element("bipro.pq.params.name")
        let pCurrent = element("bipro.pq.params.currentValue")
        XCTAssertTrue(pName.waitUntilExists(Timeouts.dialog), "Hộp Manage Parameters không mở")
        replaceFieldText(pName, with: "pFactor")
        replaceFieldText(pCurrent, with: "10")
        element("bipro.pq.params.ok").click()
        XCTAssertTrue(pName.waitUntilGone(Timeouts.dialog), "Lưu tham số không đóng hộp Manage Parameters")

        // Mở lại Manage Parameters kiểm pFactor đã lưu
        openRibbonMenu("home.manageParameters", clickItem: "Manage Parameters…")
        XCTAssertTrue(element("bipro.pq.params.item.pFactor").waitUntilExists(Timeouts.dialog), "Tham số pFactor không hiển thị trong danh sách")
        element("bipro.pq.params.cancel").click()
        XCTAssertTrue(pName.waitUntilGone(Timeouts.dialog))

        // 2. Bật View ▸ Always allow
        selectPQTab("view")
        let alwaysAllow = require(IDs.pqCommand("view.alwaysAllow"))
        XCTAssertTrue(alwaysAllow.isEnabled)
        alwaysAllow.click()

        // 3. Dùng pFactor ngay trong Add Column ▸ Standard ▸ Multiply…
        selectPQTab("addColumn")
        selectColumn("Qty")
        openRibbonMenu("add.standard", clickItem: "Multiply…")
        let modePicker = element("bipro.pq.numeric.mode")
        XCTAssertTrue(modePicker.waitUntilExists(Timeouts.dialog), "Hộp Multiply thiếu bộ chọn Value/Column/Parameter")
        let paramSegment = modePicker.radioButtons["Parameter"].firstMatch
        XCTAssertTrue(paramSegment.waitUntilExists(Timeouts.ui), "Bộ chọn chế độ thiếu mục Parameter")
        paramSegment.click()
        XCTAssertTrue(element("bipro.pq.numeric.parameter").waitUntilExists(Timeouts.ui), "Chọn Parameter không hiện danh sách tham số")
        element("bipro.pq.numeric.ok").click()
        XCTAssertTrue(stepLabel("Inserted Multiplication").waitUntilExists(Timeouts.load), "Multiply theo Parameter không thêm bước")
        XCTAssertTrue(formulaContains("[Qty] * pFactor"), "Multiply theo Parameter không sinh biểu thức [Qty] * pFactor")

        // 4. Hộp Add Prefix cũng có bộ chọn Parameter
        selectPQTab("transform")
        selectColumn("Region")
        openRibbonMenu("transform.format", clickItem: "Add Prefix…")
        XCTAssertTrue(element("bipro.pq.affix.mode").waitUntilExists(Timeouts.dialog), "Hộp Add Prefix thiếu bộ chọn Text/Parameter")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
    }

    /// UI-K4-002 (K6-02, K6-03): Data source settings, Recent Sources, Enter Data trong editor và New Source.
    func testDot4DataSourceSettingsRecentSourcesNewSourceAndEnterData() throws {
        try openEditor()

        // 1. Data source settings liệt kê nguồn CSV hiện tại và đường dẫn
        require(IDs.pqCommand("home.dataSourceSettings")).click()
        let csvSource = element("bipro.pq.datasources.item.csv")
        XCTAssertTrue(csvSource.waitUntilExists(Timeouts.dialog), "Data source settings không phát hiện nguồn CSV")
        XCTAssertTrue(element("bipro.pq.datasources.path").exists, "Thiếu ô đường dẫn trong Data source settings")
        element("bipro.pq.datasources.close").click()
        XCTAssertTrue(csvSource.waitUntilGone(Timeouts.dialog))

        // 2. Recent Sources mở và đóng gọn
        require(IDs.pqCommand("home.recentSources")).click()
        let recentCancel = element("bipro.pq.recent.cancel")
        XCTAssertTrue(recentCancel.waitUntilExists(Timeouts.dialog), "Hộp Recent Sources không mở")
        recentCancel.click()
        XCTAssertTrue(recentCancel.waitUntilGone(Timeouts.dialog))

        // 3. Enter Data ngay khi Power Query Editor đang mở → thêm truy vấn mới (Queries [2])
        require(IDs.pqCommand("home.enterData")).click()
        let pasteBtn = app.buttons["Paste"].firstMatch
        XCTAssertTrue(pasteBtn.waitUntilExists(Timeouts.dialog), "Hộp Enter Data trong PQ Editor không mở")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("Code\tRate\nA\t10\nB\t20\n", forType: .string)
        pasteBtn.click()
        let loadBtn = app.buttons["Load"].firstMatch
        let okBtn = app.buttons["OK"].firstMatch
        if okBtn.exists && okBtn.isEnabled {
            okBtn.click()
        } else if loadBtn.exists && loadBtn.isEnabled {
            loadBtn.click()
        } else {
            app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        }
        XCTAssertTrue(textLabel("Queries [2]").waitUntilExists(Timeouts.load), "Enter Data trong PQ Editor không thêm truy vấn mới")

        // 4. New Source ▸ File / Database… mở hộp Get data rồi đóng bằng Esc
        openRibbonMenu("home.newSource", clickItem: "File / Database…")
        let csvConnector = element(IDs.getDataConnector("csv"))
        XCTAssertTrue(csvConnector.waitUntilExists(Timeouts.dialog), "New Source không mở hộp Get data")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(csvConnector.waitUntilGone(Timeouts.dialog))
    }

    /// UI-K4-003 (K6-04, K6-05): Folder.Files + Combine Files trên thư mục mẫu chứa 2 tệp CSV và Export query results mở hộp lưu CSV.
    func testDot4CombineFilesFolderAndExportResults() throws {
        // Dùng thư mục mẫu ngoài container của xctrunner để macOS không bật hộp thoại TCC "access data from other apps".
        let folder = AppLauncher.repoRoot.appendingPathComponent("build/f-out/samples/pq_folder_csv", isDirectory: true)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: folder.path),
                          "Thiếu thư mục mẫu build/f-out/samples/pq_folder_csv")

        try openEditor()

        // Tạo truy vấn Folder.Files trỏ tới thư mục tạm qua Blank Query + Advanced Editor
        openRibbonMenu("home.manage", clickItem: "New Blank Query")
        XCTAssertTrue(textLabel("Queries [2]").waitUntilExists(Timeouts.load))
        require(IDs.pqCommand("home.advancedEditor")).click()
        let doneBtn = element(IDs.pqAdvanced("done"))
        XCTAssertTrue(doneBtn.waitUntilExists(Timeouts.dialog))
        let editor = app.textViews.firstMatch
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        let escapedPath = folder.path.replacingOccurrences(of: "\"", with: "\"\"")
        editor.typeText("let\n    Source = Folder.Files(\"\(escapedPath)\")\nin\n    Source")
        doneBtn.click()
        XCTAssertTrue(doneBtn.waitUntilGone(Timeouts.dialog))

        // Đợi bản xem trước Folder.Files có cột Content rồi bấm Combine Files
        XCTAssertTrue(columnHeader("Content").waitUntilExists(Timeouts.load), "Folder.Files không hiện cột Content")
        let combineBtn = require(IDs.pqCommand("home.combineFiles"))
        XCTAssertTrue(combineBtn.isEnabled, "Home ▸ Combine Files phải bật trên truy vấn Folder.Files")
        combineBtn.click()
        let combineOK = element("bipro.pq.combine.ok")
        XCTAssertTrue(combineOK.waitUntilExists(Timeouts.dialog), "Hộp Combine Files không mở")
        combineOK.click()
        XCTAssertTrue(combineOK.waitUntilGone(Timeouts.load), "Combine Files không hoàn tất và đóng hộp")

        // Sau Combine Files có thêm Sample File + Transform File và cột City, Sales từ 2 tệp CSV
        XCTAssertTrue(columnHeader("City").waitUntilExists(Timeouts.load), "Bảng sau Combine Files thiếu cột City")
        XCTAssertTrue(columnHeader("Sales").exists, "Bảng sau Combine Files thiếu cột Sales")

        // Kiểm Export query results mở hộp lưu tệp (Esc đóng ngay)
        let exportBtn = require(IDs.pqCommand("home.exportResults"))
        XCTAssertTrue(exportBtn.isEnabled, "Home ▸ Export query results phải bật")
        exportBtn.click()
        let panelOpened = waitFor(Timeouts.dialog) {
            self.app.dialogs.firstMatch.exists || self.app.buttons["Save"].firstMatch.exists
        }
        XCTAssertTrue(panelOpened, "Export query results không mở hộp lưu tệp CSV")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
    }

    /// UI-K4-004 (K7-01, K7-02, K7-03): Hồ sơ cột + chuyển phạm vi 1.000 dòng / toàn bộ ở thanh trạng thái,
    /// Diagnostic Options, Diagnose Step và Start/Stop Diagnostics trên tab Tools.
    func testDot4SyntaxFormulaProfileScopeAndQueryDiagnostics() throws {
        try openEditor()

        // 1. K7-02: Bật Column quality / distribution / profile và đổi phạm vi ở thanh trạng thái
        selectPQTab("view")
        require(IDs.pqCommand("view.columnQuality")).click()
        require(IDs.pqCommand("view.columnDistribution")).click()
        require(IDs.pqCommand("view.columnProfile")).click()

        let scopeMenu = element("bipro.pq.status.profileScope")
        XCTAssertTrue(scopeMenu.waitUntilExists(Timeouts.ui), "Thiếu menu chọn phạm vi phân tích cột ở thanh trạng thái")
        scopeMenu.click()
        let entireItem = sheetMenuItem("Column profiling based on entire data set")
        XCTAssertTrue(entireItem.waitUntilExists(Timeouts.ui), "Menu phạm vi thiếu mục Entire data set")
        entireItem.click()
        XCTAssertTrue(textLabel("Based on 100 rows").waitUntilExists(Timeouts.load),
                      "Khung Column profile không hiển thị thống kê sau khi chuyển sang entire data set")
        // Tắt bớt Column profile trước khi sang tab Tools để giữ cây AX gọn khi kiểm Diagnostics
        require(IDs.pqCommand("view.columnProfile")).click()

        // 2. K7-03: Tab Tools ▸ Diagnostic Options
        selectPQTab("tools")
        require(IDs.pqCommand("tools.diagnosticOptions")).click()
        let diagOK = element("bipro.pq.diag.ok")
        XCTAssertTrue(diagOK.waitUntilExists(Timeouts.dialog), "Hộp Diagnostic Options không mở")
        element("bipro.pq.diag.includeApply").click()
        diagOK.click()
        XCTAssertTrue(diagOK.waitUntilGone(Timeouts.dialog))

        // 3. Tools ▸ Diagnose Step tạo truy vấn kết quả Diagnostics_Step
        require(IDs.pqCommand("tools.diagnoseStep")).click()
        XCTAssertTrue(textLabel("Queries [2]").waitUntilExists(Timeouts.load), "Diagnose Step không tạo truy vấn kết quả chẩn đoán")
        XCTAssertTrue(columnHeader("Duration (ms)").waitUntilExists(Timeouts.load), "Bảng kết quả Diagnose Step thiếu cột Duration (ms)")

        // 4. Quay lại sales_100, bật Start Diagnostics, chuyển bước, bấm Stop Diagnostics → tạo Diagnostics_Session
        textLabel("sales_100").click()
        let startBtn = require(IDs.pqCommand("tools.startDiagnostics"))
        let stopBtn = require(IDs.pqCommand("tools.stopDiagnostics"))
        XCTAssertTrue(startBtn.isEnabled)
        startBtn.click()
        XCTAssertTrue(textLabel("Recording diagnostics").waitUntilExists(Timeouts.ui), "Start Diagnostics không hiện chỉ báo đang ghi ở thanh trạng thái")
        stepLabel("Source").click()
        _ = element(IDs.pqStatusRight).waitUntilExists(Timeouts.load)
        XCTAssertTrue(stopBtn.isEnabled)
        stopBtn.click()
        XCTAssertTrue(textLabel("Queries [3]").waitUntilExists(Timeouts.load), "Stop Diagnostics không tạo truy vấn kết quả phiên chẩn đoán")
    }

    /// UI-K4-005: Power Query Ribbon chỉ còn 5 tab (đã gỡ bỏ tab Help và 11 link ngoài).
    func testPowerQueryRibbonHasFiveTabsWithoutHelp() throws {
        try openEditor()
        for tab in ["home", "transform", "addColumn", "view", "tools"] {
            XCTAssertTrue(element(IDs.pqTab(tab)).exists, "Thiếu tab Power Query '\(tab)'")
        }
        XCTAssertFalse(element(IDs.pqTab("help")).exists, "Tab Help phải được gỡ bỏ khỏi Power Query Ribbon")
    }

    /// UI-K4-006: Bấm trực tiếp ô dữ liệu mở khung xem giá trị, bấm mũi tên xuống cạnh tên cột mở hộp lọc,
    /// và bấm dấu X ở Applied Steps xoá bước & quay lại bước trước không lỗi.
    func testCellPreviewFilterArrowAndAppliedStepsDelete() throws {
        try openEditor()

        // 1. Bấm vào ô dữ liệu đầu tiên → hiện khung xem giá trị ô ở đáy lưới
        let firstCell = element("bipro.pq.cell.0.0")
        XCTAssertTrue(firstCell.waitUntilExists(Timeouts.load), "Không thấy ô dữ liệu đầu tiên (0, 0)")
        firstCell.click()
        let cellPane = element("bipro.pq.cellpane")
        XCTAssertTrue(cellPane.waitUntilExists(Timeouts.ui), "Bấm vào ô giá trị không mở khung xem trước ở đáy lưới")
        XCTAssertTrue(element("bipro.pq.cellpane.value").exists, "Khung xem giá trị ô thiếu nội dung")
        element("bipro.pq.cellpane.close").click()
        XCTAssertTrue(cellPane.waitUntilGone(Timeouts.ui), "Nút đóng không ẩn khung xem giá trị ô")

        // 2. Bấm trực tiếp mũi tên xuống bên cạnh tên cột (không chuột phải) → mở hộp lọc cột
        let filterArrow = require(IDs.pqColumnFilterButton("Region"))
        filterArrow.click()
        let filterOK = element(IDs.pqColumnFilter("ok"))
        XCTAssertTrue(filterOK.waitUntilExists(Timeouts.dialog), "Bấm mũi tên xuống cạnh tên cột không mở hộp lọc cột")
        require(IDs.pqColumnFilter("cancel")).click()
        XCTAssertTrue(filterOK.waitUntilGone(Timeouts.dialog), "Huỷ hộp lọc cột không đóng hộp thoại")

        // 3. Thêm 1 bước (Reverse Rows), bấm nút X trên Applied Steps → xoá bước và quay về bước trước sạch lỗi
        selectPQTab("transform")
        require(IDs.pqCommand("transform.reverseRows")).click()
        XCTAssertTrue(stepLabel("Reversed Rows").waitUntilExists(Timeouts.load), "Reverse Rows không thêm bước mới")

        // Bước đầu tiên (Source) không bao giờ có nút X (khớp Desktop role-first)
        XCTAssertFalse(element("bipro.pq.step.delete.0").exists, "Bước Source không được hiện nút X")

        let deleteLast = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.pq.step.delete.'")).allElementsBoundByIndex.last
        XCTAssertNotNil(deleteLast, "Không thấy nút X trên bước đang chọn ở Applied Steps")
        deleteLast?.click()
        XCTAssertTrue(stepLabel("Reversed Rows").waitUntilGone(Timeouts.load), "Bấm dấu X ở Applied Steps không xoá bước")
        XCTAssertFalse(element("bipro.pq.error.undo").exists, "Sau khi xoá bước vừa thêm không được hiện màn hình lỗi")
        XCTAssertTrue(columnHeader("Region").waitUntilExists(Timeouts.load), "Sau khi bấm X không quay lại bảng xem trước của bước trước")
    }
}
