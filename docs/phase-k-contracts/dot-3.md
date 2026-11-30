# Hợp đồng Swift Đợt 3 — K1 và K5

Chữ ký đã đối chiếu ở lượt quan sát **K1-W0 (2026-11-29)** bằng REA trên Power BI Desktop `2.160.1151.0` ([dot3/QUAN-SAT.md](../phase-k-evidence/dot3/QUAN-SAT.md)). Chúng dùng kiểu Đợt 1 cùng `UUID` của `QueryModel` và `QueryStep`.

## K1 — truy vấn và nhóm

```swift
// Sources/BIPro/Query/QueryEditorState+PhaseK.swift
public enum QueryEditError: Error, Sendable, Equatable {
    case rejected(String)
    case hasDependents([String])
}

public struct QueryGroup: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var name: String
    public var description: String
    public var parentID: UUID?
    public init(id: UUID = UUID(), name: String, description: String = "", parentID: UUID? = nil)
}

public struct QueryProperties: Sendable, Equatable {
    public var description: String
    public var enableLoad: Bool
    public var includeInRefresh: Bool
    public init(description: String = "", enableLoad: Bool = true, includeInRefresh: Bool = true)
}

// Thuộc tính bổ sung của QueryModel
public var groupID: UUID?
public var queryDescription: String
public var includeInRefresh: Bool

// QueryEditorState, @MainActor
public private(set) var queryGroups: [QueryGroup]
@discardableResult public func newBlankQuery(name: String? = nil) -> Result<UUID, QueryEditError>
@discardableResult public func deleteQuery(_ id: UUID) -> Result<Void, QueryEditError>
@discardableResult public func duplicateQuery(_ id: UUID) -> Result<UUID, QueryEditError>
@discardableResult public func referenceQuery(_ id: UUID) -> Result<UUID, QueryEditError>
@discardableResult public func moveQuery(_ id: UUID, to index: Int) -> Result<Void, QueryEditError>
@discardableResult public func createQueryGroup(name: String, parentID: UUID? = nil) -> Result<UUID, QueryEditError>
@discardableResult public func renameQueryGroup(_ id: UUID, to name: String) -> Result<Void, QueryEditError>
@discardableResult public func deleteQueryGroup(_ id: UUID) -> Result<Void, QueryEditError>
@discardableResult public func moveQuery(_ id: UUID, toGroup groupID: UUID?) -> Result<Void, QueryEditError>
public func queryProperties(of id: UUID) -> QueryProperties?
@discardableResult public func setQueryProperties(_ properties: QueryProperties, for id: UUID) -> Result<Void, QueryEditError>

// Giữ chữ ký cũ, triển khai thêm cho truy vấn đã nạp
@discardableResult public func renameQuery(_ id: UUID, to newName: String,
                                          existingTableNames: Set<String> = []) -> String?
```

Chỉ số di chuyển tính từ 0 theo thứ tự `queries` sau di chuyển. `groupID: nil` là cấp gốc. Xóa nhóm giữ các truy vấn và đưa thành viên về nhóm cha. `deleteQuery` có thể trả `.hasDependents` với tên truy vấn phụ thuộc để giao diện hiển thị. `renameQuery` dùng Cascade Rename khi đã nạp và trả nil nếu thành công. K1-02 nối ID runtime với metadata PBIX và bảo toàn biểu thức khi không chỉnh.

## K1 — bước và nhận dạng lệnh

```swift
// Thuộc tính bổ sung của QueryStep
public var stepDescription: String

// QueryEditorState, @MainActor
@discardableResult public func deleteSteps(from index: Int) -> String?
@discardableResult public func insertStep(after index: Int) -> String?
@discardableResult public func extractPrevious(before index: Int, name: String) -> Result<UUID, QueryEditError>
@discardableResult public func setStepDescription(at index: Int, to text: String) -> String?
public func command(ofStep index: Int) -> StepCommand?
@discardableResult public func replaceStep(at index: Int, with command: StepCommand) -> String?

// MEngine
extension StepFactory {
    public static func recognize(_ steps: [MStep], after previous: String,
                                 currentQuery: String? = nil) -> StepCommand?
}
```

