# Hợp đồng Swift Đợt 4 — K6 và K7

Chữ ký **đã chốt** sau lượt phân tích REA Power BI Desktop `2.160.1151.0` ([dot4/QUAN-SAT.md](../phase-k-evidence/dot4/QUAN-SAT.md)). Chúng dùng `QueryEditError` của Đợt 3, `LoadedTable` của Navigator và `ColumnProfile` của editor hiện nay. Giao diện chỉ đi qua `QueryEditorState`, với công việc đọc nguồn và đánh giá M ở ngoài luồng chính.

## K6 — tham số

```swift
public enum QueryParameterType: Sendable, Equatable {
    case any
    case column(MColumnType)
}
public enum ParameterSuggestedValues: Sendable, Equatable {
    case anyValue
    case list(values: [String], defaultValue: String?)
    case query(name: String)
}
public struct QueryParameter: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var name: String
    public var description: String
    public var isRequired: Bool
    public var type: QueryParameterType
    public var suggestions: ParameterSuggestedValues
    public var currentValue: String
    public init(id: UUID = UUID(), name: String, description: String = "", isRequired: Bool = true,
                type: QueryParameterType = .any, suggestions: ParameterSuggestedValues = .anyValue,
                currentValue: String)
}

extension QueryEditorState {
    public var parameters: [QueryParameter] { get }
    public var allowsParameterization: Bool { get }
    @discardableResult public func addParameter(_ parameter: QueryParameter) -> Result<UUID, QueryEditError>
    @discardableResult public func updateParameter(_ parameter: QueryParameter) -> Result<Void, QueryEditError>
    @discardableResult public func deleteParameter(_ id: UUID) -> Result<Void, QueryEditError>
    @discardableResult public func setAllowsParameterization(_ value: Bool) -> Result<Void, QueryEditError>
}
```

`currentValue`, `values` và `defaultValue` chứa biểu thức M, kể cả literal có dấu nháy hay tên tham số khác. Engine bảo toàn văn bản `Expression` của tham số chưa sửa. `parameters` cấp danh sách cho Manage Parameters và điều khiển tham số trong hộp thoại. `deleteParameter` có thể trả `.hasDependents`.

## K6 — nguồn, Folder và nhập/xuất

```swift
// Thêm vào Connectors.SourceKind (giữ String, Sendable, CaseIterable)
case folder

// Connectors
public struct FolderSource: DataSource {
    public var kind: SourceKind { get }
    public init(url: URL)
    public func items() async throws -> [any SourceItem]
}

// BIPro
public enum QuerySourceLocation: Sendable, Hashable {
    case file(path: String)
    case folder(path: String)
    case database(server: String, database: String)
}

public struct QueryDataSource: Identifiable, Sendable, Equatable {
    public let id: String
    public let kind: SourceKind
    public let location: QuerySourceLocation
    public let queryNames: [String]
    public init(id: String, kind: SourceKind, location: QuerySourceLocation, queryNames: [String])
}

public struct RecentQuerySource: Identifiable, Sendable, Equatable {
    public let id: String
    public let kind: SourceKind
    public let location: QuerySourceLocation
    public let lastUsed: Date
    public init(id: String, kind: SourceKind, location: QuerySourceLocation, lastUsed: Date)
}

public enum CombineFileFormat: Sendable, Equatable {
    case csv
    case excel(itemName: String, itemKind: SourceItemKind)
}
public struct CombineFilesOptions: Sendable, Equatable {
    public var contentColumn: String
    public var sampleFileName: String?
    public var format: CombineFileFormat
    public var skipFilesWithErrors: Bool
    public init(contentColumn: String = "Content", sampleFileName: String? = nil,
                format: CombineFileFormat, skipFilesWithErrors: Bool = false)
}

extension QueryEditorState {
    public var dataSources: [QueryDataSource] { get }
    public var recentSources: [RecentQuerySource] { get }
    @discardableResult public func changeSource(_ id: String, to location: QuerySourceLocation,
                                                credentials: CredentialVault = .shared)
        async -> Result<Void, QueryEditError>
    @discardableResult public func addQueries(from loadedTables: [LoadedTable]) -> Result<[UUID], QueryEditError>
    @discardableResult public func addQueries(fromRecentSource source: RecentQuerySource, selectedItemIDs: [String],
                                               credentials: CredentialVault = .shared)
        async -> Result<[UUID], QueryEditError>
    @discardableResult public func addFolderQuery(url: URL, name: String? = nil) -> Result<UUID, QueryEditError>
    @discardableResult public func combineFiles(from queryID: UUID, options: CombineFilesOptions,
                                                name: String? = nil) -> Result<UUID, QueryEditError>
    @discardableResult public func addEnteredData(name: String, columns: [String], rows: [[String]])
        -> Result<UUID, QueryEditError>
    public func exportQueryResults(of queryID: UUID, to destination: URL) async throws
}
```

