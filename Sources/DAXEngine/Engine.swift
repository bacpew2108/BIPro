// Façade công khai của DAXEngine (lead). Từ đợt 2: execute và evaluate chạy thật; validate trả lỗi cú pháp.
import PBIXKit
import ColumnStore

public final class DAXEngine: Sendable {
    public let store: ColumnStore
    public let catalog: Catalog
    public let culture: String

    /// Engine cho model chỉ có cột (không có measure). Dùng cho test cột; measure của model cần `init(store:catalog:)`.
    public init(store: ColumnStore, culture: String = "en-US") {
        self.store = store
        self.catalog = Catalog(schema: store.schema)
        self.culture = culture
    }

    /// Engine đầy đủ: catalog gồm cả measure của model (ví dụ `Catalog(metadata:)`).
    public init(store: ColumnStore, catalog: Catalog, culture: String = "en-US") {
        self.store = store
        self.catalog = catalog
        self.culture = culture
    }

    /// Chạy một truy vấn DAX (DEFINE / EVALUATE / ORDER BY / START AT). Huỷ bằng Task.cancel().
    public func execute(_ query: String) async throws(DAXError) -> QueryResult {
        let parsed = try parseQuery(query)
        return try await QueryExecutor.execute(
            parsed,
            model: catalog,
            store: store,
            makeEvaluator: { Evaluator(store: self.store, catalog: $0) })
    }

    /// Đánh giá một measure dưới bộ lọc cho trước (dùng cho golden và CLI).
    /// `table` là bảng chủ của measure khi tên có thể trùng giữa các bảng.
    public func evaluate(measure: String, table: String?, filters: [FilterItem]) async throws(DAXError) -> Value {
        guard let found = catalog.measure(named: measure, table: table) else {
            throw DAXError(.unknownName, lt("không tìm thấy measure \"\(measure)\"", "measure \"\(measure)\" not found"))
        }
        let base = EvalContext(filter: FilterContext(items: filters).bound(to: catalog.schema), row: nil)
        let evaluator = Evaluator(store: store, catalog: catalog)
        return try evaluator.scalar(.measure(found.id), in: base)
    }

    /// Đánh giá chuỗi định dạng hiệu lực của measure (có xét `FormatStringExpression` của Calculation Group đang chọn).
    public func evaluateFormatString(measure: String, table: String?, filters: [FilterItem]) async throws(DAXError) -> String? {
        guard let found = catalog.measure(named: measure, table: table) else {
            throw DAXError(.unknownName, lt("không tìm thấy measure \"\(measure)\"", "measure \"\(measure)\" not found"))
        }
        let base = EvalContext(filter: FilterContext(items: filters).bound(to: catalog.schema), row: nil)
        let evaluator = Evaluator(store: store, catalog: catalog)
        return try evaluator.calculationFormatString(for: found.id, in: base)
    }

    /// Giá trị của cột tính toán `expression` trên bảng `table`, theo thứ tự dòng của bảng (Phase F, T081). Mỗi dòng đánh giá trong
    /// row context của chính dòng đó, bộ lọc rỗng (như Desktop tính cột khi làm mới), nên `RELATED`, `EARLIER`, `CALCULATE`
    /// (chuyển ngữ cảnh) dùng được.
    public func calculatedColumn(table: String, expression: String) throws(DAXError) -> [Value] {
        guard let schemaTable = store.schema.table(named: table) else {
            throw DAXError(.unknownName, lt("không tìm thấy bảng \"\(table)\"", "table \"\(table)\" not found"))
        }
        let bound = try Binder.bind(try parseExpression(expression), catalog: catalog, rowTable: schemaTable.id)
        let evaluator = Evaluator(store: store, catalog: catalog)
        let rows: RowSet
        do { rows = try store.allRows(schemaTable.id) } catch { throw DAXError(.runtime, lt("không đọc được bảng \"\(table)\": \(error)", "couldn't read table \"\(table)\": \(error)")) }
        var values: [Value] = []
        values.reserveCapacity(rows.count)
        try evaluator.iteratePhysical(schemaTable.id, rows, EvalContext()) { (ctx: EvalContext) throws(DAXError) in
            values.append(try evaluator.scalar(bound, in: ctx))
        }
        return values
    }

    /// Bảng tính toán: kết quả đầy đủ của biểu thức bảng `expression`, bộ lọc rỗng (Phase F, T081). Tên cột bỏ phần bảng
    /// (`'T'[Date]` → `Date`) như cột của bảng tính toán Desktop.
    public func calculatedTable(expression: String) throws(DAXError) -> ResultTable {
        try calculatedTableWithSources(expression: expression).table
    }

    /// Như `calculatedTable`, kèm tên đầy đủ của từng cột kết quả (`Bảng[Cột]` khi giữ nguồn gốc cột mô hình, `[Tên]` khi là cột mới):
    /// Desktop ghi tên này vào `Column.SourceColumn` của bảng tính toán và khớp cột kết quả theo nó (VM-F9b, T116).
    public func calculatedTableWithSources(expression: String) throws(DAXError) -> (table: ResultTable, sources: [String]) {
        let bound = try Binder.bind(try parseExpression(expression), catalog: catalog)
        let table = try Evaluator(store: store, catalog: catalog).table(bound, in: EvalContext())
        let names = table.columns.map { name -> String in
            guard name.hasSuffix("]"), let open = name.lastIndex(of: "[") else { return name }
            return String(name[name.index(after: open)..<name.index(before: name.endIndex)])
        }
        let sources = zip(names, table.lineage).map { name, lineage -> String in
            guard let lineage, let column = store.schema.column(lineage), let owner = store.schema.table(lineage.table) else { return "[\(name)]" }
            let bare = owner.name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } && !(owner.name.first?.isNumber ?? true)
            let table = bare ? owner.name : "'" + owner.name.replacingOccurrences(of: "'", with: "''") + "'"
            return "\(table)[\(column.name)]"
        }
        return (ResultTable(columns: names, rows: table.rows), sources)
    }

    /// Lỗi của một truy vấn cho editor (gạch chân): cú pháp, rồi lỗi tên và bind (cột, bảng, measure, hàm,
    /// số đối số). Không đánh giá gì nên nhanh và không chạm dữ liệu. Lỗi chỉ lộ ra khi chạy (kiểu, giá trị) không có ở đây.
    public func validate(_ expression: String) -> [DAXError] {
        do {
            let query = try parseQuery(expression)
            try QueryExecutor.check(query, model: catalog)
            return []
        } catch {
            return [error]
        }
    }
}