Các chỉ số là vị trí trong truy vấn đang chọn. `deleteSteps(from:)` bao gồm bước ở chỉ số truyền vào. `insertStep` tạo bước danh tính để giao diện đưa tiêu điểm vào thanh công thức. `extractPrevious` đưa phần trước chỉ số vào truy vấn mới và nối lại phần còn lại. `String?` của thao tác bước là nil khi thành công, thông báo khi bị từ chối. Giao diện dùng `command(ofStep:)` để dựng giá trị hộp thoại hoặc chuyển sang thanh công thức khi nil. `replaceStep` áp cả nhóm bước M đi kèm lệnh (ví dụ tách cột và đổi kiểu), giữ các bước phụ thuộc có thể nối lại. Nhận dạng nhận danh sách bước M thô theo thứ tự và tên bước liền trước. Nếu hai case sinh cùng M thì nhận dạng trả biểu diễn chuẩn và golden kiểm cùng M.

## K5 — cột điều kiện, hàm, ghép mới, ví dụ

```swift
// MEngine
public enum ConditionalOperand: Sendable, Equatable {
    case literal(MLiteral)
    case column(String)
}

public struct ConditionalClause: Sendable, Equatable {
    public var column: String
    public var op: FilterOperator
    public var compareTo: ConditionalOperand
    public var result: ConditionalOperand
    public init(column: String, op: FilterOperator, compareTo: ConditionalOperand, result: ConditionalOperand)
}

public enum FunctionArgumentValue: Sendable, Equatable {
    case literal(MLiteral)
    case column(String)
    case query(String)
}

public struct FunctionArgument: Sendable, Equatable {
    public var parameter: String
    public var value: FunctionArgumentValue
    public init(parameter: String, value: FunctionArgumentValue)
}

public struct FuzzyMergeOptions: Sendable, Equatable {
    public var threshold: Double
    public var ignoreCase: Bool
    public var matchByCombiningTextParts: Bool
    public init(threshold: Double = 0.8, ignoreCase: Bool = true, matchByCombiningTextParts: Bool = true)
}

// Bổ sung vào StepCommand
case conditionalColumn(name: String, clauses: [ConditionalClause], otherwise: ConditionalOperand)
case invokeFunction(name: String, function: String, arguments: [FunctionArgument])

// Mở rộng case merge hiện có
case merge(otherQuery: String, leftKeys: [String], rightKeys: [String], kind: JoinChoice, newColumn: String,
           fuzzy: FuzzyMergeOptions? = nil)

// BIPro
public struct QueryFunctionParameter: Sendable, Equatable {
    public var name: String
    public var sourceQuery: String
    public init(name: String, sourceQuery: String)
}

public struct ColumnExample: Sendable, Equatable {
    public let row: Int
    public let result: MLiteral
    public init(row: Int, result: MLiteral)
}

extension QueryEditorState {
    @discardableResult public func createFunction(from queryID: UUID, name: String,
                                                  parameters: [QueryFunctionParameter]) -> Result<UUID, QueryEditError>
    public func functionParameterNames(of queryID: UUID) -> [String]?
    @discardableResult public func invokeFunction(name: String, function: String,
                                                  arguments: [FunctionArgument],
                                                  confirmInsert: Bool = false) -> StepCommandOutcome
    @discardableResult public func mergeAsNew(name: String? = nil, leftQuery: UUID, rightQuery: UUID,
                                              leftKeys: [String], rightKeys: [String], kind: JoinChoice,
                                              newColumn: String, fuzzy: FuzzyMergeOptions? = nil)
        -> Result<UUID, QueryEditError>
    @discardableResult public func appendAsNew(name: String? = nil, queries: [UUID]) -> Result<UUID, QueryEditError>
    public func suggestFromExamples(columns: [String], examples: [ColumnExample]) async -> String?
}
```

`clauses` của Conditional Column theo thứ tự từ trên xuống và `otherwise` có thể là `.literal(.null)`. `FunctionArgument` cho biết tham số cần điền, engine gọi theo thứ tự chữ ký. Hộp gọi hàm đọc danh sách tham số bằng `functionParameterNames`. `invokeFunction` dùng luồng `perform` chuẩn. Fuzzy ở cả Merge và Merge as New truyền cùng `FuzzyMergeOptions` với ngưỡng hữu hạn trong 0...1. Append as New giữ thứ tự và lặp của các truy vấn truyền vào. `ColumnExample.row` là chỉ số dòng từ 0 trong preview của bước chọn. `suggestFromExamples` trả biểu thức M trên một dòng để đưa vào `addCustomColumn`, hoặc nil nếu không tìm được duy nhất một công thức phù hợp hay tác vụ bị hủy.

Khi chưa cài, API trả `Result` dùng `.failure(.rejected(...))`, API đọc kiểu optional trả nil, API sửa bước kiểu `String?` trả lý do, `invokeFunction` trả `.rejected(...)`. Các thao tác tạo mới và thay nhiều bước dùng một snapshot Undo.
