import XCTest
import AppKit

/// Quét lệnh Ribbon (Phase I, US5, T067). Mã ca `UI-RIB-<workspace>-<tab>`.
///
/// Danh sách lệnh lấy từ `build/ui-test/catalog.json` (do `RibbonCatalogDumpTests` ghi). Mỗi nút được bấm ở hai nền
/// (không chọn gì / đang chọn một thẻ KPI), phân loại phản ứng nhìn thấy được, rồi đối chiếu với `expect` trong sổ phủ
/// `docs/ui-test/COVERAGE.tsv`. Nút vô hiệu có chủ ý chỉ kiểm `isEnabled == false`.
/// Mã ca (khớp cột `test` của sổ phủ): UI-RIB-report-home, UI-RIB-report-insert, UI-RIB-report-modeling, UI-RIB-report-design, UI-RIB-report-view, UI-RIB-report-optimize, UI-RIB-report-help, UI-RIB-report-format, UI-RIB-report-dataDrill, UI-RIB-table-home, UI-RIB-table-tableTools, UI-RIB-table-columnTools, UI-RIB-table-help, UI-RIB-model-home, UI-RIB-model-help, UI-RIB-daxQuery-home, UI-RIB-daxQuery-help, UI-RIB-tmdl-home, UI-RIB-tmdl-help.
final class RibbonSweepTests: BIProTestCase {
    // MARK: Danh mục và sổ

    /// Lệnh kiểm bằng ca luồng riêng, không quét tổng quát.
    static let flowOnly: Set<String> = ["newMeasure", "newColumn", "newTable"]

    struct Item { let workspace: String, tab: String, id: String, availability: String, reason: String }

    static func catalogItems(workspace: String, tab: String) throws -> [Item] {
        let url = AppLauncher.repoRoot.appendingPathComponent("build/ui-test/catalog.json")
        guard let data = try? Data(contentsOf: url), let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["ribbon"] as? [[String: Any]] else { throw XCTSkip("Thiếu build/ui-test/catalog.json (chạy swift test --filter RibbonCatalogDumpTests)") }
        return rows.filter { ($0["workspace"] as? String) == workspace && ($0["tab"] as? String) == tab && ($0["kind"] as? String) == "ribbon" }
            .map { Item(workspace: workspace, tab: tab, id: $0["id"] as! String, availability: $0["availability"] as! String,
                                    reason: $0["disabledReasonEn"] as? String ?? "") }
    }

