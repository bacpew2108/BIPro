// U-3 (docs/tasks/k1-review.md): nhấn chuột lên tiêu đề cột chọn cột ngay, với đúng Shift hay ⌘ đang giữ, nên phím bấm tiếp
// theo tác dụng lên đúng cột. Cử chỉ bấm của SwiftUI trên tiêu đề kéo được chỉ chạy vài trăm mili giây sau.
import AppKit
import SwiftUI
import Testing
@testable import BIPro

private final class OffscreenKeyWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
}

@MainActor
@Suite(.serialized) struct QueryEditorHeaderClickTests {
    private func settle(_ milliseconds: Int = 150) async { try? await Task.sleep(for: .milliseconds(milliseconds)) }

    private func openEditor() async throws -> (QueryEditorState, NSWindow) {
        _ = NSApplication.shared
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [
            QueryStep(name: "Source", expression: #"#table({"Alpha", "Bravo", "Charlie", "Delta"}, {{1, 2, 3, 4}})"#),
        ]), base: nil)
        await state.refresh()
        let window = OffscreenKeyWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 1400, height: 900),
                                        styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0   // AppKit có thể kéo cửa sổ về màn hình: giữ trong suốt để không nháy khi chạy test
        window.contentView = NSHostingView(rootView: QueryEditorWindow(state: state, existingTableNames: [], onApply: { _ in }, onClose: {}))
        window.orderFrontRegardless()
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        await settle(700)
        return (state, window)
    }

    private func close(_ window: NSWindow) {
        window.orderOut(nil)
        window.contentView = nil
    }

    private func view(identifier: String, in view: NSView) -> NSView? {
        if view.identifier?.rawValue == identifier { return view }
        return view.subviews.lazy.compactMap { self.view(identifier: identifier, in: $0) }.first
    }

    /// Chỉ nhấn xuống, chưa nhả: lựa chọn phải đổi ngay ở bước này.
    private func press(_ column: String, _ modifiers: NSEvent.ModifierFlags = [], in window: NSWindow) async throws {
        let content = try #require(window.contentView)
        let header = try #require(view(identifier: "pq-header-\(column)", in: content), "không thấy vùng bấm của cột \(column)")
        let center = header.convert(NSPoint(x: header.bounds.midX, y: header.bounds.midY), to: nil)
        NSApp.sendEvent(try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: center, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
        await settle()
    }

    private func pressDelete(in window: NSWindow, _ state: QueryEditorState) async throws {
        NSApp.sendEvent(try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: "\u{7F}", charactersIgnoringModifiers: "\u{7F}",
            isARepeat: false, keyCode: 51)))
        await settle()
        await state.refresh()
    }

    @Test(arguments: [
        ([("Bravo", false, false)], ["Alpha", "Charlie", "Delta"]),
        ([("Bravo", false, false), ("Delta", true, false)], ["Alpha"]),
        ([("Bravo", false, false), ("Delta", false, true)], ["Alpha", "Charlie"]),
    ])
    func pressingHeadersSelectsTheColumnsDeleteRemoves(presses: [(String, Bool, Bool)], remaining: [String]) async throws {
        let (state, window) = try await openEditor()
        defer { close(window) }
        for (column, shift, command) in presses {
            var modifiers: NSEvent.ModifierFlags = []
            if shift { modifiers.insert(.shift) }
            if command { modifiers.insert(.command) }
            try await press(column, modifiers, in: window)
        }
        try await pressDelete(in: window, state)
        #expect(state.preview?.columns.map(\.name) == remaining)
    }

    /// Cú nhấn vào ô dữ liệu bên dưới một tiêu đề không được chọn cột đó.
    @Test func pressingBelowAHeaderDoesNotSelectItsColumn() async throws {
        let (state, window) = try await openEditor()
        defer { close(window) }
        try await press("Bravo", in: window)
        let content = try #require(window.contentView)
        let header = try #require(view(identifier: "pq-header-Delta", in: content))
        var below = header.convert(NSPoint(x: header.bounds.midX, y: header.bounds.midY), to: nil)
        below.y -= 120
        NSApp.sendEvent(try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: below, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
        await settle()
        try await press("Charlie", .shift, in: window)
        try await pressDelete(in: window, state)
        #expect(state.preview?.columns.map(\.name) == ["Alpha", "Delta"])
    }

    /// Vai trò của mọi phần tử trợ năng mang chữ `name` (nhãn hoặc giá trị).
    private func accessibilityRoles(of name: String, under element: AnyObject, depth: Int = 0) -> [String] {
        guard depth < 40 else { return [] }
        func read(_ key: String) -> Any? {
            element.responds(to: NSSelectorFromString(key)) ? element.value(forKey: key) : nil
        }
        var roles: [String] = []
        if [read("accessibilityLabel") as? String, read("accessibilityValue") as? String].contains(name) {
            roles.append(read("accessibilityRole") as? String ?? "")
        }
        for child in read("accessibilityChildren") as? [AnyObject] ?? [] {
            roles += accessibilityRoles(of: name, under: child, depth: depth + 1)
        }
        return roles
    }

    /// VoiceOver và UI test đọc tên cột là một chữ riêng; tiêu đề không được gộp thành một nút.
    @Test func columnNamesStayTextsForAccessibility() async throws {
        _ = NSApplication.shared
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        let (_, window) = try await openEditor()
        defer { close(window) }
        let content = try #require(window.contentView)
        for name in ["Alpha", "Bravo", "Charlie", "Delta"] {
            let roles = accessibilityRoles(of: name, under: content)
            #expect(roles.contains(NSAccessibility.Role.staticText.rawValue), "\(name): \(roles)")
        }
    }

    @Test func pressingOutsideTheHeadersLeavesColumnsAlone() async throws {
        let (state, window) = try await openEditor()
        defer { close(window) }
        try await press("Bravo", in: window)
        NSApp.sendEvent(try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: NSPoint(x: 2, y: 2), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
        await settle()
        try await pressDelete(in: window, state)
        #expect(state.preview?.columns.map(\.name) == ["Alpha", "Bravo", "Charlie", "Delta"])
    }
}
