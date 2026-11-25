import AppKit
import Testing
@testable import BIPro

/// Phase I, NB-004: lưới Table view (`NSTableView` kiểu cell) từng dựng phần tử trợ năng cho **mọi** dòng khi có ai hỏi danh sách con
/// (bảng 1,1 triệu dòng → mỗi truy vấn của XCUITest/VoiceOver mất nhiều giây rồi quá hạn). `GridTableView` chỉ lộ dòng đang hiện.
@Suite("PhaseI — Trợ năng của lưới Table view (NB-004)")
@MainActor
struct GridAccessibilityTests {
    private final class Source: NSObject, NSTableViewDataSource {
        let count: Int
        init(count: Int) { self.count = count }
        func numberOfRows(in tableView: NSTableView) -> Int { count }
        func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? { "r\(row)" }
    }

    private func makeGrid(rows: Int) -> (GridTableView, NSScrollView, Source) {
        let source = Source(count: rows)
        let table = GridTableView()
        table.rowHeight = 24
        for index in 0..<3 {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("c\(index)"))
            column.dataCell = NSTextFieldCell()
            table.addTableColumn(column)
        }
        table.dataSource = source
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.layoutSubtreeIfNeeded()
        return (table, scroll, source)
    }

    @Test("Bảng 1 triệu dòng: trợ năng chỉ có dòng đang hiện và trả lời nhanh")
    func hugeTableExposesOnlyVisibleRows() {
        let (table, scroll, source) = makeGrid(rows: 1_000_000)
        withExtendedLifetime((scroll, source)) {
            let start = Date()
            let rows = table.accessibilityRows() ?? []
            let children = table.accessibilityChildren() ?? []
            let elapsed = Date().timeIntervalSince(start)
            #expect(rows.count > 0 && rows.count < 200, "dòng lộ ra: \(rows.count)")
            #expect(children.count < 220, "con lộ ra: \(children.count)")
            #expect(elapsed < 1.0, "mất \(elapsed) s")
        }
    }

    @Test("Bảng nhỏ: vẫn lộ đủ dòng")
    func smallTableExposesAllRows() {
        let (table, scroll, source) = makeGrid(rows: 14)
        withExtendedLifetime((scroll, source)) {
            #expect((table.accessibilityRows() ?? []).count == 14)
        }
    }
}
