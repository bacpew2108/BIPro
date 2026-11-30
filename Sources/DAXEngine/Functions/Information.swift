// Hàm thông tin (F-KIT ở đợt 2, F-FILTER ở đợt 3). ISFILTERED, ISCROSSFILTERED, HASONEVALUE và SELECTEDVALUE đọc
// filter context (architecture.md §4.6). Chữ ký do lead khai báo ở đợt 0. ISBLANK cài ở đợt 2.
//
// [SUY ĐOÁN] ISFILTERED(cột) đúng khi có mục cột trực tiếp, hoặc có bộ lọc theo bảng của bảng đó chưa chiếu cột này.
//   Cột nhóm của SUMMARIZECOLUMNS là mục cột trong ô nên cũng tính. Bộ lọc qua quan hệ không tính (không trực tiếp).
// [SUY ĐOÁN] ISCROSSFILTERED(X): R(bảng của X) khi bỏ bộ lọc trực tiếp trên bảng đó khác R(bảng) khi bỏ mọi bộ lọc.
//   Dòng BLANK ảo tính vào R, nên một bộ lọc làm dòng BLANK ảo biến mất cũng được coi là cross-filter.
// [SUY ĐOÁN] SELECTEDVALUE: khi chỉ có đúng một giá trị (kể cả BLANK) thì trả giá trị đó, không trả alt. Không thì trả
//   alt, hoặc BLANK nếu không có alt.
import ColumnStore
import PBIXKit

public enum InformationFunctions: FunctionFamily {
    public static let functions: [FunctionSpec] = [
        FunctionSpec(name: "ISBLANK", params: [.scalar("value")], impl: .scalar(InformationFunctions.isBlankBody)),
        FunctionSpec(name: "ISFILTERED", params: [.tableOrColumn("tableOrColumnName")], impl: .scalar(isFilteredBody)),
        FunctionSpec(name: "ISCROSSFILTERED", params: [.tableOrColumn("tableOrColumnName")], impl: .scalar(isCrossFilteredBody)),
        FunctionSpec(name: "HASONEVALUE", params: [.column("columnName")], impl: .scalar(hasOneValueBody)),
        FunctionSpec(name: "SELECTEDVALUE", params: [.column("columnName"), .scalar("alternateResult", optional: true)],
                     impl: .scalar(selectedValueBody)),
        FunctionSpec(name: "ISERROR", params: [.lazy("value")], impl: .scalar(isErrorBody)),
        FunctionSpec(name: "ISNUMBER", params: [.scalar("value")], impl: .scalar(isNumberBody)),
        FunctionSpec(name: "ISTEXT", params: [.scalar("value")], impl: .scalar(isTextBody)),
        FunctionSpec(name: "ISLOGICAL", params: [.scalar("value")], impl: .scalar(isLogicalBody)),
        // Phase L4-02 & L4-03: Calculation Groups & Fields Parameter
        FunctionSpec(name: "SELECTEDMEASURE", params: [], impl: .scalar(selectedMeasureBody)),
        FunctionSpec(name: "SELECTEDMEASURENAME", params: [], impl: .scalar(selectedMeasureNameBody)),
        FunctionSpec(name: "SELECTEDMEASUREFORMATSTRING", params: [], impl: .scalar(selectedMeasureFormatStringBody)),
        FunctionSpec(name: "ISSELECTEDMEASURE", params: [.lazy("measure", repeats: true)], impl: .scalar(isSelectedMeasureBody)),
        FunctionSpec(name: "NAMEOF", params: [.lazy("value")], impl: .scalar(nameOfBody)),
    ]

    /// ISBLANK chỉ đúng với BLANK thật. ISBLANK(0) là FALSE, ISBLANK("") là FALSE (architecture.md §5.5).
    static func isBlankBody(_ frame: CallFrame) throws(DAXError) -> Value {
        .boolean(try frame.scalar(0).isBlank)
    }

