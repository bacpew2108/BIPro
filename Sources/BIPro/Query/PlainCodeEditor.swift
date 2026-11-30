import AppKit
import MEngine
import SwiftUI

/// Ô soạn mã (M, SQL, công thức) thay cho `TextEditor`.
/// `TextEditor` của SwiftUI bật thay dấu nháy thông minh của macOS, nên `"x"` gõ vào thành `“x”`
/// và mã hỏng (NB-013). Ô này tắt mọi thay thế tự động, đồng thời hỗ trợ tô màu cú pháp M
/// (`MSyntaxHighlighter`, K7-01) và gợi ý tự hoàn tất khi truyền `completionProvider`.
struct PlainCodeEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat = 12
    var syntaxHighlightM: Bool = false
    var completionProvider: ((_ source: String, _ utf16Offset: Int) -> [MCompletionItem])? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        guard let textView = scroll.documentView as? NSTextView else { return scroll }
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.drawsBackground = false
        textView.font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        textView.textColor = NSColor.labelColor
        textView.string = text
        textView.delegate = context.coordinator
        if syntaxHighlightM {
            Self.applySyntaxHighlighting(to: textView, fontSize: fontSize)
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scroll.documentView as? NSTextView else { return }
        let changed = textView.string != text
        if changed {
            let selection = textView.selectedRange()
            textView.string = text
            let maxLoc = (text as NSString).length
            textView.setSelectedRange(NSRange(location: min(selection.location, maxLoc), length: 0))
        }
        if syntaxHighlightM {
            Self.applySyntaxHighlighting(to: textView, fontSize: fontSize)
        }
    }

    /// Tô màu cú pháp M theo token UTF-16 (`MSyntaxHighlighter`), tự thích ứng Light/Dark Mode.
    static func applySyntaxHighlighting(to textView: NSTextView, fontSize: CGFloat) {
        guard let storage = textView.textStorage else { return }
        let source = textView.string
        let totalLength = (source as NSString).length
        guard totalLength > 0 else { return }

        let baseFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)
        let tokens = MSyntaxHighlighter.tokens(in: source)

        storage.beginEditing()
        storage.setAttributes([.font: baseFont, .foregroundColor: NSColor.labelColor], range: NSRange(location: 0, length: totalLength))
        for token in tokens {
            let loc = token.utf16Range.lowerBound
            let len = token.utf16Range.count
            guard loc >= 0, len > 0, loc + len <= totalLength else { continue }
            let range = NSRange(location: loc, length: len)
            switch token.kind {
            case .keyword:
                storage.addAttributes([.foregroundColor: NSColor.systemBlue, .font: boldFont], range: range)
            case .text:
                storage.addAttribute(.foregroundColor, value: NSColor.systemRed, range: range)
            case .number:
                storage.addAttribute(.foregroundColor, value: NSColor.systemTeal, range: range)
            case .comment:
                storage.addAttribute(.foregroundColor, value: NSColor.systemGreen, range: range)
            case .quotedIdentifier:
                storage.addAttribute(.foregroundColor, value: NSColor.systemPurple, range: range)
            case .identifier:
                let slice = (source as NSString).substring(with: range)
                if slice.contains(".") {
                    storage.addAttribute(.foregroundColor, value: NSColor.systemIndigo, range: range)
                }
            case .invalid:
                storage.addAttribute(.foregroundColor, value: NSColor.systemOrange, range: range)
            case .symbol, .whitespace:
                break
            }
        }
        storage.endEditing()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainCodeEditor
        init(_ parent: PlainCodeEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            let updated = textView.string
            parent.text = updated
            if parent.syntaxHighlightM {
                PlainCodeEditor.applySyntaxHighlighting(to: textView, fontSize: parent.fontSize)
            }
        }

        /// Hỗ trợ phím hoàn tất chuẩn macOS (`⌥⎋` / `F5`) bằng `completionProvider` (K7-01).
        func textView(
            _ textView: NSTextView,
            completions words: [String],
            forPartialWordRange charRange: NSRange,
            indexOfSelectedItem index: UnsafeMutablePointer<Int>?
        ) -> [String] {
            guard let provider = parent.completionProvider else { return words }
            let offset = charRange.location + charRange.length
            let items = provider(textView.string, offset)
            guard !items.isEmpty else { return words }
            index?.pointee = 0
            return items.prefix(25).map(\.insertText)
        }
    }
}
