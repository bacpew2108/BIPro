// Phase F (T039): nạp các mục đã chọn trong Navigator thành `LoadedTable` (chưa đụng mô hình).
// Áp vào mô hình (hoàn tác, ModelEditor) là việc của T021, cùng file này. Hợp đồng: specs/010-f-get-data-power-query-t3/data-model.md.

import Foundation
import ColumnStore
import Connectors
import MEngine
import PBIXKit

/// Bảng đã nạp từ nguồn, đang chờ đưa vào mô hình. `data` giữ trong bộ nhớ đến khi lưu.
public struct LoadedTable: Identifiable, Sendable {
    public enum Status: Sendable, Equatable { case new, replaced, unchanged }

    public let id: UUID
    /// Tên bảng trong mô hình (đã khử trùng).
    public let name: String
    /// Tên truy vấn Power Query nạp bảng này (cùng tên bảng khi tạo mới).
    public let queryName: String
    public let data: TableData
    public let status: Status
    /// Mục nguồn đã nạp; `nil` cho bảng không có nguồn ghi lại (test, dữ liệu nhập tay).
    public let origin: LoadedOrigin?
    /// Biểu thức M đầy đủ của truy vấn (Query Editor đã sửa); `nil` thì dựng từ `origin`.
    public let queryText: String?

    public init(id: UUID = UUID(), name: String, queryName: String? = nil, data: TableData, status: Status = .new,
                origin: LoadedOrigin? = nil, queryText: String? = nil) {
        self.id = id
        self.name = name
        self.queryName = queryName ?? name
        self.data = data
        self.status = status
        self.origin = origin
        self.queryText = queryText
    }

    /// Các bước M ban đầu của truy vấn nạp bảng này (Desktop sinh: Source, Navigation, Promoted Headers, Changed Type).
    var initialSteps: [QueryStep] { origin.map { SourceQuery.steps(for: $0, data: data) } ?? [] }

    /// `Partition.QueryDefinition` ghi vào file: văn bản truy vấn đã sửa, hoặc M ban đầu dựng từ nguồn; `nil` khi không có nguồn.
    var queryDefinition: String? {
        if let queryText { return queryText }
        let steps = initialSteps
        guard let last = steps.last else { return nil }
        return MQuery(steps: steps.map { MStep(name: $0.name, expression: $0.expression) }, resultName: last.name).source
    }
}

/// Đặt tên bảng khi nạp.
public enum TableNaming {
    /// Tên chưa dùng: `base`, nếu trùng (không phân biệt hoa thường, như tên bảng tabular) thì `base (2)`, `base (3)`…
    /// Hậu tố " (n)" bắt đầu từ 2 như Desktop (`Query1 (2)`, `sales_2026 (2)`: docs/phase-f-evidence/vm-f8/QUAN-SAT.md); so tên không
    /// phân biệt hoa thường là [SUY ĐOÁN].
    public static func uniqueName(_ base: String, taken: Set<String>) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespaces)
        let root = trimmed.isEmpty ? "Table" : trimmed
        let lowered = Set(taken.map { $0.lowercased() })
        if !lowered.contains(root.lowercased()) { return root }
        var n = 2
        while lowered.contains("\(root) (\(n))".lowercased()) { n += 1 }
        return "\(root) (\(n))"
    }
}

/// Tạo nguồn từ loại và địa chỉ người dùng chọn.
public enum SourceFactory {
    public static func make(kind: SourceKind, location: String) throws -> any DataSource {
        try make(kind: kind, location: location, credentials: .shared)
    }

