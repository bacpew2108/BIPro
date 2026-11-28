import ColumnStore
import CoreGraphics
import MEngine
import Testing
@testable import BIPro

@Suite("PhaseK — K2-B05 (TSV), K2-B06 (Reorder/Resize/AutoFit), K2-B07 (Go to Column)")
struct GridInteractionAndGoToColumnTests {
    // MARK: K2-B05 Clipboard TSV

    @Test("K2-B05: Chép TSV có tiêu đề, CRLF, literal null và chuỗi rỗng cho ô lỗi")
    func clipboardTSVMatchesDesktopObservation() throws {
        let table = try TableData(
            columns: [
                TableColumn(name: "ID", data: ColumnBuilder.integers([1, 2, 3])),
                TableColumn(name: "Qty", data: ColumnBuilder.doubles([0.0, nil, 3.0])),
                TableColumn(name: "Day", data: ColumnBuilder.dateTimes([45_658.0, nil, 45_659.0]), sourceType: .date),
                TableColumn(name: "Input", data: ColumnBuilder.strings(["1.23", "oops", nil])),
            ],
            errorMask: [
                1: [1: "bad qty"],
                2: [1: "bad day"],
            ]
        )

        // Chọn Qty, Day, Input theo thứ tự lộn xộn vẫn xuất đúng thứ tự cột bảng
        let tsv = PreviewGridClipboard.tsv(table: table, columns: ["Input", "Qty", "Day"])
        let lines = tsv.components(separatedBy: "\r\n")
        #expect(lines.count == 4)
        #expect(lines[0] == "Qty\tDay\tInput")
        #expect(lines[1] == "0\t2025-01-01\t1.23")
        // Hàng lỗi: Qty và Day trống, Input vẫn là oops -> "\t\toops" (khớp quan sát W0)
        #expect(lines[2] == "\t\toops")
        #expect(lines[3] == "3\t2025-01-02\tnull")

        let entire = PreviewGridClipboard.tsvEntireTable(table)
        #expect(entire.hasPrefix("ID\tQty\tDay\tInput\r\n"))
    }

    // MARK: K2-B06 Column Reorder, Resize, Auto-Fit

    @Test("K2-B06: Kéo đổi thứ tự cột sinh đúng StepCommand.reorderColumns")
    func reorderColumnsGeneratesExpectedOrder() {
        let cols = ["ID", "Label", "Qty", "Day", "Input"]

        // Kéo Day sang vị trí Label (sau ID) -> ID, Day, Label, Qty, Input (khớp quan sát W0)
        #expect(ColumnLayoutModel.reorderCommand(columns: cols, moving: "Day", to: "Label")
                == .reorderColumns(["ID", "Day", "Label", "Qty", "Input"]))

        // Kéo sang phải: ID tới Qty -> Label, Qty, ID, Day, Input
        #expect(ColumnLayoutModel.reorderCommand(columns: cols, moving: "ID", to: "Qty")
                == .reorderColumns(["Label", "Qty", "ID", "Day", "Input"]))

        // Kéo lên chính nó hoặc cột không tồn tại -> nil
        #expect(ColumnLayoutModel.reorderCommand(columns: cols, moving: "ID", to: "ID") == nil)
        #expect(ColumnLayoutModel.reorderCommand(columns: cols, moving: "Ghost", to: "ID") == nil)
    }

    @Test("K2-B06: Đổi rộng giới hạn biên và bấm đúp tự khít theo nội dung dài/ngắn")
    func resizeClampsAndAutoFitMeasuresContent() throws {
        let table = try TableData(columns: [
            TableColumn(name: "ID", data: ColumnBuilder.integers([1, 2, 3])),
            TableColumn(name: "Description", data: ColumnBuilder.strings([
                "Short",
                "This is a substantially longer string value for auto-fit width measurement",
                "Medium text",
            ])),
        ])

        var layout = ColumnLayoutModel()
        #expect(layout.width(for: "ID") == ColumnLayoutModel.defaultWidth)

        layout.resize(column: "ID", startWidth: 140, delta: -200)
        #expect(layout.width(for: "ID") == ColumnLayoutModel.minWidth)

        layout.resize(column: "ID", startWidth: 140, delta: 900)
        #expect(layout.width(for: "ID") == ColumnLayoutModel.maxWidth)

        let shortFit = layout.autoFit(column: "ID", in: table)
        let longFit = layout.autoFit(column: "Description", in: table)
        #expect(shortFit >= ColumnLayoutModel.minWidth)
        #expect(longFit > shortFit)
        #expect(longFit <= ColumnLayoutModel.maxAutoFitWidth)
    }

    @Test("K2-B06: Tính bố cục 1.000 dòng × 30 cột nhanh dưới 50 ms")
    func layoutComputationFor1000x30IsFast() throws {
        let columns = (0..<30).map { idx in
            TableColumn(
                name: "Col_\(idx)",
                data: ColumnBuilder.strings((0..<1000).map { "Row_\($0)_Val_\(idx)" })
            )
        }
        let table = try TableData(columns: columns)
        var layout = ColumnLayoutModel()
        let start = ContinuousClock.now
        for col in table.columns {
            _ = layout.autoFit(column: col.name, in: table)
        }
        let widths = layout.widthsArray(for: table.columns.map(\.name))
        let elapsed = ContinuousClock.now - start
        #expect(widths.count == 30)
        #expect(elapsed < .milliseconds(50), "Auto-fit 30 cột × 1000 dòng mất \(elapsed)")
    }

    // MARK: K2-B07 Go to Column

    @Test("K2-B07: Hộp Go to Column lọc không phân biệt hoa thường, đảo A-Z và xử lý không có kết quả")
    func goToColumnSearchSortAndSelection() {
        var model = GoToColumnModel(columns: ["ID", "Label", "Qty", "Day", "Input"], initialSelection: "ID")
        #expect(model.filteredColumns == ["ID", "Label", "Qty", "Day", "Input"])
        #expect(model.selectedColumn == "ID")
        #expect(model.canConfirm)

        // Gõ "d" -> còn ID và Day (khớp quan sát W0 go-to-column-search.png)
        model.updateSearch("d")
        #expect(model.filteredColumns == ["ID", "Day"])
        #expect(model.selectedColumn == "ID")

        // Đổi sang A-Z -> Day đứng trước ID
        model.toggleSortOrder()
        #expect(model.sortOrder == .alphabetical)
        #expect(model.filteredColumns == ["Day", "ID"])

        // Tìm không có kết quả -> danh sách rỗng, không xác nhận được
        model.updateSearch("zzzz")
        #expect(model.filteredColumns.isEmpty)
        #expect(model.selectedColumn == nil)
        #expect(!model.canConfirm)

        // Xoá ô tìm -> khôi phục đủ cột và chọn cột đầu của thứ tự hiện tại
        model.updateSearch("")
        #expect(model.filteredColumns == ["Day", "ID", "Input", "Label", "Qty"])
        #expect(model.selectedColumn == "Day")
        #expect(model.canConfirm)
    }

    @Test("K2-B07: Nút View ▸ Go to Column đã bật trong catalog Ribbon")
    func viewGoToColumnButtonIsEnabledInCatalog() throws {
        let item = try #require(PQRibbonCatalog.allItems.first { $0.id == "view.goToColumn" })
        #expect(item.disabledReason == nil)
        #expect(item.actions == [.goToColumn])
    }
}