`FolderSource` cung cấp danh sách tệp cho Navigator. `addFolderQuery` sinh `Folder.Files`, Hàm này đăng ký qua `SourceFunctions.bindings(credentials:)`. Combine Files nhận cột binary và tệp mẫu trong kết quả query, trả ID của bảng gộp. Toàn bộ truy vấn phụ và hàm mẫu được thêm cùng một giao dịch Undo. Lệnh đổi nguồn dùng ID của địa chỉ xuất hiện trong `dataSources`, kiểm trước và cập nhật mọi truy vấn tham chiếu. UI dùng `CredentialVault` để giao tiếp với thông tin đăng nhập. Hai DTO nguồn chỉ chứa địa chỉ. Với New Source, giao diện gọi Navigator hiện có để lấy `[LoadedTable]`; với Recent Sources chọn lại các mục bằng ID của Navigator. Add Enter Data nhận hàng/cột từ `EnterDataState`. Export lấy đủ kết quả cuối và dùng bộ ghi CSV của dự án để lưu RFC 4180 UTF-8 BOM.

## K7 — token, gợi ý, hồ sơ và chẩn đoán

```swift
// MEngine
public enum MSyntaxTokenKind: Sendable, Equatable {
    case identifier, quotedIdentifier, keyword, number, text, symbol, comment, whitespace, invalid
}
public struct MSyntaxToken: Sendable, Equatable {
    public let kind: MSyntaxTokenKind
    public let utf16Range: Range<Int>
    public init(kind: MSyntaxTokenKind, utf16Range: Range<Int>)
}
public enum MSyntaxHighlighter {
    public static func tokens(in source: String) -> [MSyntaxToken]
}

public enum MCompletionKind: Sendable, Equatable { case function, parameter, step, column }
public struct MCompletionItem: Sendable, Equatable {
    public let label: String
    public let insertText: String
    public let detail: String?
    public let kind: MCompletionKind
    public init(label: String, insertText: String, detail: String? = nil, kind: MCompletionKind)
}

// BIPro
public enum ColumnProfileScope: Sendable, Equatable { case preview, allRows }

public struct QueryDiagnosticRow: Sendable, Equatable {
    public let queryID: UUID
    public let queryName: String
    public let stepName: String
    public let duration: Duration
    public let rowCount: Int?
    public let errorMessage: String?
    public init(queryID: UUID, queryName: String, stepName: String, duration: Duration,
                rowCount: Int?, errorMessage: String?)
}

public struct QueryDiagnosticsOptions: Sendable, Equatable {
    public var includePreview: Bool
    public var includeApply: Bool
    public init(includePreview: Bool = true, includeApply: Bool = true)
}

extension QueryEditorState {
    public func completionItems(for source: String, cursorUTF16Offset: Int) -> [MCompletionItem]
    public func columnProfiles(scope: ColumnProfileScope) async -> [ColumnProfile]?
    public var diagnosticsOptions: QueryDiagnosticsOptions { get }
    public var isRecordingDiagnostics: Bool { get }
    @discardableResult public func setDiagnosticsOptions(_ options: QueryDiagnosticsOptions) -> Result<Void, QueryEditError>
    @discardableResult public func startDiagnostics() -> Result<Void, QueryEditError>
    public func stopDiagnostics() -> [QueryDiagnosticRow]
    public func diagnoseStep(at index: Int) async -> Result<QueryDiagnosticRow, QueryEditError>
    public func diagnosticsTable(for rows: [QueryDiagnosticRow]) -> TableData?
}
```

`utf16Range` là khoảng nửa mở từ 0 cùng đơn vị với editor AppKit. Token phủ mọi ký tự kể cả khoảng trắng, chú thích và dữ liệu đang gõ dở. Gợi ý dùng danh mục hàm và ngữ cảnh Query Editor, kèm `insertText` đã escape theo M. `columnProfiles(.preview)` dùng tối đa 1.000 dòng hiện có. `.allRows` tính đủ ở bước đang chọn. Một lần tính bị hủy, bước đã đổi hoặc kết quả không phải bảng trả nil. Chẩn đoán biểu diễn thời gian bằng `Duration` và số dòng nil khi scalar/lỗi. Start/Stop ghi một phiên. Diagnose Step đo một lần đánh giá riêng. Giao diện dùng `diagnosticsTable` để hiển thị kết quả. Khi chưa cài, API đọc trả rỗng hoặc nil, API sửa trả lý do “chưa cài”.
