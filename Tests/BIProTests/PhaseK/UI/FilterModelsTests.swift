import ColumnStore
import Foundation
import MEngine
import Testing
@testable import BIPro

@Suite("PhaseK — K2-B08 (Column Filter) & K2-B09 (Filter Rows)")
@MainActor
struct FilterModelsTests {
    private func makeState(_ source: String, name: String = "Q") async -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: name, steps: [QueryStep(name: "Source", expression: source)]), base: nil)
        await state.refresh()
        return state
    }

    private func makeFilterModel(_ state: QueryEditorState, column: String, daxType: DAXType) throws -> ColumnFilterModel {
        let table = try #require(state.preview)
        let index = try #require(table.index(ofColumn: column))
        let (options, errors) = ColumnFilterModel.previewOptions(from: table, columnIndex: index)
        return ColumnFilterModel(
            columnName: column,
            daxType: daxType,
            sourceType: table.columns[index].sourceType,
            previewOptions: options,
            previewRowCount: table.rowCount,
            hasColumnErrors: errors,
            loadMoreHandler: { name, limit in await state.distinctValues(column: name, limit: limit) }
        )
    }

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

        // V-13 (Desktop): bấm Chọn tất cả từ trạng thái trung gian -> bỏ chọn hết, OK loại mọi giá trị đang liệt kê
        model.toggleSelectAll()
        #expect(model.selectAllState == .none)
        #expect(model.buildCommand() == .excludeValues(column: "Label", values: options.map(\.literal)))

        // Bấm Chọn tất cả lần nữa -> chọn lại hết -> buildCommand == nil
        model.toggleSelectAll()
        #expect(model.selectAllState == .all)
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

    @Test("B-F3: Xoá dòng cuối trong Filter Rows Advanced theo id an toàn, thao tác trên id đã xoá không văng")
    func filterRowsAdvancedDeletingLastRowByIDIsSafe() {
        let cols = [
            FilterRowsColumnMeta(name: "Qty", daxType: .double, sourceType: nil, suggestions: []),
            FilterRowsColumnMeta(name: "Label", daxType: .string, sourceType: nil, suggestions: []),
        ]
        var model = FilterRowsDialogModel(primaryColumn: "Qty", columns: cols, initialOperator: .greaterThan, initialMode: .advanced)
        model.setValueText("1", for: model.rows[0].id)
        model.addClause()
        model.addClause()
        #expect(model.rows.count == 3)

        let firstID = model.rows[0].id
        let middleID = model.rows[1].id
        let lastID = model.rows[2].id
        model.setColumn("Label", for: lastID)
        model.setValueText("beta", for: lastID)

        // Xoá dòng cuối theo id
        model.removeClause(id: lastID)
        #expect(model.rows.map(\.id) == [firstID, middleID])
        #expect(model.row(id: lastID) == nil)
        #expect(model.index(of: lastID) == nil)

        // Các binding tra theo id cũ sau khi dòng cuối đã bị xoá phải là no-op, không văng
        model.setJoin(.or, for: lastID)
        model.setColumn("Label", for: lastID)
        model.setOperator(.notEquals, for: lastID)
        model.setValueText("stale", for: lastID)
        model.moveClauseUp(id: lastID)
        model.moveClauseDown(id: lastID)
        model.removeClause(id: lastID)
        #expect(model.rows.map(\.id) == [firstID, middleID])

        // Xoá tiếp dòng cuối mới (middleID) -> còn đúng 1 dòng, không xoá được dòng cuối cùng còn lại
        model.removeClause(id: middleID)
        #expect(model.rows.map(\.id) == [firstID])
        model.removeClause(id: firstID)
        #expect(model.rows.map(\.id) == [firstID])
    }

    // MARK: Lead Gate Probes & Lượt sửa B-F4, B-F5, B-F6, B-F7

    @Test("B-F6 (Lead p2): Load more trên cột có ô lỗi không báo đạt giới hạn 1.000 giá trị")
    func p2LoadMoreOnColumnWithErrorCellDoesNotClaimTheLimit() async throws {
        let state = await makeState(#"#table(type table [Label = text], {{"a"}, {error "bad"}, {"b"}})"#)
        let model = try makeFilterModel(state, column: "Label", daxType: .string)
        await model.loadMore()
        #expect(model.options.count == 2)
        #expect(model.completeness != .distinctLimitReached(limit: 1000), "completeness: \(model.completeness)")
        #expect(model.completeness == .previewMayBeIncomplete)
    }

    @Test("B-F4 (Lead p3): Bỏ chọn một giá trị Time loại bỏ đúng dòng đó")
    func p3UncheckingATimeValueRemovesThatRow() async throws {
        let state = await makeState(#"#table(type table [T = time], {{#time(13,0,0)}, {#time(14,0,0)}, {#time(15,0,0)}})"#)
        let model = try makeFilterModel(state, column: "T", daxType: .dateTime)
        #expect(model.options.count == 3)
        model.toggleOption(model.options[0].id)
        let command = try #require(model.buildCommand())
        #expect(state.perform(command) == .applied)
        await state.refresh()
        let expression = state.selectedQuery?.steps.last?.expression ?? ""
        #expect(state.preview?.rowCount == 2, "rows: \(state.preview?.rowCount ?? -1), M: \(expression)")
    }

    @Test("B-F4: Bỏ chọn Duration và DateTimeZone ở popover và Load more đều sinh đúng literal và lọc đúng dòng")
    func durationAndDateTimeZoneFilterAndLoadMore() async throws {
        // Duration
        let durState = await makeState(#"#table(type table [D = duration], {{#duration(1,2,3,4)}, {#duration(0,5,0,0)}, {#duration(-1,0,0,0)}})"#)
        let durModel = try makeFilterModel(durState, column: "D", daxType: .double)
        #expect(durModel.options.count == 3)
        durModel.toggleOption(durModel.options[0].id)
        let durCmd = try #require(durModel.buildCommand())
        #expect(durState.perform(durCmd) == .applied)
        await durState.refresh()
        #expect(durState.preview?.rowCount == 2, "Duration M: \(durState.selectedQuery?.steps.last?.expression ?? "")")

        // DateTimeZone
        let zoneState = await makeState(#"#table(type table [Z = datetimezone], {{#datetimezone(2025,1,2,13,4,5,7,0)}, {#datetimezone(2025,1,3,8,0,0,0,0)}, {#datetimezone(2025,1,4,9,30,0,-5,0)}})"#)
        let zoneModel = try makeFilterModel(zoneState, column: "Z", daxType: .string)
        #expect(zoneModel.options.count == 3)
        zoneModel.toggleOption(zoneModel.options[0].id)
        let zoneCmd = try #require(zoneModel.buildCommand())
        #expect(zoneState.perform(zoneCmd) == .applied)
        await zoneState.refresh()
        #expect(zoneState.preview?.rowCount == 2, "DateTimeZone M: \(zoneState.selectedQuery?.steps.last?.expression ?? "")")

        // Load more trên cột Time cũng phải dùng MLiteral(value, sourceType:)
        let timeTable = try #require((await makeState(#"#table(type table [T = time], {{#time(13,0,0)}, {error "bad"}, {#time(14,0,0)}})"#)).preview)
        let timeColIdx = try #require(timeTable.index(ofColumn: "T"))
        let (previewOpts, hasErr) = ColumnFilterModel.previewOptions(from: timeTable, columnIndex: timeColIdx)
        let lmModel = ColumnFilterModel(
            columnName: "T",
            daxType: .dateTime,
            sourceType: .time,
            previewOptions: previewOpts,
            previewRowCount: timeTable.rowCount,
            hasColumnErrors: hasErr,
            loadMoreHandler: { _, _ in
                DistinctValues(values: [.dateTime(13.0 / 24.0), .dateTime(14.0 / 24.0), .dateTime(15.0 / 24.0)], isComplete: true)
            }
        )
        await lmModel.loadMore()
        #expect(lmModel.options.allSatisfy { if case .time = $0.literal { return true }; return false })
    }

    @Test("B-F5 (Lead p4): Clear Filter nhận cả [tên] và [#\"tên\"] cho cột có khoảng trắng hoặc ký tự đặc biệt")
    func p4FilterOnColumnWithSpaceAndSpecialCharsEnablesClearFilter() async throws {
        let state = await makeState(#"#table({"Order Id"}, {{1}, {2}})"#)
        #expect(state.perform(.excludeValues(column: "Order Id", values: [.number(1)])) == .applied)
        let expression = try #require(state.selectedQuery?.steps.last?.expression)
        #expect(expression.contains("[Order Id]"), "M: \(expression)")
        #expect(ColumnFilterModel.detectStepState(stepExpression: expression, columnName: "Order Id").hasFilter, "M: \(expression)")

        let specialState = await makeState(#"#table({"Amount ($)"}, {{1}, {2}})"#)
        #expect(specialState.perform(.excludeValues(column: "Amount ($)", values: [.number(1)])) == .applied)
        let specialExpr = try #require(specialState.selectedQuery?.steps.last?.expression)
        #expect(specialExpr.contains(#"[#"Amount ($)"]"#), "M: \(specialExpr)")
        #expect(ColumnFilterModel.detectStepState(stepExpression: specialExpr, columnName: "Amount ($)").hasFilter, "M: \(specialExpr)")

        let quotedState = await makeState(#"#table({"A""B"}, {{1}, {2}})"#)
        #expect(quotedState.perform(.excludeValues(column: "A\"B", values: [.number(1)])) == .applied)
        let quotedExpr = try #require(quotedState.selectedQuery?.steps.last?.expression)
        #expect(ColumnFilterModel.detectStepState(stepExpression: quotedExpr, columnName: "A\"B").hasFilter, "M: \(quotedExpr)")
    }

    @Test("B-F7 (Lead p6): Danh sách giá trị xếp tăng dần theo kiểu cột, (null) và (blank) ở đầu")
    func p6FilterValueListIsSortedLikeDesktop() async throws {
        let state = await makeState(#"#table(type table [Qty = nullable number], {{0}, {1.5}, {-2}, {null}, {3}})"#)
        let model = try makeFilterModel(state, column: "Qty", daxType: .double)
        #expect(model.options.first?.label == "(null)")
        #expect(model.options.map(\.label).dropFirst().map { $0 } == ["-2", "0", "1.5", "3"], "thứ tự: \(model.options.map(\.label))")

        // Text: (null), (blank), dấu cách, Alpha, alphabet, beta (khớp QUAN-SAT.md)
        let textState = await makeState(#"#table(type table [Label = nullable text], {{"beta"}, {"Alpha"}, {""}, {null}, {" "}, {"alphabet"}})"#)
        let textModel = try makeFilterModel(textState, column: "Label", daxType: .string)
        let labels = textModel.options.map(\.label)
        #expect(labels.count == 6)
        #expect(labels[0] == "(null)")
        #expect(labels[1] == biN("(trống)", "(blank)"))
        #expect(Array(labels.dropFirst(2)) == [" ", "Alpha", "alphabet", "beta"], "thứ tự text: \(labels)")

        // Load more cũng xếp tăng dần theo kiểu cột, giữ trạng thái bỏ chọn trước đó
        let lmModel = ColumnFilterModel(
            columnName: "Qty",
            daxType: .double,
            previewOptions: [ColumnFilterOption(id: 0, label: "3", literal: .number(3), count: 1)],
            previewRowCount: 1000,
            loadMoreHandler: { _, _ in
                DistinctValues(values: [.double(3), .blank, .double(-2), .double(0.5)], isComplete: true)
            }
        )
        lmModel.toggleOption(0) // Bỏ chọn 3
        await lmModel.loadMore()
        #expect(lmModel.options.map(\.label) == ["(null)", "-2", "0.5", "3"])
        #expect(lmModel.buildCommand() == .excludeValues(column: "Qty", values: [.number(3)]))
    }

    @Test("B-F4: Filter Rows sinh đúng #time, #duration và #datetimezone và lọc đúng dòng")
    func filterRowsParsesTimeDurationAndDateTimeZoneLiterals() async throws {
        // Time
        let timeState = await makeState(#"#table(type table [T = time], {{#time(13,0,0)}, {#time(14,0,0)}, {#time(15,0,0)}})"#)
        let timeCols = [FilterRowsColumnMeta(name: "T", daxType: .dateTime, sourceType: .time, suggestions: ["13:00:00"])]
        var timeModel = FilterRowsDialogModel(primaryColumn: "T", columns: timeCols, initialOperator: .greaterThan)
        timeModel.rows[0].valueText = "13:00:00"
        let timeCmd = try #require(timeModel.buildCommand())
        #expect(timeState.perform(timeCmd) == .applied)
        await timeState.refresh()
        let timeExpr = try #require(timeState.selectedQuery?.steps.last?.expression)
        #expect(timeExpr.contains("#time(13, 0, 0)"), "M: \(timeExpr)")
        #expect(timeState.preview?.rowCount == 2)

        // Duration
        let durState = await makeState(#"#table(type table [D = duration], {{#duration(1,2,3,4)}, {#duration(0,5,0,0)}, {#duration(-1,0,0,0)}})"#)
        let durCols = [FilterRowsColumnMeta(name: "D", daxType: .double, sourceType: .duration, suggestions: ["1.02:03:04"])]
        var durModel = FilterRowsDialogModel(primaryColumn: "D", columns: durCols, initialOperator: .equals)
        durModel.rows[0].valueText = "1.02:03:04"
        let durCmd = try #require(durModel.buildCommand())
        #expect(durState.perform(durCmd) == .applied)
        await durState.refresh()
        let durExpr = try #require(durState.selectedQuery?.steps.last?.expression)
        #expect(durExpr.contains("#duration(1, 2, 3, 4)"), "M: \(durExpr)")
        #expect(durState.preview?.rowCount == 1)

        // DateTimeZone
        let zoneState = await makeState(#"#table(type table [Z = datetimezone], {{#datetimezone(2025,1,2,13,4,5,7,0)}, {#datetimezone(2025,1,3,8,0,0,0,0)}})"#)
        let zoneCols = [FilterRowsColumnMeta(name: "Z", daxType: .string, sourceType: .dateTimeZone, suggestions: ["2025-01-02T13:04:05+07:00"])]
        var zoneModel = FilterRowsDialogModel(primaryColumn: "Z", columns: zoneCols, initialOperator: .equals)
        zoneModel.rows[0].valueText = "2025-01-02T13:04:05+07:00"
        let zoneCmd = try #require(zoneModel.buildCommand())
        #expect(zoneState.perform(zoneCmd) == .applied)
        await zoneState.refresh()
        let zoneExpr = try #require(zoneState.selectedQuery?.steps.last?.expression)
        #expect(zoneExpr.contains("#datetimezone(2025, 1, 2, 13, 4, 5, 7, 0)"), "M: \(zoneExpr)")
        #expect(zoneState.preview?.rowCount == 1)
    }
}
