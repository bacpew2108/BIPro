import XCTest

/// Kiểm thử XCUITest end-to-end trên `build/BI Pro.app` (0.5 Beta) cho Phase P (Hướng A–D):
/// - Hướng B: Options Dialog mở khoá mục #14/22 DirectQuery; DAX Query View có nút Format (`AXID.daxFormat`); Performance Analyzer có Export JSON.
/// - Hướng C: Backstage Export có PowerPoint (.pptx) (`AXID.export("pptx")`).
final class PhasePCompletionTests: BIProTestCase {
    func testBackstageExportShowsPowerPointPPTX() {
        openBlankReport()
        require(IDs.ribbonTab("file")).click()
        require(IDs.backstageItem("export")).click()
        let pptxCard = element(IDs.export("pptx"))
        XCTAssertTrue(pptxCard.waitUntilExists(Timeouts.ui), "Thiếu tuỳ chọn Export PowerPoint (.pptx)")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// UI-P-001: Options mở khoá DirectQuery (#14/22) và DAX Query View có nút Format (`⇧⌥F`, `AXID.daxFormat`).
    func testOptionsDialogUnlocksDirectQueryAndDAXViewHasFormatButton() {
        openBlankReport()
        openBackstage()
        require(IDs.backstageItem("options")).click()
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Configure data load'")).firstMatch
        XCTAssertTrue(card.waitUntilExists(Timeouts.ui))
        card.click()
        XCTAssertTrue(require(IDs.optionsSection("global.directQuery")).isEnabled, "Mục DirectQuery (#14/22) phải được bật")
        require(IDs.dialog("options", "cancel")).click()

        require(IDs.rail("dax")).click()
        let formatBtn = element(IDs.daxFormat)
        XCTAssertTrue(formatBtn.waitUntilExists(Timeouts.ui), "Thiếu nút Format DAX trong DAX Query View")
        XCTAssertTrue(formatBtn.isEnabled)
    }

    // MARK: Đợt 022 — custom visual từ tệp (T031)

    static let probeGUID = "biproProbe39C6EF64846D483990E134FAF1AE1D60"

    private func openMoreVisualsFromFile() {
        let tab = require(IDs.ribbonTab("home"))
        if !tab.isSelected { tab.click() }
        var more = element(IDs.ribbonCommand("moreVisuals"))
        if !more.waitUntilExists(Timeouts.quick) {
            tab.click()
            more = require(IDs.ribbonCommand("moreVisuals"))
        }
        more.click()
        require(IDs.moreVisualsFromFile).click()
    }

    /// UI-P2-001: More visuals ▸ From my files → cảnh báo; Cancel không đổi gì; Import → "Import successful" → hàng visual tuỳ biến
    /// → bấm → khung custom visual trên trang; nhập lại cùng gói → "Visual already exists" (Cancel/Update).
    func testImportCustomVisualFromFile() throws {
        let pbiviz = try Fixtures.phaseP("pbiviz/biproProbe.pbiviz", in: launcher.workDir)
        var options = LaunchOptions()
        options.environment["BIPRO_UITEST_PBIVIZ"] = pbiviz.path
        openBlankReport(options)

        openMoreVisualsFromFile()
        require(IDs.cvCaution("cancel")).click()
        XCTAssertFalse(element(IDs.visCustom(Self.probeGUID)).waitUntilExists(Timeouts.quick), "Cancel không được nhập gói")

        openMoreVisualsFromFile()
        require(IDs.cvCaution("import")).click()
        let success = require(IDs.cvImportSuccess, timeout: Timeouts.load)
        success.buttons["OK"].firstMatch.click()

        require(IDs.visCustom(Self.probeGUID)).click()
        // Khung visual của canvas bọc ngoài khung custom visual nên mã `bipro.cv.host` có thể bị mã ngoài che; lần đầu khung hiện
        // lời hỏi tin cậy (nút `bipro.cv.host.trust`).
        let host = element(IDs.cvHost()), trust = element(IDs.cvHost("trust"))
        let deadline = Date().addingTimeInterval(Timeouts.load)
        while !host.exists && !trust.exists && Date() < deadline { _ = trust.waitUntilExists(1) }
        XCTAssertTrue(host.exists || trust.exists, "Thiếu khung custom visual trên trang")

        // Nhập lại cùng gói (T067, như Desktop 2.160): hộp "Visual already exists"; Cancel không nhập, Update thì báo thành công.
        openMoreVisualsFromFile()
        require(IDs.cvCaution("import")).click()
        require(IDs.cvReimport("cancel"), timeout: Timeouts.load).click()
        XCTAssertFalse(element(IDs.cvImportSuccess).waitUntilExists(Timeouts.quick), "Cancel không được nhập lại gói")
        openMoreVisualsFromFile()
        require(IDs.cvCaution("import")).click()
        require(IDs.cvReimport("update"), timeout: Timeouts.load).click()
        require(IDs.cvImportSuccess, timeout: Timeouts.load).buttons["OK"].firstMatch.click()
    }

    // MARK: Đợt 022 — dự án .pbip (T046)

    /// UI-P2-002: mở `.pbip` (bản chép) → sửa `page.json` từ ngoài → banner thay đổi ngoài → Áp dụng → tab trang có tên mới.
    func testPBIPExternalChangeBannerApplies() throws {
        let folder = try Fixtures.phaseP("vm/pbip-desktop", in: launcher.workDir)
        var options = LaunchOptions()
        options.openFile = folder.appendingPathComponent("cvproj.pbip")
        launchApp(options)
        _ = require(IDs.windowMain, timeout: Timeouts.load)
        let pageID = "2b830d99f17c7f1c7d9b"
        let tab = require(IDs.pageTab(pageID), timeout: Timeouts.load)
        XCTAssertFalse(element(IDs.pbipReloadBanner).waitUntilExists(Timeouts.quick), "Banner không được hiện khi chưa có thay đổi ngoài")

        let page = folder.appendingPathComponent("cvproj.Report/definition/pages/\(pageID)/page.json")
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: page)) as? [String: Any])
        object["displayName"] = "Sửa ngoài UI"
        try JSONSerialization.data(withJSONObject: object).write(to: page)

        XCTAssertTrue(element(IDs.pbipReloadBanner).waitUntilExists(10), "Banner thay đổi ngoài phải hiện trong 10 s (SC-006)")
        require(IDs.pbipReloadBannerApply).click()
        let renamed = element(IDs.pageTab(pageID))
        XCTAssertTrue(renamed.waitUntilExists(Timeouts.load))
        // Chỉ hỏi trong tab trang: quét cả cửa sổ (có WebView của custom visual) làm truy vấn XCUITest hết giờ.
        let named = NSPredicate(format: "label CONTAINS 'Sửa ngoài UI' OR value CONTAINS 'Sửa ngoài UI'")
        let hasName = renamed.label.contains("Sửa ngoài UI")
            || renamed.staticTexts.matching(named).firstMatch.waitUntilExists(Timeouts.ui)
        XCTAssertTrue(hasName, "Tab trang chưa có tên mới (label: \(renamed.label))")
        XCTAssertFalse(element(IDs.pbipReloadBanner).exists, "Banner phải tắt sau khi áp dụng")
        _ = tab
    }

    // MARK: Đợt 022 — mẫu .pbit (T055)

    /// UI-P2-003: mở `.pbit` → hộp tham số; `pRegion` trống (không "null"); Cancel không mở tài liệu; chọn 200 + North → Load → Data pane có 3 bảng.
    func testPBITParameterPromptLoads() throws {
        let pbit = try Fixtures.phaseP("vm/dot4-desktop.pbit", in: launcher.workDir)
        var options = LaunchOptions()
        options.openFile = pbit
        launchApp(options)
        _ = require(IDs.pbitParameterPrompt, timeout: Timeouts.load)
        let region = require(IDs.pbitParameter("pRegion"))
        let regionField = region.textFields.firstMatch.exists ? region.textFields.firstMatch : region
        XCTAssertNotEqual(regionField.value as? String, "null", "pRegion phải trống, không phải \"null\"")
        require(IDs.pbitParameterCancel).click()
        XCTAssertFalse(element(IDs.windowMain).waitUntilExists(Timeouts.quick), "Cancel không được mở tài liệu")

        launchApp(options)
        _ = require(IDs.pbitParameterPrompt, timeout: Timeouts.load)
        let amount = require(IDs.pbitParameter("pMinAmount"))
        (amount.popUpButtons.firstMatch.exists ? amount.popUpButtons.firstMatch : amount).click()
        let item = app.menuItems["200"].firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Không thấy giá trị 200 trong danh sách pMinAmount")
        item.click()
        let field = require(IDs.pbitParameter("pRegion"))
        let input = field.textFields.firstMatch.exists ? field.textFields.firstMatch : field
        input.click()
        input.typeText("North")
        require(IDs.pbitParameterLoad).click()
        _ = require(IDs.windowMain, timeout: Timeouts.load)
        // Mẫu dot4 của Desktop không có visual: kiểm 3 bảng đã nạp trong Data pane.
        for table in ["T_ParamFiltered", "T_EnteredData", "T_ParamScaled"] {
            XCTAssertTrue(element(IDs.dataPaneTable(table)).waitUntilExists(Timeouts.load), "Data pane thiếu bảng \(table) sau khi Load")
        }
    }

    /// UI-P2-004: dự án `.pbip` thiếu thư mục mô hình → cửa sổ báo lỗi có tên thư mục thiếu, không sập.
    func testBrokenPBIPShowsOpenError() throws {
        let folder = try Fixtures.phaseP("vm/pbip-desktop", in: launcher.workDir)
        try FileManager.default.removeItem(at: folder.appendingPathComponent("cvproj.SemanticModel"))
        var options = LaunchOptions()
        options.openFile = folder.appendingPathComponent("cvproj.pbip")
        launchApp(options)
        _ = require(IDs.pbipOpenError, timeout: Timeouts.load)
        // Tìm chữ trên cả app (truy vấn con của khung lỗi dễ mất dấu khi SwiftUI dựng lại cây trợ năng).
        let named = NSPredicate(format: "label CONTAINS 'cvproj.SemanticModel' OR value CONTAINS 'cvproj.SemanticModel'")
        XCTAssertTrue(app.staticTexts.matching(named).firstMatch.waitUntilExists(Timeouts.ui), "Lỗi phải nêu thư mục mô hình thiếu")
        XCTAssertEqual(app.state, .runningForeground)
    }
}