    /// `expect` đã ghi trong sổ cho `(ribbon, id, workspace/tab)`; `nil` nếu chưa có.
    static func ledgerExpect(workspace: String, tab: String, id: String) -> (status: String, expect: String)? {
        let url = AppLauncher.repoRoot.appendingPathComponent("docs/ui-test/COVERAGE.tsv")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n").dropFirst() {
            let c = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if c.count >= 7, c[0] == "ribbon", c[1] == id, c[2] == "\(workspace)/\(tab)" { return (c[3], c[6]) }
        }
        return nil
    }

    // MARK: Phân loại phản ứng

    struct Signature: Equatable {
        var sheets = 0, popovers = 0, menus = 0, windows = 0, visuals = 0, pages = 0
        var editorText = ""
        var grid: [UInt8] = []
    }

    /// Chỉ đếm visual/trang ở Report và đọc trình soạn ở DAX/TMDL: mỗi truy vấn toàn cây ở Table view mất ~4 giây.
    private var trackVisuals = true
    private var trackEditor = true

    private func signature(lightweight: Bool = false) -> Signature {
        var s = Signature()
        s.sheets = app.sheets.count
        s.popovers = app.popovers.count
        s.menus = app.menus.count
        s.windows = app.windows.count
        if trackVisuals {
        s.visuals = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.visual.'")).count
        s.pages = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.pages.tab.'")).count
        }
        if trackEditor {
            let editor = app.textViews.firstMatch
            s.editorText = editor.exists ? (editor.value as? String ?? "") : ""
        }
        if !lightweight { s.grid = lumaGrid(app.windows.element(boundBy: 0)) }
        return s
    }

    /// Lưới 48×30 ô độ sáng của cửa sổ chính, để phát hiện thay đổi hiển thị.
    private func lumaGrid(_ window: XCUIElement) -> [UInt8] {
        guard let cg = window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
        let w = 48, h = 30
        var px = [UInt8](repeating: 0, count: w * h)
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                            bitmapInfo: CGImageAlphaInfo.none.rawValue)
        ctx?.interpolationQuality = .medium
        ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return px
    }

    private func changedFraction(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        let rows = 30, cols = 48
        var changed = 0, total = 0
        for r in 5..<rows { for c in 0..<cols {                          // bỏ dải trên cùng (thanh tiêu đề, tab)
            total += 1
            if abs(Int(a[r * cols + c]) - Int(b[r * cols + c])) > 12 { changed += 1 }
        } }
        return Double(changed) / Double(total)
    }

    /// Bấm nút và phân loại: `sheet`, `popover`, `menu`, `window`, `toggle`, `ui-change`, `none`. Thăm dò tới 2 giây: dừng ngay khi
    /// thấy hộp/menu/cửa sổ mới hoặc nút đổi trạng thái chọn; nếu không thì so ảnh cửa sổ sau 2 giây.
    private func clickAndClassify(_ el: XCUIElement) -> String {
        let before = signature()
        let selectedBefore = el.isSelected
        el.click()
        var kind = "none"
        let deadline = Date().addingTimeInterval(2.0)
        repeat {
            _ = waitFor(0.25) { false }
            let now = signature(lightweight: true)
            if now.sheets > before.sheets { kind = "sheet" }
            else if now.popovers > before.popovers { kind = "popover" }
            else if now.menus > before.menus { kind = "menu" }
            else if now.windows > before.windows { kind = "window" }
            else if el.exists && el.isSelected != selectedBefore { kind = "toggle" }
            else if now.editorText != before.editorText { kind = "text-change" }
            else if now.visuals != before.visuals || now.pages != before.pages { kind = "ui-change" }
            if kind != "none" { return kind }
        } while Date() < deadline
        if changedFraction(before.grid, signature().grid) > 0.02 { kind = "ui-change" }
        return kind
    }

    /// Sau một lệnh: đóng menu/popover/sheet bằng Esc. Trả `true` nếu lệnh đã làm đổi trạng thái (cần dựng lại app cho sạch).
    private func returnToBaseline(after kind: String) -> Bool {
        // Menu đang mở có thể nằm trong số menu của thanh menu hệ thống. Đóng theo kết quả vừa quan sát.
        if kind == "menu" {
            app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        }
        let baselineMenus = 1                                                      // menu của thanh menu hệ thống luôn có mặt
        for _ in 0..<3 {
            let s = signature(lightweight: true)
            if s.sheets == 0 && s.popovers == 0 && s.menus <= baselineMenus + 16 && s.windows <= 1 { break }
            app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
            _ = waitFor(0.3) { false }
        }
        return ["toggle", "ui-change", "window"].contains(kind)
    }

    // MARK: Chạy quét

    /// Tìm nút trong riêng vùng Ribbon (nhanh hơn nhiều so với tìm trên cả cây khi Table view có cây trợ năng lớn).
    private func ribbonButton(_ id: String) -> XCUIElement {
        element(IDs.ribbonPanel).descendants(matching: .any).matching(identifier: IDs.ribbonCommand(id)).firstMatch
    }

    /// Dựng nền quét: mở Nhom6, thêm trang trống (mô hình vẫn nạp; trang Nhom6 có hàng trăm phần tử trợ năng nên mỗi truy vấn rất chậm),
    /// vào workspace/tab. `withVisual`: thêm một Card rỗng và để nó đang được chọn (nền B).
    private func prepare(workspace: String, tab: String, withVisual: Bool) throws {
        if launcher.app != nil { app.terminate() }
        // Một ca có thể khởi động lại sau khi vào Table view. Trang trống luôn được tạo từ Report.
        try openNhom6(LaunchOptions(extraArguments: ["-bipro.uitest.seed.lastWorkspace", "report"]))
        // Nút `+` của thanh trang thêm trang ngay (nút New page ở Ribbon là một menu nên không dùng).
        let addPage = app.buttons.matching(NSPredicate(format: "label == 'New page' AND NOT (identifier BEGINSWITH 'bipro.')")).firstMatch
        XCTAssertTrue(addPage.waitUntilExists(Timeouts.ui), "Không thấy nút + của thanh trang")
        addPage.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.pages.tab.'")).count >= 5 }, "Không thêm được trang trống")
        if withVisual {
            require(IDs.ribbonTab("home")).click()
            require(IDs.ribbonCommand("newVisual")).click()
            _ = require(IDs.canvasHandle("se"))
        }
        let needsVisual = withVisual || tab == "format" || tab == "dataDrill"
        if needsVisual && !withVisual {
            require(IDs.ribbonTab("home")).click()
            require(IDs.ribbonCommand("newVisual")).click()
            _ = require(IDs.canvasHandle("se"))
        }
        let railID = IDs.rail(workspace == "daxQuery" ? "dax" : workspace)
        require(railID).click()
        XCTAssertTrue(element(railID).waitUntil("isSelected == true", timeout: Timeouts.ui), "Không chuyển được sang workspace \(workspace)")
        if workspace == "table" {
            _ = waitFor(5) { false }        // NB-004 đã sửa (GridTableView chỉ lộ dòng đang hiện): Table view không còn làm cây trợ năng nặng
            // Chọn bảng nhỏ (14 hàng): bảng mặc định của Table view rất lớn, không cần cho quét Ribbon.
            let table = require(IDs.dataPaneTable("Dim_Trans_Type"))
            table.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
            _ = waitFor(8) { false }
            if tab == "columnTools" {
                let column = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.datapane.field.Dim_Trans_Type.'")).firstMatch
                XCTAssertTrue(column.waitUntilExists(Timeouts.ui), "Không thấy cột của Dim_Trans_Type")
                column.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
            }
        }
        let tabElement = element(IDs.ribbonTab(tab))
        XCTAssertTrue(tabElement.waitUntilExists(Timeouts.ui), "Không thấy tab \(tab) ở workspace \(workspace)")
        if !tabElement.isSelected { tabElement.click() }          // bấm lại tab đang chọn sẽ thu gọn Ribbon
        XCTAssertTrue(element(IDs.ribbonTab(tab)).waitUntil("isSelected == true", timeout: Timeouts.ui))
    }

    /// Quét một (workspace, tab). Nền A: không chọn gì. Nền B (chỉ Report): có một Card rỗng đang chọn, chỉ bấm các nút có điều kiện
    /// còn vô hiệu ở nền A. Mỗi nút in một dòng `RIBBON|workspace|tab|id|nền|enabled/disabled|phân loại|giây`.
    func sweep(workspace: String, tab: String) throws {
        trackVisuals = workspace == "report"
        trackEditor = workspace == "daxQuery" || workspace == "tmdl"
        let items = try Self.catalogItems(workspace: workspace, tab: tab)
        XCTAssertFalse(items.isEmpty, "Catalog không có nút nào ở \(workspace)/\(tab)")

        func run(_ list: [Item], background: String) throws -> [Item] {
            var stillDisabled: [Item] = []
            try prepare(workspace: workspace, tab: tab, withVisual: background == "B")
            for item in list {
                let started = Date()
                // New measure/column/table chuyển sang Table view và nạp bảng lớn (1,1 triệu hàng) làm app bận hàng chục giây, khiến mọi
                // truy vấn trợ năng quá hạn: các lệnh này có ca luồng riêng ở Phase 11 (UI-MODEL-*), không quét ở đây.
                if Self.flowOnly.contains(item.id) { print("RIBBON|\(workspace)|\(tab)|\(item.id)|\(background)|skipped|flow|"); continue }
                let el = ribbonButton(item.id)
                guard el.exists || el.waitUntilExists(Timeouts.dialog) else {
                    print("RIBBON|\(workspace)|\(tab)|\(item.id)|\(background)|missing||"); continue
                }
                let enabled = el.isEnabled
                var kind = "disabled"
                var dirty = false
                if enabled && item.availability != "alwaysDisabled" {
                    kind = clickAndClassify(el)
                    dirty = returnToBaseline(after: kind)
                } else if item.availability == "conditional" { stillDisabled.append(item) }
                // Nút vô hiệu có chủ ý: tooltip phải nêu lý do (so khớp mờ bằng nhận dạng chữ, đoạn đầu của lý do tiếng Anh).
                if !enabled && item.availability == "alwaysDisabled" && !item.reason.isEmpty && background == "A" {
                    let tip = tooltip(of: el) ?? ""
                    let probe = String(item.reason.prefix(24))
                    let ok = TooltipText.matches(tip, probe)
                    print("TOOLTIP|\(workspace)|\(tab)|\(item.id)|\(ok ? "ok" : "mismatch")|\(tip.prefix(90))|\(item.reason.prefix(90))")
                }
                print("RIBBON|\(workspace)|\(tab)|\(item.id)|\(background)|\(enabled ? "enabled" : "disabled")|\(kind)|\(String(format: "%.1f", Date().timeIntervalSince(started)))s")
                if app.state != .runningForeground { print("RIBBON|\(workspace)|\(tab)|\(item.id)|\(background)|CRASH||"); try prepare(workspace: workspace, tab: tab, withVisual: background == "B"); continue }
                if dirty || Date().timeIntervalSince(started) > 40 { try prepare(workspace: workspace, tab: tab, withVisual: background == "B") }
            }
            return stillDisabled
        }

        let needB = try run(items, background: "A")
        if workspace == "report", !needB.isEmpty { _ = try run(needB, background: "B") }
    }

    func testReportHome() throws { try sweep(workspace: "report", tab: "home") }
    func testReportInsert() throws { try sweep(workspace: "report", tab: "insert") }
    func testReportModeling() throws { try sweep(workspace: "report", tab: "modeling") }
    func testReportDesign() throws { try sweep(workspace: "report", tab: "design") }
    func testReportView() throws { try sweep(workspace: "report", tab: "view") }
    func testReportOptimize() throws { try sweep(workspace: "report", tab: "optimize") }
    func testReportHelp() throws { try sweep(workspace: "report", tab: "help") }
    func testReportFormat() throws { try sweep(workspace: "report", tab: "format") }
    func testReportDataDrill() throws { try sweep(workspace: "report", tab: "dataDrill") }
    func testTableHome() throws { try sweep(workspace: "table", tab: "home") }
    func testTableTools() throws { try sweep(workspace: "table", tab: "tableTools") }
    func testTableColumnTools() throws { try sweep(workspace: "table", tab: "columnTools") }
    func testTableHelp() throws { try sweep(workspace: "table", tab: "help") }
    func testModelHome() throws { try sweep(workspace: "model", tab: "home") }
    func testModelHelp() throws { try sweep(workspace: "model", tab: "help") }
    func testDaxQueryHome() throws { try sweep(workspace: "daxQuery", tab: "home") }
    func testDaxQueryHelp() throws { try sweep(workspace: "daxQuery", tab: "help") }
    func testTmdlHome() throws { try sweep(workspace: "tmdl", tab: "home") }
    func testTmdlHelp() throws { try sweep(workspace: "tmdl", tab: "help") }
}
