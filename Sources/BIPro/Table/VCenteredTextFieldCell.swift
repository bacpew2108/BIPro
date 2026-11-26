import AppKit

/// Phase J (US3, FR-009): ô chữ của lưới Table view nằm giữa dòng theo chiều dọc như Power BI (`NSTextFieldCell` mặc định vẽ sát
/// mép trên). Căn ngang giữ theo `alignment`.
final class VCenteredTextFieldCell: NSTextFieldCell {
    /// Khung một dòng chữ, đặt giữa `rect`; đã nằm giữa thì tính lại không đổi (`drawInterior` của AppKit gọi lại hàm này).
    override func titleRect(forBounds rect: NSRect) -> NSRect {
        var title = super.titleRect(forBounds: rect)
        let font = self.font ?? .systemFont(ofSize: NSFont.systemFontSize)
        let line = min(rect.height, ceil(font.ascender - font.descender + font.leading))
        title.origin.y = rect.minY + ((rect.height - line) / 2).rounded()
        title.size.height = line
        return title
    }

    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
        super.drawInterior(withFrame: titleRect(forBounds: cellFrame), in: controlView)
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: titleRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int,
                         length selLength: Int) {
        super.select(withFrame: titleRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, start: selStart,
                     length: selLength)
    }
}
