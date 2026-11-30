// Phase F (T048): cây cú pháp của ngôn ngữ M (tập con ghi ở contracts/m-engine.md). Ngôn ngữ theo tài liệu công khai
// "Power Query M language specification" của Microsoft; mục nào chưa đối chiếu với Desktop ở VM-F3 đánh dấu [SUY ĐOÁN].

public enum MUnaryOp: String, Sendable, Equatable {
    case negate = "-", plus = "+", not = "not"
}

public enum MBinaryOp: String, Sendable, Equatable {
    case or, and
    case equal = "=", notEqual = "<>", less = "<", greater = ">", lessOrEqual = "<=", greaterOrEqual = ">="
    case add = "+", subtract = "-", concat = "&", multiply = "*", divide = "/"
    /// `x meta [ … ]`: giá trị kèm siêu dữ liệu. MEngine giữ giá trị, bỏ siêu dữ liệu (`[SUY ĐOÁN]` đủ cho M của Desktop: Enter Data).
    case meta
}

/// `name = value` trong `let` hoặc bản ghi.
public struct MBinding: Sendable, Equatable {
    public let name: String
    public let value: MExpression

    public init(name: String, value: MExpression) {
        self.name = name
        self.value = value
    }
}

public struct MParameter: Sendable, Equatable {
    public let name: String
    public let isOptional: Bool
    public let type: MTypeExpr?

    public init(name: String, isOptional: Bool = false, type: MTypeExpr? = nil) {
        self.name = name
        self.isOptional = isOptional
        self.type = type
    }
}

/// Biểu thức kiểu (sau `as`, `is`, `type`).
public indirect enum MTypeExpr: Sendable, Equatable, Hashable {
    /// `number`, `text`, `table`, `any`, ... (tên kiểu nguyên thuỷ).
    case primitive(String)
    case nullable(MTypeExpr)
    case list(MTypeExpr)
    case record([MTypeFieldExpr])
    case table([MTypeFieldExpr])
    case function
}

public struct MTypeFieldExpr: Sendable, Equatable, Hashable {
    public let name: String
    public let type: MTypeExpr?
    public let isOptional: Bool

    public init(name: String, type: MTypeExpr?, isOptional: Bool = false) {
        self.name = name
        self.type = type
        self.isOptional = isOptional
    }
}

public indirect enum MExpression: Sendable, Equatable {
    case null
    case logical(Bool)
    case number(Double)
    case text(String)
    /// Tên (đã bỏ `#"…"`). `_` là tham số ngầm của `each`. Dòng để báo "chưa hỗ trợ" kèm vị trí.
    case identifier(String, line: Int)
    /// Phần tử danh sách: `{1, 2, 5..8}`; `range` là `a..b`.
    case list([MExpression])
    case range(MExpression, MExpression)
    case record([MBinding])
    case letIn([MBinding], MExpression)
    case ifThenElse(MExpression, MExpression, MExpression)
    /// `(a, b) => body` hoặc `each body` (một tham số `_`).
    case function([MParameter], returnType: MTypeExpr?, body: MExpression)
    case invoke(MExpression, [MExpression], line: Int)
    /// `x[name]`, `x[name]?`, hoặc `[name]` (= `_[name]`).
    case fieldAccess(MExpression, String, optional: Bool)
    /// `x{index}`, `x{index}?`.
    case itemAccess(MExpression, MExpression, optional: Bool)
    case unary(MUnaryOp, MExpression)
    case binary(MBinaryOp, MExpression, MExpression)
    case isType(MExpression, MTypeExpr)
    case asType(MExpression, MTypeExpr)
    case tryOtherwise(MExpression, otherwise: MExpression?)
    case error(MExpression)
    case type(MTypeExpr)
}

extension MExpression {
    /// Định danh nằm ngoài phạm vi biểu thức, kể cả hàm được truyền dưới dạng giá trị.
    public var externalNames: Set<String> { externalNames(callsOnly: false) }

    /// Định danh ngoài phạm vi được gọi trực tiếp.
    public var externalCallNames: Set<String> { externalNames(callsOnly: true) }

    private func externalNames(callsOnly: Bool) -> Set<String> {
        var names: Set<String> = []
        func visit(_ expression: MExpression, bound: Set<String>) {
            switch expression {
            case .identifier(let name, _):
                if !callsOnly, !bound.contains(name) { names.insert(name) }
            case .invoke(let callee, let arguments, _):
                if case .identifier(let name, _) = callee, !bound.contains(name) { names.insert(name) }
                visit(callee, bound: bound)
                for argument in arguments { visit(argument, bound: bound) }
            case .letIn(let bindings, let result):
                let local = bound.union(bindings.map(\.name))
                for binding in bindings { visit(binding.value, bound: local) }
                visit(result, bound: local)
            case .record(let fields):
                let local = bound.union(fields.map(\.name))
                for field in fields { visit(field.value, bound: local) }
            case .function(let parameters, _, let body):
                visit(body, bound: bound.union(parameters.map(\.name)))
            case .list(let items):
                for item in items { visit(item, bound: bound) }
            case .range(let left, let right), .binary(_, let left, let right), .itemAccess(let left, let right, _):
                visit(left, bound: bound)
                visit(right, bound: bound)
            case .ifThenElse(let condition, let yes, let no):
                visit(condition, bound: bound)
                visit(yes, bound: bound)
                visit(no, bound: bound)
            case .tryOtherwise(let value, let fallback):
                visit(value, bound: bound)
                if let fallback { visit(fallback, bound: bound) }
            case .fieldAccess(let value, _, _), .unary(_, let value), .isType(let value, _),
                 .asType(let value, _), .error(let value):
                visit(value, bound: bound)
            case .null, .logical, .number, .text, .type:
                break
            }
        }
        visit(self, bound: [])
        return names
    }
}
