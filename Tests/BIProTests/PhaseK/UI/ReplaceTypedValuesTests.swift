// G-5: Replace Values và Replace Errors trên cột Time, Duration, DateTimeZone nhận đúng chữ mà lưới hiển thị.
import ColumnStore
import Foundation
@testable import MEngine
import Testing
@testable import BIPro

@MainActor
@Suite struct ReplaceTypedValuesTests {
    private func state(_ source: String) async -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: source)]), base: nil)
        await state.refresh()
        return state
    }

    private func context(_ table: TableData, columns selected: [String]) -> QueryRibbonContext {
        var types: [String: DAXType] = [:]
        var sources: [String: MSourceType] = [:]
        for column in table.columns {
            types[column.name] = column.data.type
            if let source = column.sourceType { sources[column.name] = source }
        }
        var context = QueryRibbonContext(selectedColumns: selected, columnTypes: types, allColumns: table.columns.map(\.name))
        context.dateColumns = Set(table.columns.filter { $0.sourceType == .date }.map(\.name))
        context.columnSourceTypes = sources
        return context
    }

    /// Chữ menu ô điền sẵn vào "Giá trị cần tìm".
    private func cellText(_ table: TableData, row: Int) -> String {
        let value = table.value(row: row, column: 0)
        if let special = NavigatorFormat.sourceCell(value, table.columns[0].sourceType) { return special }
        if case .string(let text) = value { return text }
        return "\(value)"
    }

    nonisolated static let samples: [(type: String, source: MSourceType, old: String, new: String)] = [
        ("time", .time, "#time(13,0,0)", "#time(14,30,15.5)"),
        ("duration", .duration, "#duration(1,2,3,4)", "#duration(0,1,0,0)"),
        ("duration", .duration, "#duration(0,0,0,0.5)", "#duration(-2,-3,-4,-5)"),
        ("datetimezone", .dateTimeZone, "#datetimezone(2025,1,2,3,4,5,7,0)", "#datetimezone(2025,2,2,3,4,5,-5,-30)"),
    ]

    @Test(arguments: samples.indices)
    func replaceValuesFromTheCellTextReplacesThatValue(index: Int) async throws {
        let sample = Self.samples[index]
        let state = await state("#table(type table [V = nullable \(sample.type)], {{\(sample.old)}, {\(sample.new)}})")
        let table = try #require(state.preview)
        var context = context(table, columns: ["V"])
        context.replaceOld = cellText(table, row: 0)
        context.replaceNew = cellText(table, row: 1)
        let command = try #require(QueryRibbonCommand.replaceValue.stepCommand(context: context),
                                   "\(context.replaceOld ?? "") → \(context.replaceNew ?? "")")
        #expect(state.perform(command) == .applied)
        await state.refresh()
        #expect(state.errorMessage == nil)
        let result = try #require(state.preview)
        #expect(result.value(row: 0, column: 0) == result.value(row: 1, column: 0),
                "M: \(state.selectedQuery?.steps.last?.expression ?? "")")
        #expect(result.columns[0].sourceType == sample.source)
    }

    @Test(arguments: samples.indices)
    func replaceErrorsPutsTheTypedValueInTheCell(index: Int) async throws {
        let sample = Self.samples[index]
        let state = await state("#table(type table [V = nullable \(sample.type)], {{\(sample.old)}, {\(sample.new)}, {error \"bad\"}})")
        let table = try #require(state.preview)
        var context = context(table, columns: ["V"])
        context.replaceErrorText = cellText(table, row: 1)
        let command = try #require(QueryRibbonCommand.replaceErrors.stepCommand(context: context), "\(context.replaceErrorText ?? "")")
        #expect(state.perform(command) == .applied)
        await state.refresh()
        #expect(state.errorMessage == nil)
        let result = try #require(state.preview)
        #expect(result.value(row: 2, column: 0) == result.value(row: 1, column: 0),
                "M: \(state.selectedQuery?.steps.last?.expression ?? "")")
        #expect(result.columns[0].sourceType == sample.source)
    }

    @Test(arguments: ["time", "duration", "datetimezone"])
    func emptyAndNullTextMeanNullAndOtherTextIsRejected(type: String) async throws {
        let value = type == "time" ? "#time(1,0,0)" : type == "duration" ? "#duration(0,1,0,0)" : "#datetimezone(2025,1,2,3,4,5,7,0)"
        let state = await state("#table(type table [V = nullable \(type)], {{\(value)}})")
        var context = context(try #require(state.preview), columns: ["V"])
        for text in ["(null)", "null", ""] {
            context.replaceOld = text
            context.replaceNew = text
            #expect(QueryRibbonCommand.replaceValue.stepCommand(context: context) == .replaceValue(old: .null, new: .null, columns: ["V"]))
        }
        context.replaceOld = "abc"
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: context) == nil)
        context.replaceErrorText = "abc"
        #expect(QueryRibbonCommand.replaceErrors.stepCommand(context: context) == nil)
    }

    /// Time và DateTime cùng là `.dateTime` trong DAX nhưng không thay chung một giá trị được.
    @Test func replaceValuesNeedsColumnsOfOneKind() async throws {
        let state = await state("""
        #table(type table [T = time, U = time, W = datetime, Z = datetimezone, S = text],
            {{#time(1,0,0), #time(2,0,0), #datetime(2025,1,1,1,0,0), #datetimezone(2025,1,2,3,4,5,7,0), "a"}})
        """)
        let table = try #require(state.preview)
        func canReplace(_ columns: [String], _ text: String) -> Bool {
            var context = context(table, columns: columns)
            context.replaceOld = text
            context.replaceNew = text
            return QueryRibbonCommand.replaceValue.stepCommand(context: context) != nil
        }
        #expect(canReplace(["T", "U"], "01:00:00"))
        #expect(!canReplace(["T", "W"], "01:00:00"))
        #expect(!canReplace(["T", "W"], "2025-01-01"))
        #expect(!canReplace(["Z", "S"], "2025-01-02T03:04:05+07:00"))
    }

    /// Binary chỉ thay được bằng null: chữ "Binary" của lưới hay chữ khác sẽ thành bước lỗi.
    @Test func binaryColumnsOnlyTakeNull() async throws {
        let state = await state(#"#table(type table [B = binary, S = text], {{Binary.FromText("YWI="), "a"}})"#)
        let table = try #require(state.preview)
        var binary = context(table, columns: ["B"])
        for text in ["Binary", "YWI=", "a"] {
            binary.replaceOld = text
            binary.replaceNew = text
            binary.replaceErrorText = text
            #expect(QueryRibbonCommand.replaceValue.stepCommand(context: binary) == nil, "\(text)")
            #expect(QueryRibbonCommand.replaceErrors.stepCommand(context: binary) == nil, "\(text)")
        }
        binary.replaceErrorText = "(null)"
        #expect(QueryRibbonCommand.replaceErrors.stepCommand(context: binary)
            == .replaceErrors([ErrorReplacement(column: "B", value: .null)]))
        var mixed = context(table, columns: ["S", "B"])
        mixed.replaceOld = "a"
        mixed.replaceNew = "b"
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: mixed) == nil)
    }

    /// Menu chuột phải nhiều cột không mời Replace Values khi các cột khác loại.
    @Test func columnMenuOffersReplaceOnlyForColumnsOfOneKind() async throws {
        let state = await state("""
        #table(type table [T = time, U = time, W = datetime],
            {{#time(1,0,0), #time(2,0,0), #datetime(2025,1,1,1,0,0)}})
        """)
        let table = try #require(state.preview)
        func replaceEnabled(_ columns: [String]) -> Bool? {
            let items = GridContextMenuCatalog.headerMenu(clickedColumn: columns[0], context: context(table, columns: columns))
            return items.first { $0.id == "replaceValues" }?.isEnabled
        }
        #expect(replaceEnabled(["T", "U"]) == true)
        #expect(replaceEnabled(["T", "W"]) == false)
    }
}