    /// PostgreSQL: `location` = `máy:cổng;csdl`, có câu SQL thì thêm sau dòng mới (`PostgresLocation`); thông tin đăng nhập lấy theo máy
    /// chủ từ `credentials`, chưa có thì báo lỗi xác thực (giao diện hỏi tên và mật khẩu).
    public static func make(kind: SourceKind, location: String, credentials: CredentialVault) throws -> any DataSource {
        let url = URL(fileURLWithPath: location)
        switch kind {
        case .csv: return CSVSource(url: url)
        case .excel: return ExcelSource(url: url)
        case .json: return JsonQuerySource(url: url)
        case .sqlite: return SQLiteSource(url: url)
        case .parquet: return ParquetSource(url: url)
        case .folder: return FolderSource(url: url)
        case .web:
            guard let webURL = URL(string: location.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let scheme = webURL.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                throw SourceError.unreadable(biN("Địa chỉ Web không hợp lệ: \(location)", "Invalid Web URL: \(location)"))
            }
            let key = WebSource.credentialKey(for: webURL)
            let auth = CredentialVault.web.credential(for: key).map(WebAuthConfig.fromVaultCredential) ?? WebAuthConfig()
            return WebSource(url: webURL, auth: auth)
        case .odata:
            guard let odataURL = URL(string: location.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let scheme = odataURL.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                throw SourceError.unreadable(biN("Địa chỉ OData không hợp lệ: \(location)", "Invalid OData URL: \(location)"))
            }
            let key = WebSource.credentialKey(for: odataURL)
            let auth = CredentialVault.web.credential(for: key).map(WebAuthConfig.fromVaultCredential) ?? WebAuthConfig()
            return ODataSource(serviceURL: odataURL, auth: auth)
        case .postgres:
            let parsed = PostgresLocation(location)
            guard let credential = credentials.credential(for: parsed.address.server) else {
                throw SourceError.authentication(biN("Cần thông tin đăng nhập để kết nối tới máy chủ PostgreSQL \(parsed.address.server).", "Credentials are required to connect to the PostgreSQL server \(parsed.address.server)."))
            }
            return PostgresSource(address: parsed.address, credential: credential, query: parsed.sql)
        case .mysql:
            let parsed = PostgresLocation(location)
            let addr = MySQLAddress(server: parsed.address.server, database: parsed.address.database)
            let vault = credentials === CredentialVault.shared ? CredentialVault.mysql : credentials
            guard let credential = vault.credential(for: addr.server) else {
                throw SourceError.authentication(biN("Cần thông tin đăng nhập để kết nối tới máy chủ MySQL \(addr.server).", "Credentials are required to connect to the MySQL server \(addr.server)."))
            }
            return MySQLSource(address: addr, credential: credential, query: parsed.sql)
        case .sqlServer:
            let parsed = PostgresLocation(location)
            let addr = SQLServerAddress(server: parsed.address.server, database: parsed.address.database)
            let vault = credentials === CredentialVault.shared ? CredentialVault.sqlServer : credentials
            guard let credential = vault.credential(for: addr.server) else {
                throw SourceError.authentication(biN("Cần thông tin đăng nhập để kết nối tới máy chủ SQL Server \(addr.server).", "Credentials are required to connect to the SQL Server \(addr.server)."))
            }
            return SQLServerSource(address: addr, credential: credential, query: parsed.sql)
        }
    }
}

/// Địa chỉ PostgreSQL trong `NavigatorState.location`: `máy:cổng;csdl`, rồi câu SQL (nếu có) sau dòng mới đầu tiên.
public struct PostgresLocation: Equatable, Sendable {
    public let address: PostgresAddress
    public let sql: String?

    public init(address: PostgresAddress, sql: String?) {
        self.address = address
        let trimmed = sql?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.sql = trimmed.isEmpty ? nil : trimmed
    }

    public init(_ location: String) {
        let parts = location.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let head = String(parts.first ?? "")
        self.init(address: PostgresAddress(location: head) ?? PostgresAddress(server: head, database: ""),
                  sql: parts.count > 1 ? String(parts[1]) : nil)
    }

    public var location: String { sql.map { "\(address.location)\n\($0)" } ?? address.location }
}

/// Thông điệp tiếng Việt cho người dùng từ lỗi đọc nguồn. Không bao giờ chứa mật khẩu (contract data-source, bất biến 5).
public enum SourceMessage {
    public static func text(for error: Error) -> String {
        guard let source = error as? SourceError else {
            return biN("Không đọc được nguồn: \(error.localizedDescription)", "Couldn't read the source: \(error.localizedDescription)")
        }
        switch source {
        case .unreadable(let reason), .encoding(let reason): return reason
        case .empty: return biN("Nguồn không có dữ liệu để nạp.", "The source has no data to load.")
        case .unsupported(let what): return biN("Chưa hỗ trợ: \(what).", "Not supported yet: \(what).")
        case .cancelled: return biN("Đã huỷ.", "Cancelled.")
        case .authentication(let reason), .insecureConnection(let reason): return reason
        }
    }
}

public enum TableLoader {
    /// Nạp tuần tự từng mục. Tiến độ chung 0...1 (mục i đóng góp 1/n). Huỷ (`Task.cancel()`) ném `SourceError.cancelled`
    /// và không trả bảng nào. Tên bảng khử trùng với `existingNames` và với nhau.
    public static func load(
        _ items: [any SourceItem],
        existingNames: Set<String>,
        source: (kind: SourceKind, location: String)? = nil,
        odbcDriver: String? = nil,
        progress: SourceProgress? = nil
    ) async throws -> [LoadedTable] {
        var taken = existingNames
        var result: [LoadedTable] = []
        let count = Double(items.count)
        for (index, item) in items.enumerated() {
            if Task.isCancelled { throw SourceError.cancelled }
            let base = Double(index)
            let data = try await item.load(progress: { fraction in
                progress?((base + min(max(fraction, 0), 1)) / count)
            })
            if Task.isCancelled { throw SourceError.cancelled }
            let name = TableNaming.uniqueName(item.loadName, taken: taken)
            taken.insert(name)
            let origin = source.map { source -> LoadedOrigin in
                if source.kind == .postgres || source.kind == .mysql || source.kind == .sqlServer {
                    let parsed = PostgresLocation(source.location)
                    return LoadedOrigin(kind: source.kind, location: parsed.address.location, itemName: item.name, itemKind: item.kind, nativeQuery: parsed.sql)
                }
                return LoadedOrigin(kind: source.kind, location: source.location, itemName: item.name, itemKind: item.kind,
                                    odbcDriver: source.kind == .sqlite ? odbcDriver : nil)
            }
            result.append(LoadedTable(name: name, data: data, origin: origin))
        }
        progress?(1)
        return result
    }
}

