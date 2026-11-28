import ColumnStore
import MEngine
import Testing
@testable import BIPro

@Suite("PhaseK — K2-B08 (Column Filter) & K2-B09 (Filter Rows)")
@MainActor
struct FilterModelsTests {
    // MARK: K2-B08 Column Filter Popover Model

    @Test("K2-B08: Chọn hết vô hiệu OK; bỏ ít giá trị sinh excludeValues; giữ ít giá trị sinh filterEquals")
    func columnFilterExcludeVsIncludeAndSelectAll() {
        let options = ["Alpha", "Beta", "Gamma", "Delta", "Epsilon"].enumerated().map { idx, name in
            ColumnFilterOption(id: idx, label: name, literal: .text(name), count: 1)
        }
        let model = ColumnFilterModel(
            columnName: "Label",
            daxType: .string,
            previewOptions: options,
            previewRowCount: 5
        )

        // Mặc định chọn hết -> không sinh lệnh (OK tắt)
        #expect(model.selectAllState == .all)
        #expect(model.buildCommand() == nil)
        #expect(model.completeness == .complete)

        // Bỏ chọn 1 giá trị ("Alpha") trong 5 giá trị -> sinh excludeValues
        model.toggleOption(0)
        #expect(model.selectAllState == .some)
        #expect(model.buildCommand() == .excludeValues(column: "Label", values: [.text("Alpha")]))

        // Bỏ chọn thêm "Delta" (2 bỏ, 3 giữ) -> vẫn sinh excludeValues
        model.toggleOption(3)
        #expect(model.buildCommand() == .excludeValues(column: "Label", values: [.text("Alpha"), .text("Delta")]))

        // Bỏ chọn thêm "Gamma" (3 bỏ, 2 giữ) -> sinh filterEquals cho 2 giá trị giữ
        model.toggleOption(2)
        #expect(model.buildCommand() == .filterEquals(column: "Label", values: [.text("Beta"), .text("Epsilon")]))

        // Bấm Chọn tất cả từ trạng thái trung gian -> chọn lại hết -> buildCommand == nil
        model.toggleSelectAll()
        #expect(model.selectAllState == .all)
        #expect(model.buildCommand() == nil)

        // Bấm Chọn tất cả lần nữa -> bỏ chọn hết -> buildCommand == nil
        model.toggleSelectAll()
        #expect(model.selectAllState == .none)
        #expect(model.buildCommand() == nil)
    }

    @Test("K2-B08: Tìm kiếm lọc danh sách, đổi nhãn Select All Search Results và sinh filterEquals")
    func columnFilterSearchGeneratesFilterEqualsForMatchedResults() {
        let options = ["Alpha", "alphabet", "beta", "Delta"].enumerated().map { idx, name in
            ColumnFilterOption(id: idx, label: name, literal: .text(name), count: 1)
        }
        let model = ColumnFilterModel(
            columnName: "Label",
            daxType: .string,
            previewOptions: options,
            previewRowCount: 4
        )

        model.searchText = "al"
        #expect(model.isSearching)
        #expect(model.visibleOptions.map(\.label) == ["Alpha", "alphabet"])
        #expect(model.buildCommand() == .filterEquals(column: "Label", values: [.text("Alpha"), .text("alphabet")]))

        // Bỏ chọn một kết quả tìm kiếm -> chỉ giữ kết quả còn lại
        model.toggleOption(0)
        #expect(model.selectAllState == .some)
        #expect(model.buildCommand() == .filterEquals(column: "Label", values: [.text("alphabet")]))
    }

