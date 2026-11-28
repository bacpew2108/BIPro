import Testing
@testable import BIPro

@Suite("PhaseK — K1R-B02 & K2-B05: Logic chọn cột")
struct ColumnSelectionModelTests {
    @Test("Đổi truy vấn hoặc bước bỏ cột không còn tồn tại; hết thì chọn cột đầu")
    func reconcileDropsMissingAndFallsBackToFirst() {
        var model = ColumnSelectionModel(selectedColumns: ["Day"])
        // Chuyển sang bước chỉ còn ID, Label -> Day biến mất -> chọn ID
        model.reconcile(availableColumns: ["ID", "Label"])
        #expect(model.selectedColumns == ["ID"])
        #expect(model.anchorColumn == "ID")

        // Đổi tên cột Label -> x khi đang chọn Label và Qty
        model = ColumnSelectionModel(selectedColumns: ["Label", "Qty"])
        model.reconcile(availableColumns: ["ID", "x", "Qty"])
        #expect(model.selectedColumns == ["Qty"])

        // Đổi tên cột duy nhất đang chọn -> rơi về cột đầu
        model = ColumnSelectionModel(selectedColumns: ["Label"])
        model.reconcile(availableColumns: ["ID", "x", "Qty"])
        #expect(model.selectedColumns == ["ID"])

        // Bảng rỗng -> không chọn cột nào
        model.reconcile(availableColumns: [])
        #expect(model.selectedColumns.isEmpty)
        #expect(model.anchorColumn == nil)
    }

    @Test("Bấm, ⌘ bật tắt và ⇧ chọn khoảng theo thứ tự lưới")
    func clickCommandToggleAndShiftRange() {
        let cols = ["ID", "Label", "Qty", "Day", "Input"]
        var model = ColumnSelectionModel()

        // Bấm thường
        model.selectSingle("Input", availableColumns: cols)
        #expect(model.selectedColumns == ["Input"])
        #expect(model.anchorColumn == "Input")

        // ⇧+bấm ngược từ Input về Qty -> chọn dải Qty, Day, Input (khớp quan sát W0)
        model.selectRange(to: "Qty", availableColumns: cols)
        #expect(model.selectedColumns == ["Qty", "Day", "Input"])
        #expect(model.anchorColumn == "Input")

        // ⇧+bấm đổi đích sang Label (vẫn tính từ neo Input)
        model.selectRange(to: "Label", availableColumns: cols)
        #expect(model.selectedColumns == ["Label", "Qty", "Day", "Input"])

        // ⌘+bấm bỏ Day -> giữ không liền
        model.toggle("Day", availableColumns: cols)
        #expect(model.selectedColumns == ["Label", "Qty", "Input"])

        // ⌘+bấm thêm ID
        model.toggle("ID", availableColumns: cols)
        #expect(model.selectedColumns == ["Label", "Qty", "Input", "ID"])
        #expect(model.orderedSelected(in: cols) == ["ID", "Label", "Qty", "Input"])
    }

    @Test("Chuột phải lên cột đã chọn giữ nguyên chọn nhiều cột; lên cột khác thì chọn riêng cột đó")
    func contextMenuSelectionBehavior() {
        let cols = ["ID", "Label", "Qty", "Input"]
        var model = ColumnSelectionModel(selectedColumns: ["Label", "Input"])

        model.prepareForContextMenu(on: "Label", availableColumns: cols)
        #expect(model.selectedColumns == ["Label", "Input"])

        model.prepareForContextMenu(on: "Qty", availableColumns: cols)
        #expect(model.selectedColumns == ["Qty"])
    }
}
