import AppKit
import SwiftUI

/// Tổ hợp phím bổ trợ cho bộ định tuyến phím tắt Query Editor (K1R-B03, K2-B05).
public struct QueryEditorKeyModifiers: OptionSet, Sendable, Equatable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = QueryEditorKeyModifiers(rawValue: 1 << 0)
    public static let shift   = QueryEditorKeyModifiers(rawValue: 1 << 1)
    public static let option  = QueryEditorKeyModifiers(rawValue: 1 << 2)
    public static let control = QueryEditorKeyModifiers(rawValue: 1 << 3)

    init(nsFlags: NSEvent.ModifierFlags) {
        let relevant = nsFlags.intersection(.deviceIndependentFlagsMask)
        var result: QueryEditorKeyModifiers = []
        if relevant.contains(.command) { result.insert(.command) }
        if relevant.contains(.shift) { result.insert(.shift) }
        if relevant.contains(.option) { result.insert(.option) }
        if relevant.contains(.control) { result.insert(.control) }
        self = result
    }
}

public enum QueryEditorKey: Equatable, Sendable {
    case character(String)
    case delete
    case forwardDelete

    init?(event: NSEvent) {
        switch event.keyCode {
        case 51:
            self = .delete
        case 117:
            self = .forwardDelete
        default:
            guard let chars = event.charactersIgnoringModifiers, !chars.isEmpty else { return nil }
            self = .character(chars)
        }
    }
}

public enum QueryEditorKeyAction: Equatable, Sendable {
    case undo
    case redo
    /// Nuốt phím trong cửa sổ Power Query (không cho rò sang cửa sổ báo cáo phía sau).
    case consumeNoOp
    case deleteSelectedColumns
    case copySelectedColumns
    case passThrough
}

/// Vùng giao diện được bấm gần nhất trong Power Query Editor (B-F1).
/// Phím Delete và ⌘C chỉ tác dụng khi lưới hoặc tiêu đề cột là chỗ bấm gần nhất.
public enum QueryEditorInteractionRegion: Equatable, Sendable {
    case none
    case grid
    case queriesPane
    case stepsPane
    case other
}

/// Theo dõi vùng tương tác gần nhất trong Query Editor, tách khỏi View để test độc lập (B-F1).
public struct QueryEditorFocusModel: Equatable, Sendable {
    public private(set) var lastClickedRegion: QueryEditorInteractionRegion

    public init(lastClickedRegion: QueryEditorInteractionRegion = .none) {
        self.lastClickedRegion = lastClickedRegion
    }

    public var isGridFocused: Bool {
        lastClickedRegion == .grid
    }

    public mutating func focusGrid() {
        lastClickedRegion = .grid
    }

    public mutating func focusQueriesPane() {
        lastClickedRegion = .queriesPane
    }

    public mutating func focusStepsPane() {
        lastClickedRegion = .stepsPane
    }

    public mutating func focusOther() {
        lastClickedRegion = .other
    }
}

/// Logic định tuyến phím tắt tách khỏi AppKit/View để test độc lập.
public enum QueryEditorKeyRouting {
    public static func route(
        key: QueryEditorKey,
        modifiers: QueryEditorKeyModifiers,
        isTextInputFocused: Bool,
        hasModalOverlay: Bool,
        canUndo: Bool,
        canRedo: Bool,
        hasSelectedColumns: Bool,
        isGridFocused: Bool
    ) -> QueryEditorKeyAction {
        guard !isTextInputFocused else { return .passThrough }
        switch key {
        case .character(let ch):
            let lower = ch.lowercased()
            if lower == "z" && modifiers == .command {
                if hasModalOverlay { return .consumeNoOp }
                return canUndo ? .undo : .consumeNoOp
            }
            if lower == "z" && modifiers == [.command, .shift] {
                if hasModalOverlay { return .consumeNoOp }
                return canRedo ? .redo : .consumeNoOp
            }
            if lower == "c" && modifiers == .command {
                guard !hasModalOverlay, isGridFocused, hasSelectedColumns else { return .passThrough }
                return .copySelectedColumns
            }
            return .passThrough
        case .delete, .forwardDelete:
            if !hasModalOverlay && modifiers.isEmpty && isGridFocused && hasSelectedColumns {
                return .deleteSelectedColumns
            }
            return .passThrough
        }
    }
}

/// Bộ chuyển đổi `StepEditability` sang thông tin hiển thị cho Applied Steps và Formula Bar (K1R-B04).
public enum StepEditabilityDisplay {
    public static func isLocked(_ editability: StepEditability) -> Bool {
        if case .locked = editability { return true }
        return false
    }

    public static func lockReason(_ editability: StepEditability) -> String? {
        if case .locked(let reason) = editability { return reason }
        return nil
    }
}

/// Gắn bộ lắng nghe phím cục bộ trên đúng `NSWindow` của Power Query Editor,
/// chạy kể cả khi khung Query Settings đóng và không cướp phím khi ô nhập (`NSText`) đang có tiêu điểm.
struct QueryEditorShortcutMonitor: NSViewRepresentable {
    var hasModalOverlay: Bool
    var canUndo: Bool
    var canRedo: Bool
    var hasSelectedColumns: Bool
    var isGridFocused: Bool
    var onAction: @MainActor (QueryEditorKeyAction) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> MonitorAnchorView {
        let view = MonitorAnchorView()
        let coordinator = context.coordinator
        view.onWindowChange = { [weak coordinator] window in
            coordinator?.hostWindow = window
        }
        coordinator.install()
        return view
    }

    func updateNSView(_ nsView: MonitorAnchorView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.hostWindow = nsView.window
    }

    static func dismantleNSView(_ nsView: MonitorAnchorView, coordinator: Coordinator) {
        coordinator.uninstall()
    }

    final class MonitorAnchorView: NSView {
        var onWindowChange: ((NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindowChange?(window)
        }
    }

    @MainActor
    final class Coordinator {
        var parent: QueryEditorShortcutMonitor
        weak var hostWindow: NSWindow?
        private nonisolated(unsafe) var monitor: Any?

        init(parent: QueryEditorShortcutMonitor) {
            self.parent = parent
        }

        deinit {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                return self.handle(event)
            }
        }

        func uninstall() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        private func handle(_ event: NSEvent) -> NSEvent? {
            guard let hostWindow, event.window === hostWindow else { return event }
            guard let key = QueryEditorKey(event: event) else { return event }
            let isTextInputFocused = (hostWindow.firstResponder is NSText) || (hostWindow.firstResponder is NSTextView)
            let action = QueryEditorKeyRouting.route(
                key: key,
                modifiers: QueryEditorKeyModifiers(nsFlags: event.modifierFlags),
                isTextInputFocused: isTextInputFocused,
                hasModalOverlay: parent.hasModalOverlay,
                canUndo: parent.canUndo,
                canRedo: parent.canRedo,
                hasSelectedColumns: parent.hasSelectedColumns,
                isGridFocused: parent.isGridFocused
            )
            switch action {
            case .passThrough:
                return event
            case .consumeNoOp:
                return nil
            case .undo, .redo, .deleteSelectedColumns, .copySelectedColumns:
                parent.onAction(action)
                return nil
            }
        }
    }
}