    /// ISFILTERED(cột | bảng): có bộ lọc trực tiếp trên cột, hoặc trên bảng (mục cột hoặc bộ lọc bảng).
    private static let isFilteredBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        switch try ffTarget(fkArg(frame, 0), evaluator) {
        case .column(let column):
            return .boolean(frame.ctx.filter.isFiltered(column))
        case .table(let table):
            return .boolean(frame.ctx.filter.isFiltered(table: table))
        }
    }

    /// ISCROSSFILTERED(cột | bảng): R(T) có bị bộ lọc từ bảng khác làm thay đổi không. Bộ lọc trực tiếp trên T được bỏ
    /// trước khi so, nên chỉ bộ lọc lan truyền tới T mới làm kết quả TRUE.
    private static let isCrossFilteredBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        let store = evaluator.store
        let table: TableID
        switch try ffTarget(fkArg(frame, 0), evaluator) {
        case .column(let column): table = column.table
        case .table(let target): table = target
        }
        let columns = try ffSchemaColumns(table, store)
        let withOthers = try frame.ctx.filter.removingColumns(columns)
            .visibleRows(in: store, table: table, overrides: [])
        let unfiltered = try frame.ctx.filter.removingAll()
            .visibleRows(in: store, table: table, overrides: [])
        return .boolean(withOthers != unfiltered)
    }

    /// HASONEVALUE(cột): VALUES(cột) có đúng một giá trị (BLANK được tính là một giá trị).
    private static let hasOneValueBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        let column = try ffColumnArgument(fkArg(frame, 0))
        return .boolean(try frame.ctx.filter.hasOneValue(column, in: evaluator.store))
    }

    /// SELECTEDVALUE(cột[, alt]): giá trị duy nhất của cột, hoặc alt (BLANK nếu không có alt) khi không có đúng một giá trị.
    private static let selectedValueBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        let column = try ffColumnArgument(fkArg(frame, 0))
        let values = try evaluator.visibleValues(of: column, in: frame.ctx)
        if values.count == 1 { return values[0] }
        if frame.isBlankArgument(1) { return .blank }
        return try frame.scalar(1)
    }

    /// ISERROR(value): TRUE nếu đánh giá value ném DAXError (trừ .cancelled).
    private static let isErrorBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        do throws(DAXError) {
            _ = try frame.scalar(0)
            return .boolean(false)
        } catch {
            if error.kind == .cancelled { throw error }
            return .boolean(true)
        }
    }

    /// ISNUMBER(value): TRUE với integer, double, currency, dateTime (DAX coi ngày là số serial); FALSE với string/bool/BLANK.
    private static let isNumberBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        switch try frame.scalar(0) {
        case .integer, .double, .currency, .dateTime: return .boolean(true)
        case .blank, .string, .boolean: return .boolean(false)
        }
    }

    /// ISTEXT(value): chỉ TRUE với .string (BLANK là FALSE).
    private static let isTextBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        if case .string = try frame.scalar(0) { return .boolean(true) }
        return .boolean(false)
    }

    /// ISLOGICAL(value): chỉ TRUE với .boolean (1 và BLANK là FALSE).
    private static let isLogicalBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        if case .boolean = try frame.scalar(0) { return .boolean(true) }
        return .boolean(false)
    }

    // MARK: - Calculation Groups & Fields Parameter (Phase L4)

    /// SELECTEDMEASURE(): đánh giá measure đang được Calculation Group bao bọc dưới ngữ cảnh lọc hiện tại.
    private static let selectedMeasureBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        return try evaluator.evaluateSelectedMeasure(in: frame.ctx)
    }

    /// SELECTEDMEASURENAME(): tên của measure đang nằm trong ngữ cảnh Calculation Group.
    private static let selectedMeasureNameBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        guard let current = evaluator.selectedMeasureStack.last else { return .blank }
        return .string(current.name)
    }

    /// SELECTEDMEASUREFORMATSTRING(): chuỗi định dạng gốc của measure đang nằm trong ngữ cảnh Calculation Group.
    private static let selectedMeasureFormatStringBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        guard let current = evaluator.selectedMeasureStack.last else { return .blank }
        return current.formatString.map(Value.string) ?? .blank
    }

    /// ISSELECTEDMEASURE(M1, M2, ...): TRUE nếu measure hiện tại trùng tên (không phân biệt hoa thường) với bất kỳ tham số nào.
    private static let isSelectedMeasureBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        guard let current = evaluator.selectedMeasureStack.last else { return .boolean(false) }
        for arg in frame.args {
            guard let expr = arg else { continue }
            switch expr {
            case .measure(let id):
                if let m = evaluator.catalog.measure(id),
                   m.name.caseInsensitiveCompare(current.name) == .orderedSame {
                    return .boolean(true)
                }
            case .literal(.string(let name)):
                if name.caseInsensitiveCompare(current.name) == .orderedSame {
                    return .boolean(true)
                }
            default:
                continue
            }
        }
        return .boolean(false)
    }

    /// NAMEOF('Table'[ColumnOrMeasure]): trả về chuỗi tên đầy đủ chuẩn DAX cho Fields Parameter.
    private static let nameOfBody: FunctionSpec.ScalarBody = { (frame: CallFrame) throws(DAXError) -> Value in
        let evaluator = try fkEvaluator(frame)
        guard let arg = frame.args.first ?? nil else {
            throw DAXError(.arity, lt("NAMEOF cần 1 tham chiếu cột hoặc measure", "NAMEOF requires 1 column or measure reference"))
        }
        func quotedTable(_ name: String) -> String {
            "'" + name.replacingOccurrences(of: "'", with: "''") + "'"
        }
        switch arg {
        case .column(let colID):
            guard let table = evaluator.catalog.schema.table(colID.table),
                  let col = evaluator.catalog.schema.column(colID) else {
                throw DAXError(.unknownName, lt("Không tìm thấy cột cho NAMEOF", "Column not found for NAMEOF"))
            }
            return .string("\(quotedTable(table.name))[\(col.name)]")
        case .measure(let measureID):
            guard let m = evaluator.catalog.measure(measureID) else {
                throw DAXError(.unknownName, lt("Không tìm thấy measure cho NAMEOF", "Measure not found for NAMEOF"))
            }
            return .string("\(quotedTable(m.table))[\(m.name)]")
        default:
            throw DAXError(.expectedColumnRef, lt("NAMEOF chỉ nhận tham chiếu cột hoặc measure", "NAMEOF requires a column or measure reference"))
        }
    }
}