extension TableLoader {
    /// `ModelEdit.addTable` / `.replaceTable` mang bảng này: cột (tên, kiểu mô hình) và `TableData` gắn kèm (dữ liệu ô ở lại bộ nhớ,
    /// các ảnh chụp hoàn tác dùng chung một bản). `queryExpression` là biểu thức M nạp bảng (nil khi chưa có truy vấn).
    static func newTable(from loaded: LoadedTable, queryExpression: String? = nil, enableLoad: Bool = true) -> NewTable {
        let data = modelData(loaded.data)
        let columns = data.columns.map { NewTableColumn(name: $0.name, dataType: modelType($0.data.type)) }
        // Chuỗi vào kho như Desktop: bỏ khoảng trắng cuối, gộp hoa thường (VM-F12, T022).
        return NewTable(name: loaded.name, columns: columns, queryExpression: queryExpression ?? loaded.queryDefinition, enableLoad: enableLoad,
                        attachment: ModelText.normalize(data))
    }

    /// Dữ liệu vào mô hình:
    /// - Cột Binary, Record, List bị bỏ như Desktop (VM-F15).
    /// - Phase K4-01 (Desktop 2.160, `model-types-roundtrip.json`): cột `DateTimeZone` (lưu chuỗi ISO kèm offset ở lớp M preview)
    ///   được chuyển sang cột `.dateTime` lấy ngày giờ cục bộ ghi trong giá trị (giữ `sourceType: .dateTimeZone` để đặt format `General Date`).
    static func modelData(_ data: TableData) -> TableData {
        let dropped: Set<MSourceType> = [.binary, .record, .list]
        var transformed = false
        var outColumns: [TableColumn] = []
        outColumns.reserveCapacity(data.columns.count)
        for col in data.columns {
            if let src = col.sourceType, dropped.contains(src) {
                transformed = true
                continue
            }
            if col.sourceType == .dateTimeZone, col.data.type == .string {
                var serials: [Double?] = []
                serials.reserveCapacity(data.rowCount)
                for row in 0..<data.rowCount {
                    if case .string(let text) = col.data.value(at: row) {
                        serials.append(MTemporalModelConverter.dateTimeZoneLocalSerial(text))
                    } else {
                        serials.append(nil)
                    }
                }
                outColumns.append(TableColumn(name: col.name, data: ColumnBuilder.dateTimes(serials), sourceType: .dateTimeZone))
                transformed = true
                continue
            }
            outColumns.append(col)
        }
        guard transformed, !outColumns.isEmpty, let rebuilt = try? TableData(columns: outColumns) else { return data }
        return rebuilt
    }

    /// Định dạng Desktop đặt theo kiểu Power Query (VM-F15 + Phase K4-01):
    /// Time → "Long Time", DateTime / DateTimeZone → "General Date", Duration → không đặt format riêng.
    static func formatEdits(for loaded: LoadedTable) -> [ModelEdit] {
        loaded.data.columns.compactMap { column -> ModelEdit? in
            let format: String
            switch column.sourceType {
            case .time: format = "Long Time"
            case .dateTime, .dateTimeZone: format = "General Date"
            default: return nil
            }
            return .updateColumn(table: loaded.name, name: column.name, patch: ColumnPatch(formatString: .set(format)))
        }
    }

    /// Kiểu cột của engine → `Column.DataType` của mô hình (tiền tệ là `decimal`, như Power BI).
    static func modelType(_ type: DAXType) -> ModelMetadata.DataType {
        switch type {
        case .integer: .int64
        case .double: .double
        case .currency: .decimal
        case .dateTime: .dateTime
        case .boolean: .boolean
        case .string: .string
        }
    }
}

extension TableLoader {
    /// Thao tác mô hình cho các bảng đã nạp: `.new` → `addTable`, `.replaced` → `replaceTable`, `.unchanged` bỏ qua.
    static func edits(for tables: [LoadedTable]) -> [ModelEdit] {
        tables.flatMap { loaded -> [ModelEdit] in
            switch loaded.status {
            case .new: [.addTable(newTable(from: loaded))] + formatEdits(for: loaded)
            case .replaced: [.replaceTable(name: loaded.name, newTable(from: loaded))] + formatEdits(for: loaded)
            case .unchanged: []
            }
        }
    }

    /// Đưa các bảng đã nạp vào mô hình qua `ModelEditor`. Cả lần nạp là một bước ⌘Z; một bảng bị từ chối (tên trùng, cột sai…)
    /// thì không bảng nào vào. Trả lý do hoặc nil.
    @MainActor @discardableResult
    static func apply(_ tables: [LoadedTable], to editor: ModelEditor) -> String? {
        editor.apply(edits(for: tables))
    }
}
