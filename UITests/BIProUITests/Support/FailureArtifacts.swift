import XCTest

/// Lớp cơ sở cho mọi ca UI test của BI Pro: mở app trên suite cô lập, tìm phần tử theo mã định danh,
/// và khi trượt thì đính kèm ảnh chụp cửa sổ cùng tên phần tử không tìm thấy (FR-006, SC-008).
class BIProTestCase: XCTestCase {
    private(set) var launcher: AppLauncher!
    private var missingIDs: [String] = []

    var app: XCUIApplication { launcher.app! }

    override func setUpWithError() throws {
        continueAfterFailure = false
        launcher = try AppLauncher()
    }

    /// Mở app với tuỳ chọn; trả `XCUIApplication`.
    @discardableResult
    func launchApp(_ options: LaunchOptions = LaunchOptions()) -> XCUIApplication {
        launcher.launch(options)
    }

    /// Phần tử theo mã định danh (`bipro.<khu-vực>.<tên>`, xem `contracts/accessibility-identifiers.md`).
    func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Chờ phần tử có mã `id` xuất hiện; nếu không, ghi tên phần tử và liệt kê vài mã đang có để dễ chẩn đoán.
    @discardableResult
    func require(_ id: String, timeout: TimeInterval = Timeouts.ui, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let el = element(id)
        if !el.waitForExistence(timeout: timeout) {
            missingIDs.append(id)
            let present = app.descendants(matching: .any).allElementsBoundByIndex.prefix(400)
                .map { $0.identifier }.filter { $0.hasPrefix("bipro.") }
            XCTFail("Không tìm thấy phần tử `\(id)` sau \(Int(timeout)) s. Mã bipro.* đang có: \(Array(Set(present)).sorted().prefix(40))",
                    file: file, line: line)
        }
        return el
    }

    override func tearDownWithError() throws {
        let failed = (testRun?.failureCount ?? 0) > 0
        if failed, let app = launcher.app {
            let shot = app.windows.firstMatch.screenshot()
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = "Cửa sổ lúc trượt"
            attachment.lifetime = .keepAlways
            add(attachment)
            let name = name.replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
            let png = launcher.workDir.appendingPathComponent("failure-\(name).png")
            try? shot.pngRepresentation.write(to: png)
            // Runner là sandbox, không ghi được vào repo: in đường dẫn để `scripts/ui-test.sh` gom ảnh về `build/ui-test/`.
            print("BIPRO_ARTIFACT \(png.path)")
            if !missingIDs.isEmpty {
                let note = XCTAttachment(string: "Phần tử không tìm thấy: \(missingIDs.joined(separator: ", "))")
                note.lifetime = .keepAlways
                add(note)
            }
        }
        launcher.shutdown(keepArtifacts: failed)
    }
}