    @Test("K2-B08: Phân biệt preview chưa đủ hàng (Load more) với giới hạn 1.000 giá trị phân biệt")
    func columnFilterLoadMoreReadsOutsidePreviewAndDistinguishes1000Limit() async {
        // Ca 1: Preview 1000 dòng chỉ thấy "Alpha"; Load more đọc ngoài preview thấy thêm "beta" và đủ hết
        let previewOnly = [ColumnFilterOption(id: 0, label: "Alpha", literal: .text("Alpha"), count: 1000)]
        let model1 = ColumnFilterModel(
            columnName: "Label",
            daxType: .string,
            previewOptions: previewOnly,
            previewRowCount: 1000,
            loadMoreHandler: { col, limit in
                #expect(col == "Label")
                #expect(limit == 1000)
                return DistinctValues(values: [.string("Alpha"), .string("beta")], isComplete: true)
            }
        )
        #expect(model1.completeness == .previewMayBeIncomplete)
        await model1.loadMore()
        #expect(model1.completeness == .complete)
        #expect(model1.options.map(\.label) == ["Alpha", "beta"])
        #expect(model1.selectAllState == .all) // Giá trị mới tải thêm được chọn sẵn như Desktop

        // Ca 2: Load more trả về isComplete == false -> báo đạt giới hạn 1.000 giá trị
        let model2 = ColumnFilterModel(
            columnName: "ID",
            daxType: .integer,
            previewOptions: [ColumnFilterOption(id: 0, label: "1", literal: .number(1), count: 1)],
            previewRowCount: 1000,
            distinctLimit: 3,
            loadMoreHandler: { _, _ in
                DistinctValues(values: [.integer(1), .integer(2), .integer(3)], isComplete: false)
            }
        )
        #expect(model2.completeness == .previewMayBeIncomplete)
        await model2.loadMore()
        #expect(model2.completeness == .distinctLimitReached(limit: 3))
    }

    @Test("K2-B08: Nhận diện bước sắp xếp / lọc hiện tại để bật tắt Clear Sort và Clear Filter")
    func columnFilterDetectsActiveStepSortAndFilter() {
        let filterLabel = ColumnFilterModel.detectStepState(
            stepExpression: #"Table.SelectRows(Staged, each [Label] <> "Alpha")"#,
            columnName: "Label"
        )
        #expect(filterLabel.hasFilter && !filterLabel.hasSort)

        let filterOtherCol = ColumnFilterModel.detectStepState(
            stepExpression: #"Table.SelectRows(Staged, each [Qty] > 0)"#,
            columnName: "Label"
        )
        #expect(!filterOtherCol.hasFilter && !filterOtherCol.hasSort)

        let sortQty = ColumnFilterModel.detectStepState(
            stepExpression: #"Table.Sort(Staged,{{"Qty", Order.Ascending}})"#,
            columnName: "Qty"
        )
        #expect(sortQty.hasSort && !sortQty.hasFilter)
    }

    // MARK: K2-B09 Filter Rows Dialog Model

