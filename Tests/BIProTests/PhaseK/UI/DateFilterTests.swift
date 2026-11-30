// V-7 (lọc ngày) và V-15 (Sum, Product). Menu, toán tử và mã M chép từ Power BI Desktop 2.160:
// docs/phase-k-evidence/dot1/lead/desktop/QUAN-SAT-UI.md, lượt 3.

import ColumnStore
import Foundation
@testable import MEngine
import PBIXKit
import Testing
@testable import BIPro

@MainActor
@Suite struct DateFilterTests {
    private func state(_ source: String) async -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: source)]), base: nil)
        await state.refresh()
        return state
    }

    private func expression(of command: StepCommand) -> String {
        StepFactory.steps(for: command, after: "Source", existingNames: ["Source"]).first?.expression ?? ""
    }

    private func entries(_ source: MSourceType) -> [ColumnFilterOperatorMenuEntry] {
        ColumnFilterModel.filterSubmenuEntries(for: source == .dateTimeZone ? .string : .dateTime, sourceType: source)
    }

    // MARK: Menu

    @Test(arguments: [MSourceType.date, .dateTime, .dateTimeZone])
    func dateColumnMenuMatchesDesktop(source: MSourceType) {
        let menu = entries(source)
        let drawn = menu.map { ($0.separatorBefore ? "| " : "") + $0.title.en }
        #expect(drawn == ["Equals…", "| Before…", "After…", "Between…", "| In the Next…", "In the Previous…", "| Is Earliest", "Is Latest",
                          "| Is Not Earliest", "Is Not Latest", "| Year", "Quarter", "Month", "Week", "Day", "Hour", "Minute", "Second",
                          "| Custom Filter…"])
    }

    nonisolated static let submenus: [(String, [String], [String])] = [
        ("Year", ["Next Year", "This Year", "Last Year", "Year To Date"],
         ["Date.IsInNextYear([D])", "Date.IsInCurrentYear([D])", "Date.IsInPreviousYear([D])", "Date.IsInYearToDate([D])"]),
        ("Quarter", ["Next Quarter", "This Quarter", "Last Quarter", "| Quarter 1", "Quarter 2", "Quarter 3", "Quarter 4"],
         ["Date.IsInNextQuarter([D])", "Date.IsInCurrentQuarter([D])", "Date.IsInPreviousQuarter([D])", "Date.QuarterOfYear([D]) = 1",
          "Date.QuarterOfYear([D]) = 2", "Date.QuarterOfYear([D]) = 3", "Date.QuarterOfYear([D]) = 4"]),
        ("Month", ["Next Month", "This Month", "Last Month", "| January", "February", "March", "April", "May", "June", "July", "August",
                   "September", "October", "November", "December"],
         ["Date.IsInNextMonth([D])", "Date.IsInCurrentMonth([D])", "Date.IsInPreviousMonth([D])"] + (1...12).map { "Date.Month([D]) = \($0)" }),
        ("Week", ["Next Week", "This Week", "Last Week"],
         ["Date.IsInNextWeek([D])", "Date.IsInCurrentWeek([D])", "Date.IsInPreviousWeek([D])"]),
        ("Day", ["Tomorrow", "Today", "Yesterday"], ["Date.IsInNextDay([D])", "Date.IsInCurrentDay([D])", "Date.IsInPreviousDay([D])"]),
        ("Hour", ["Next Hour", "This Hour", "Last Hour"],
         ["DateTime.IsInNextHour([D])", "DateTime.IsInCurrentHour([D])", "DateTime.IsInPreviousHour([D])"]),
        ("Minute", ["Next Minute", "This Minute", "Last Minute"],
         ["DateTime.IsInNextMinute([D])", "DateTime.IsInCurrentMinute([D])", "DateTime.IsInPreviousMinute([D])"]),
        ("Second", ["Next Second", "This Second", "Last Second"],
         ["DateTime.IsInNextSecond([D])", "DateTime.IsInCurrentSecond([D])", "DateTime.IsInPreviousSecond([D])"]),
    ]

    @Test(arguments: submenus)
    func periodSubmenuWritesDesktopFormulas(title: String, items: [String], predicates: [String]) throws {
        let submenu = try #require(entries(.date).first { $0.title.en == title })
        #expect(submenu.children.map { ($0.separatorBefore ? "| " : "") + $0.title.en } == items)
        let formulas = submenu.children.map { $0.command(for: "D").map(expression(of:)) ?? "" }
        #expect(formulas == predicates.map { "Table.SelectRows(Source, each \($0))" })
    }

    @Test func nextAndPreviousOpenTheDialogAndExtremesRunAtOnce() throws {
        let menu = entries(.date)
        let next = try #require(menu.first { $0.title.en == "In the Next…" })
        #expect(next.command(for: "D") == nil && next.initialOperator == .isInNext)
        #expect(menu.first { $0.title.en == "In the Previous…" }?.initialOperator == .isInPrevious)
        let latest = try #require(menu.first { $0.title.en == "Is Not Latest" })
        #expect(latest.command(for: "D") == .filterExtreme(column: "D", latest: true, excludes: true))
        #expect(entries(.time).allSatisfy { $0.children.isEmpty })
    }

    // MARK: Hộp Filter Rows

    private func dialog(_ source: MSourceType, _ op: FilterOperator = .equals) -> FilterRowsDialogModel {
        FilterRowsDialogModel(primaryColumn: "D",
                              columns: [FilterRowsColumnMeta(name: "D", daxType: .dateTime, sourceType: source, suggestions: [])],
                              initialOperator: op)
    }

    @Test func dialogOffersDesktopOperatorsPerColumnType() {
        let date = dialog(.date)
        #expect(date.operators(for: "D").map { date.operatorTitle($0, for: "D").en } == [
            "equals", "does not equal", "is before", "is before or equal to", "is after", "is after or equal to", "is in the next",
            "is in the previous", "is earliest", "is latest", "is not earliest", "is not latest", "is in year", "is in quarter",
            "is in month", "is in week", "is in day", "is in hour", "is in minute", "is in second",
        ])
        let time = dialog(.time)
        #expect(time.operators(for: "D").map { time.operatorTitle($0, for: "D").en } == [
            "equals", "does not equal", "is greater than", "is greater than or equal to", "is less than", "is less than or equal to",
            "is earliest", "is latest", "is not earliest", "is not latest",
        ])
        #expect(DateUnit.allCases.map { $0.pluralTitle.en }
            == ["years", "quarters", "months", "weeks", "days", "hours", "minutes", "seconds"])
        #expect(DatePeriod.choices(for: .year).map { $0.title(for: .year).en } == ["Last Year", "This Year", "Next Year", "Year To Date"])
    }

    @Test func nextAndPreviousTakeACountAndAUnit() throws {
        var model = dialog(.date, .isInNext)
        let first = model.rows[0].id
        #expect(model.rows[0].unit == .day)
        #expect(!model.canSwitchToAdvanced)
        #expect(model.buildCommand() == nil)
        for invalid in ["0", "-1", "1.5", "abc"] {
            model.setValueText(invalid, for: first)
            #expect(model.buildCommand() == nil, "\(invalid)")
        }
        model.setValueText("3", for: first)
        #expect(expression(of: try #require(model.buildCommand())) == "Table.SelectRows(Source, each Date.IsInNextNDays([D], 3))")
        model.setOperator(.isInPrevious, for: first)
        model.setUnit(.week, for: first)
        model.setValueText("1", for: first)
        #expect(expression(of: try #require(model.buildCommand())) == "Table.SelectRows(Source, each Date.IsInPreviousNWeeks([D], 1))")
        model.setUnit(.hour, for: first)
        #expect(expression(of: try #require(model.buildCommand()))
            == "Table.SelectRows(Source, each DateTime.IsInPreviousNHours([D], 1))")
    }

    @Test func periodOperatorStartsAtTheFirstChoice() throws {
        var model = dialog(.date)
        let first = model.rows[0].id
        model.setOperator(.isInYear, for: first)
        #expect(model.canSwitchToAdvanced)
        #expect(expression(of: try #require(model.buildCommand())) == "Table.SelectRows(Source, each Date.IsInPreviousYear([D]))")
        model.setPeriod(.yearToDate, for: first)
        #expect(expression(of: try #require(model.buildCommand())) == "Table.SelectRows(Source, each Date.IsInYearToDate([D]))")
        model.setOperator(.isInQuarter, for: first)
        #expect(model.rows[0].period == .previous)
        model.setPeriod(.number(2), for: first)
        #expect(expression(of: try #require(model.buildCommand())) == "Table.SelectRows(Source, each Date.QuarterOfYear([D]) = 2)")
    }

    @Test func earliestOrLatestDeclaresBothBoundsLikeDesktop() throws {
        var model = dialog(.date, .isEarliest)
        model.basicJoin = .or
        model.setOperator(.isLatest, for: model.rows[1].id)
        #expect(expression(of: try #require(model.buildCommand()))
            == "Table.SelectRows(Source, let earliest = List.Min(Source[D]), latest = List.Max(Source[D]) in each [D] = earliest or [D] = latest)")
    }

    // MARK: Chạy trên dữ liệu

    @Test func relativeAndExtremeFiltersRunOnZonedColumns() async throws {
        try await MClock.$fixed.withValue(MClock.Instant(serial: 46_355.5, offsetMinutes: 420)) {
            let state = await state("""
            #table(type table [D = nullable datetimezone],
                {{#datetimezone(2026, 11, 29, 8, 0, 0, 7, 0)}, {#datetimezone(2026, 3, 9, 8, 0, 0, 7, 0)}, {null}})
            """)
            let march = try #require(entries(.dateTimeZone).first { $0.title.en == "Month" }?.children.first { $0.title.en == "March" })
            #expect(state.perform(try #require(march.command(for: "D"))) == .applied)
            await state.refresh()
            #expect(state.errorMessage == nil, "\(state.errorMessage ?? "")")
            #expect(state.preview?.rowCount == 1)
            state.selectStep(0)
            await state.refresh()
            var model = dialog(.dateTimeZone, .isEarliest)
            model.basicJoin = .or
            model.setOperator(.isInDay, for: model.rows[1].id)
            model.setPeriod(.current, for: model.rows[1].id)
            #expect(state.perform(try #require(model.buildCommand()), confirmInsert: true) == .applied)
            await state.refresh()
            #expect(state.errorMessage == nil, "\(state.errorMessage ?? "")")
            #expect(state.preview?.rowCount == 2)
        }
    }

    // MARK: V-15: Sum, Product trên nhiều cột số

    @Test func numericColumnMenuOffersSumAndProduct() async throws {
        let state = await state("""
        #table(type table [I = Int64.Type, N = number, S = text], {{1, 1, "a"}, {2, 2.5, "b"}, {null, null, "c"}})
        """)
        var context = QueryRibbonContext(selectedColumns: ["I", "N"], columnTypes: ["I": .integer, "N": .double, "S": .string],
                                         allColumns: ["I", "N", "S"])
        let items = GridContextMenuCatalog.headerMenu(clickedColumn: "I", context: context)
        // Desktop: | Merge Columns, Sum, Product | Group By (Merge Columns đã hoàn thiện ở Đợt 2).
        let ids = items.map(\.id)
        let transform = try #require(ids.firstIndex(of: "transform"))
        #expect(Array(ids[(transform + 1)...(transform + 4)]) == ["mergeColumns", "sum", "product", "groupBy"])
        #expect(items.filter { ["mergeColumns", "sum", "product", "groupBy"].contains($0.id) }.map(\.separatorBefore) == [true, false, false, true])
        let expected = [
            "sum": #"Table.AddColumn(Source, "Addition", each List.Sum({[I], [N]}), type number)"#,
            "product": #"Table.AddColumn(Source, "Multiplication", each List.Product({[I], [N]}), type number)"#,
        ]
        for (id, formula) in expected {
            guard case .step(let command)? = items.first(where: { $0.id == id })?.action else { Issue.record("\(id)"); continue }
            let step = try #require(StepFactory.steps(for: command, after: "Source", existingNames: ["Source"]).first)
            #expect(step.expression == formula)
            #expect(step.name == (id == "sum" ? "Inserted Sum" : "Inserted Multiplication"))
        }
        guard case .step(let product)? = items.first(where: { $0.id == "product" })?.action else { return }
        #expect(state.perform(product) == .applied)
        await state.refresh()
        #expect(state.errorMessage == nil, "\(state.errorMessage ?? "")")
        #expect(state.preview?.value(row: 1, column: 3) == .double(5))
        #expect(state.preview?.value(row: 2, column: 3) == .blank)

        context.selectedColumns = ["I", "S"]
        #expect(!GridContextMenuCatalog.headerMenu(clickedColumn: "I", context: context).contains { $0.id == "sum" || $0.id == "product" })
    }
}
