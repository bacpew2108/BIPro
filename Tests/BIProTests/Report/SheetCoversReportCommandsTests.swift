// G-8: lệnh menu của báo cáo (⌘Z, ⌘C, ⌘V, ⌘D…) không được chạy khi một hộp dạng sheet đang che báo cáo.
import AppKit
import Testing
@testable import BIPro

@MainActor
@Suite struct SheetCoversReportCommandsTests {
    private final class FakeWindow: NSWindow {
        var fakeSheetParent: NSWindow?
        var fakeAttachedSheet: NSWindow?
        var fakeParent: NSWindow?
        override var sheetParent: NSWindow? { fakeSheetParent }
        override var attachedSheet: NSWindow? { fakeAttachedSheet }
        override var parent: NSWindow? {
            get { fakeParent }
            set { fakeParent = newValue }
        }
    }

    private func window() -> FakeWindow {
        let window = FakeWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test func plainDocumentWindowIsNotCovered() {
        #expect(!EditCommands.isCoveredBySheet(window()))
        #expect(!EditCommands.isCoveredBySheet(nil))
    }

    @Test func sheetAndTheWindowUnderItAreCovered() {
        let document = window(), sheet = window()
        sheet.fakeSheetParent = document
        document.fakeAttachedSheet = sheet
        #expect(EditCommands.isCoveredBySheet(sheet))
        #expect(EditCommands.isCoveredBySheet(document))
    }

    /// Cửa sổ con của sheet (popover, menu thả) vẫn thuộc sheet đó.
    @Test func childWindowOfASheetIsCovered() {
        let document = window(), sheet = window(), popover = window()
        sheet.fakeSheetParent = document
        popover.fakeParent = sheet
        #expect(EditCommands.isCoveredBySheet(popover))
    }
}
