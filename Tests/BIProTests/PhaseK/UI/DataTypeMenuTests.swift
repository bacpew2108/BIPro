import ColumnStore
import MEngine
import Testing
@testable import BIPro

@Suite("PhaseK — K2-B04: Đủ 12 kiểu dữ liệu và Using Locale")
struct DataTypeMenuTests {
    @Test("Tất cả 12 lệnh Data Type tạo đúng StepCommand.changeType với đúng MColumnType")
    func allTwelveDataTypeCommandsMapToMColumnType() throws {
        let expected: [(QueryRibbonCommand, MColumnType)] = [
            (.changeTypeDecimal, .decimal),
            (.changeTypeFixedDecimal, .fixedDecimal),
            (.changeTypeWholeNumber, .wholeNumber),
            (.changeTypePercentage, .percentage),
            (.changeTypeDateTime, .dateTime),
            (.changeTypeDate, .date),
            (.changeTypeTime, .time),
            (.changeTypeDateTimeZone, .dateTimeZone),
            (.changeTypeDuration, .duration),
            (.changeTypeText, .text),
            (.changeTypeLogical, .logical),
            (.changeTypeBinary, .binary),
        ]
        let ctx = QueryRibbonContext(selectedColumns: ["Input"], allColumns: ["Input"])
        for (command, targetType) in expected {
            #expect(command.isEnabled(context: ctx), "Lệnh \(command.rawValue) phải bật khi chọn cột")
            #expect(
                command.stepCommand(context: ctx) == .changeType([ColumnTypeChange(column: "Input", type: targetType)]),
                "Lệnh \(command.rawValue) phải sinh \(targetType)"
            )
            let emptyCtx = QueryRibbonContext(selectedColumns: [], allColumns: ["Input"])
            #expect(command.stepCommand(context: emptyCtx) == nil)
        }
    }

    @Test("Home và Transform Data Type đều có đủ 12 kiểu đúng thứ tự Desktop + Using Locale")
    func homeAndTransformMenusHaveAllTwelveTypesInDesktopOrder() throws {
        let expectedOrder: [QueryRibbonCommand] = [
            .changeTypeDecimal, .changeTypeFixedDecimal, .changeTypeWholeNumber, .changeTypePercentage,
            .changeTypeDateTime, .changeTypeDate, .changeTypeTime, .changeTypeDateTimeZone,
            .changeTypeDuration, .changeTypeText, .changeTypeLogical, .changeTypeBinary,
            .changeTypeUsingLocale,
        ]
        for id in ["home.dataType", "transform.dataType"] {
            let item = try #require(PQRibbonCatalog.allItems.first { $0.id == id })
            #expect(item.commands == expectedOrder, "Thứ tự Data Type của \(id) không khớp Desktop")
        }
    }

    @Test("Using Locale hỗ trợ đủ 12 MColumnType và gợi ý đúng kiểu mặc định theo cột")
    func usingLocaleSupportsAllTwelveTypes() {
        #expect(MColumnTypeCatalog.orderedTypes.count == 12)
        for type in MColumnTypeCatalog.orderedTypes {
            var ctx = QueryRibbonContext(selectedColumns: ["Input"], allColumns: ["Input"])
            ctx.localeColumnType = type
            ctx.culture = "en-US"
            #expect(
                QueryRibbonCommand.changeTypeUsingLocale.stepCommand(context: ctx)
                    == .changeType([ColumnTypeChange(column: "Input", type: type)], culture: "en-US")
            )
        }
        #expect(MColumnTypeCatalog.defaultType(for: .string, sourceType: nil) == .text)
        #expect(MColumnTypeCatalog.defaultType(for: .dateTime, sourceType: .date) == .date)
        #expect(MColumnTypeCatalog.defaultType(for: .dateTime, sourceType: .time) == .time)
        #expect(MColumnTypeCatalog.defaultType(for: .double, sourceType: .duration) == .duration)
        #expect(MColumnTypeCatalog.defaultType(for: .string, sourceType: .binary) == .binary)
        #expect(MColumnTypeCatalog.defaultType(for: .currency, sourceType: nil) == .fixedDecimal)
    }

    @Test("Menu biểu tượng kiểu ở đầu cột có đủ 12 kiểu + Using Locale và sinh đúng lệnh")
    func typeIconMenuProducesChangeTypeForColumn() throws {
        let items = GridContextMenuCatalog.typeIconMenu(for: "Input")
        #expect(items.count == 13)
        #expect(items.first?.action == .step(.changeType([ColumnTypeChange(column: "Input", type: .decimal)])))
        #expect(items.last?.action == .popover(.changeTypeUsingLocale))
        #expect(items.last?.separatorBefore == true)
    }
}
