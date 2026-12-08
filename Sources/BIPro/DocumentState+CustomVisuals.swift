// Đợt 022 (T027, QUAN-SAT §1.1–1.3): nhập custom visual từ tệp `.pbiviz` như Power BI Desktop 2.160.
// - "More visuals ▸ From my files": hộp "Caution: Import custom visual" (ô "Don't show this dialog again", Import/Cancel),
//   rồi hộp chọn tệp `.pbiviz` (`vm/01-caution-import-custom-visual.png`).
// - Gói cùng guid đã có: hộp "Visual already exists — The report already contains a copy of this visual version <cũ>. Do you want
//   to update this visual to version <mới>?" (Update/Cancel) rồi mới thay (T067, `gate/pbiviz-reimport-desktop.png`).
// - Thành công: "Import successful — The visual was successfully imported into this report." (`vm/02-import-successful.png`).
// - Visual mới 300×300, `visualType = guid`; gói vào tệp ở lần lưu tới.
import AppKit
import PBIXKit
import UniformTypeIdentifiers

extension DocumentState {
    /// Biến môi trường cho UI test: đường dẫn `.pbiviz` thay hộp chọn tệp (T031).
    static let uiTestPBIVizPathKey = "BIPRO_UITEST_PBIVIZ"

    /// Cảnh báo (trừ khi đã chọn không hiện lại) → chọn tệp → nhập.
    func beginImportCustomVisual() {
        if let blocker = visualEditingBlocker { layout.noteFieldRefusal(blocker); return }
        if !AppPreferences.shared.skipCustomVisualCaution {
            let alert = NSAlert()
            alert.messageText = bi("Thận trọng: Nhập custom visual", "Caution: Import custom visual")
            alert.informativeText = bi(
                "Custom visual không do Microsoft cung cấp và có thể có rủi ro bảo mật hoặc quyền riêng tư. Chỉ nhập custom visual khi bạn tin cậy tác giả và nguồn của nó.",
                "Custom visuals aren't provided by Microsoft and could contain security or privacy risks. Only import a custom visual if you trust its author and source.")
            alert.alertStyle = .warning
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = bi("Không hiện lại hộp này", "Don't show this dialog again")
            alert.suppressionButton?.setAccessibilityIdentifier(AXID.cvCaution("dontShow"))
            alert.addButton(withTitle: bi("Nhập", "Import")).setAccessibilityIdentifier(AXID.cvCaution("import"))
            alert.addButton(withTitle: bi("Huỷ", "Cancel")).setAccessibilityIdentifier(AXID.cvCaution("cancel"))
            alert.window.setAccessibilityIdentifier(AXID.cvCaution())
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            if alert.suppressionButton?.state == .on { AppPreferences.shared.skipCustomVisualCaution = true }
        }
        let url: URL
        if let path = ProcessInfo.processInfo.environment[Self.uiTestPBIVizPathKey], !path.isEmpty {
            url = URL(fileURLWithPath: path)
        } else {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [UTType(filenameExtension: "pbiviz") ?? .data]
            panel.allowsMultipleSelection = false
            panel.canChooseDirectories = false
            guard panel.runModal() == .OK, let chosen = panel.url else { return }
            url = chosen
        }
        do {
            let package = try PBIVizReader.read(url: url)
            if let current = layout.existingCustomVisualVersion(guid: package.guid) {
                let ask = NSAlert()
                ask.messageText = bi("Visual đã có", "Visual already exists")
                ask.informativeText = bi(
                    "Báo cáo đã có một bản của visual này, phiên bản \(current). Bạn có muốn cập nhật visual này lên phiên bản \(package.version)?",
                    "The report already contains a copy of this visual version \(current). Do you want to update this visual to version \(package.version)?")
                ask.addButton(withTitle: bi("Cập nhật", "Update")).setAccessibilityIdentifier(AXID.cvReimport("update"))
                ask.addButton(withTitle: bi("Huỷ", "Cancel")).setAccessibilityIdentifier(AXID.cvReimport("cancel"))
                ask.window.setAccessibilityIdentifier(AXID.cvReimport())
                guard ask.runModal() == .alertFirstButtonReturn else { return }
            }
            applyImportedCustomVisual(package)
            let done = NSAlert()
            done.messageText = bi("Nhập thành công", "Import successful")
            done.informativeText = bi("Visual đã được nhập vào báo cáo này.", "The visual was successfully imported into this report.")
            done.addButton(withTitle: "OK")
            done.window.setAccessibilityIdentifier(AXID.cvImportSuccess)
            done.runModal()
        } catch {
            _ = Alerts.ask(bi("Không nhập được custom visual", "Couldn't import the custom visual"),
                           (error as? PBIVizError)?.description ?? error.localizedDescription, buttons: [tr(.close)], style: .warning)
        }
    }

    /// Đọc gói, đưa vào phiên (để chèn, và ghi vào tệp ở lần lưu tới). Nhập lại cùng guid thì gói mới thay gói cũ (Desktop: sau khi người dùng
    /// chọn Update) và mọi visual đang dùng nó tạo lại host với JS mới (khung host khởi động lại khi byte gói đổi).
    @discardableResult
    func importCustomVisual(from url: URL) throws -> PBIVizPackage {
        let package = try PBIVizReader.read(url: url)
        applyImportedCustomVisual(package)
        return package
    }

    private func applyImportedCustomVisual(_ package: PBIVizPackage) {
        layout.importCustomVisual(package)
        customVisuals[package.guid] = package
    }

    /// Chèn visual của gói `guid` vào trang đang mở và chọn nó.
    @discardableResult
    func insertCustomVisual(guid: String) -> String? {
        if let blocker = visualEditingBlocker { layout.noteFieldRefusal(blocker); return nil }
        guard let id = layout.insertCustomVisual(guid: guid, visibleRect: visibleRect) else { return nil }
        visualID = id
        return id
    }
}