    @Test("K2-B09: Basic Text/Number/Date Filters sinh đúng StepCommand.filterRows")
    func filterRowsBasicMode() {
        let cols = [
            FilterRowsColumnMeta(name: "Label", daxType: .string, sourceType: nil, suggestions: ["Alpha", "beta"]),
            FilterRowsColumnMeta(name: "Qty", daxType: .double, sourceType: nil, suggestions: ["0", "1.5", "3"]),
            FilterRowsColumnMeta(name: "Day", daxType: .dateTime, sourceType: .date, suggestions: ["2025-01-01"]),
        ]

        // Text: Does Not Contain "beta" (1 điều kiện)
        var textModel = FilterRowsDialogModel(primaryColumn: "Label", columns: cols, initialOperator: .notContains)
        textModel.rows[0].valueText = "beta"
        #expect(textModel.buildCommand() == .filterRows(
            column: "Label",
            clauses: [FilterClause(op: .notContains, value: .text("beta"))],
            join: .and
        ))

        // Number: Between -> hai dòng >= 0 And <= 3
        var numModel = FilterRowsDialogModel(
            primaryColumn: "Qty",
            columns: cols,
            initialOperator: .greaterThanOrEqual,
            secondOperator: .lessThanOrEqual
        )
        numModel.rows[0].valueText = "0"
        numModel.rows[1].valueText = "3"
        #expect(numModel.buildCommand() == .filterRows(
            column: "Qty",
            clauses: [
                FilterClause(op: .greaterThanOrEqual, value: .number(0)),
                FilterClause(op: .lessThanOrEqual, value: .number(3)),
            ],
            join: .and
        ))

        // Date: After 2025-01-01 -> #date serial
        var dateModel = FilterRowsDialogModel(primaryColumn: "Day", columns: cols, initialOperator: .greaterThan)
        dateModel.rows[0].valueText = "2025-01-01"
        guard case .filterRows(let col, let clauses, let join) = dateModel.buildCommand() else {
            Issue.record("Mong đợi filterRows cho ngày"); return
        }
        #expect(col == "Day" && join == .and && clauses.count == 1)
        #expect(clauses[0].op == .greaterThan)
        if case .date(let serial) = clauses[0].value {
            #expect(serial == 45_658.0)
        } else {
            Issue.record("Cột sourceType .date phải sinh MLiteral.date, nhận \(clauses[0].value)")
        }
    }

    @Test("K2-B09: Advanced đổi cột và And/Or theo từng dòng (khớp ca mẫu W0) và khoá Basic khi hỗn hợp")
    func filterRowsAdvancedMultiColumnAndPerRowJoin() {
        let cols = [
            FilterRowsColumnMeta(name: "Qty", daxType: .double, sourceType: nil, suggestions: []),
            FilterRowsColumnMeta(name: "Label", daxType: .string, sourceType: nil, suggestions: []),
        ]
        var model = FilterRowsDialogModel(
            primaryColumn: "Qty",
            columns: cols,
            initialOperator: .greaterThanOrEqual,
            secondOperator: .lessThanOrEqual
        )
        model.rows[0].valueText = "0"
        model.rows[1].valueText = "3"

        // Chuyển sang Advanced và thêm dòng 3: Or [Label] = "beta"
        model.setMode(.advanced)
        #expect(model.mode == .advanced)
        #expect(model.canSwitchToBasic)

        model.addClause()
        model.rows[2].join = .or
        model.setColumn("Label", at: 2)
        model.rows[2].op = .equals
        model.rows[2].valueText = "beta"

        // Ba dòng hỗn hợp nhiều cột -> không quay về Basic được (khớp quan sát W0)
        #expect(!model.canSwitchToBasic)

        // Khớp nguyên văn hợp đồng W0: each [Qty] >= 0 and [Qty] <= 3 or [Label] = "beta"
        #expect(model.buildCommand() == .filterRows(
            column: "Qty",
            clauses: [
                FilterClause(op: .greaterThanOrEqual, value: .number(0), column: "Qty", join: nil),
                FilterClause(op: .lessThanOrEqual, value: .number(3), column: "Qty", join: .and),
                FilterClause(op: .equals, value: .text("beta"), column: "Label", join: .or),
            ],
            join: .and
        ))
    }

    @Test("K2-B09: Đổi cột trong Advanced đặt lại toán tử không tương thích và chặn giá trị số sai")
    func filterRowsAdvancedColumnSwitchResetsInvalidOpAndRejectsBadNumber() {
        let cols = [
            FilterRowsColumnMeta(name: "Label", daxType: .string, sourceType: nil, suggestions: []),
            FilterRowsColumnMeta(name: "Qty", daxType: .double, sourceType: nil, suggestions: []),
        ]
        var model = FilterRowsDialogModel(primaryColumn: "Label", columns: cols, initialOperator: .contains, initialMode: .advanced)
        model.setColumn("Qty", at: 0)
        #expect(model.rows[0].op == .equals) // `contains` không hợp lệ với số -> chuyển về `.equals`

        model.rows[0].valueText = "not-a-number"
        #expect(model.buildCommand() == nil)
        #expect(model.validationError != nil)
    }
}
