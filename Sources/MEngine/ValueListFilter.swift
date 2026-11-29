import ColumnStore

// V-1 (docs/phase-k-evidence/dot1/lead/desktop/QUAN-SAT-UI.md): đang đứng ở bước lọc theo danh sách giá trị mà lọc tiếp từ danh sách,
// Desktop sửa chính bước đó. Mỗi cột có một nhóm điều kiện trong ngoặc, nối nhau bằng `and`; nhóm của cột vừa sửa xuống cuối; tích lại
// hết thì bỏ nhóm; không còn nhóm nào thì `each true`.

/// `Table.SelectRows(<bước>, each …)` chỉ chọn theo giá trị: `each true`, hoặc các nhóm `([C] = a or [C] = b)`,
/// `([C] <> a and [C] <> b)` nối bằng `and`.
public struct ValueListFilter: Sendable, Equatable {
    struct Group: Sendable, Equatable {
        let column: String
        /// `true`: nhóm nêu giá trị bị bỏ (`<>`); `false`: giá trị được giữ (`=`).
        let excludes: Bool
        var values: [MExpression]
        /// Nguyên văn điều kiện trong ngoặc, giữ lại khi viết lại bước vì cột khác.
        var text: String
    }

    /// Tên bước nguồn của bộ lọc.
    public let input: String
    private let groups: [Group]

    /// `nil` khi biểu thức không đúng dạng trên.
    public init?(expression: String) {
        guard let parsed = try? MParser.parse(expression),
              case .invoke(.identifier("Table.SelectRows", _), let arguments, _) = parsed, arguments.count == 2,
              case .identifier(let input, _) = arguments[0],
              case .function(let parameters, _, let body) = arguments[1], parameters.map(\.name) == ["_"] else { return nil }
        self.input = input
        if body == .logical(true) {
            groups = []
            return
        }
        guard let segments = Self.conjuncts(of: expression) else { return nil }
        var groups: [Group] = []
        for segment in segments {
            guard let parsed = try? MParser.parse(segment), let group = Self.group(parsed, text: Self.unwrapped(segment)) else { return nil }
            if let index = groups.firstIndex(where: { $0.column == group.column }) {
                // Hai đoạn cùng cột chỉ gộp được khi đều là `<>` (như `[C] <> null and [C] <> ""` không ngoặc).
                guard groups[index].excludes, group.excludes else { return nil }
                groups[index].values += group.values
                groups[index].text += " and " + group.text
            } else {
                groups.append(group)
            }
        }
        self.groups = groups
    }

    /// Các cột đang có nhóm điều kiện, theo thứ tự trong biểu thức.
    public var columns: [String] { groups.map(\.column) }

    /// Bộ lọc nêu giá trị bị bỏ của `column` (`true`), giá trị được giữ (`false`), hay không lọc cột đó (`nil`).
    public func excludes(_ column: String) -> Bool? {
        groups.first { $0.column == column }?.excludes
    }

    /// Bước chỉ còn điều kiện của các cột khác `column`: nguồn của danh sách giá trị cột đó.
    public func expression(without column: String) -> String {
        expression(replacing: column, with: nil)
    }

    /// Thay nhóm của `column` bằng `condition` (đặt cuối); `nil` thì bỏ nhóm.
    public func expression(replacing column: String, with condition: String?) -> String {
        var conditions = groups.filter { $0.column != column }.map(\.text)
        if let condition { conditions.append(condition) }
        let predicate = conditions.isEmpty ? "true" : conditions.map { "(\($0))" }.joined(separator: " and ")
        return "Table.SelectRows(\(MQuery.reference(to: input)), each \(predicate))"
    }

    /// Với từng literal trong `literals`, bộ lọc của `column` có giữ giá trị đó không. So theo giá trị, không theo cách viết. `nil` khi
    /// bộ lọc nêu giá trị không tính được hoặc không có trong `literals` (sửa bước lúc đó sẽ đánh rơi điều kiện).
    public func keeps(_ literals: [MLiteral], column: String) async -> [Bool]? {
        guard let group = groups.first(where: { $0.column == column }) else { return literals.map { _ in true } }
        guard let listed = await Self.values(group.values), let offered = await Self.values(of: literals),
              listed.allSatisfy(offered.contains) else { return nil }
        return offered.map { listed.contains($0) != group.excludes }
    }

    /// Giá trị bộ lọc nêu cho cột mà `literals` không có (hết ở nguồn, hoặc bị điều kiện cột khác bỏ), thành bảng một cột cùng kiểu
    /// với `column`. `nil` khi không thiếu gì hoặc không dựng được.
    public func values(missingFrom literals: [MLiteral], like column: TableColumn) async -> TableData? {
        guard let group = groups.first(where: { $0.column == column.name }),
              let listed = await Self.values(group.values), let offered = await Self.values(of: literals) else { return nil }
        let missing = listed.enumerated().filter { !offered.contains($0.element) && listed.firstIndex(of: $0.element) == $0.offset }.map(\.element)
        guard !missing.isEmpty else { return nil }
        return try? MTables.build(names: [column.name], types: [MTables.type(of: column)], columns: [missing])
    }

    private static func values(_ expressions: [MExpression]) async -> [MValue]? {
        let evaluator = MEvaluator(environment: MEnvironment())
        var values: [MValue] = []
        for expression in expressions {
            guard let value = try? await evaluator.evaluate(expression) else { return nil }
            values.append(value)
        }
        return values
    }

    private static func values(of literals: [MLiteral]) async -> [MValue]? {
        let expressions = literals.compactMap { try? MParser.parse($0.m) }
        return expressions.count == literals.count ? await values(expressions) : nil
    }

    private static func group(_ expression: MExpression, text: String) -> Group? {
        let excludes: Bool
        switch expression {
        case .binary(.or, _, _), .binary(.equal, _, _): excludes = false
        case .binary(.and, _, _), .binary(.notEqual, _, _): excludes = true
        default: return nil
        }
        var column: String?
        func compared(_ expression: MExpression) -> [MExpression]? {
            guard case .binary(let operation, let left, let right) = expression else { return nil }
            if operation == (excludes ? .and : .or) {
                guard let first = compared(left), let second = compared(right) else { return nil }
                return first + second
            }
            // Vế phải phải là hằng (chỉ được gọi hàm dựng `#date`, `#time`…), không đọc cột hay truy vấn khác.
            guard operation == (excludes ? .notEqual : .equal),
                  case .fieldAccess(.identifier("_", _), let name, false) = left, column ?? name == name,
                  right.externalNames.allSatisfy({ $0.hasPrefix("#") }) else { return nil }
            column = name
            return [right]
        }
        guard let values = compared(expression), let column else { return nil }
        return Group(column: column, excludes: excludes, values: values, text: text)
    }

    /// Các đoạn nối nhau bằng `and` ở ngoài mọi ngoặc, sau `each`. Có `or` ở ngoài ngoặc thì cả điều kiện là một đoạn, và không được
    /// kèm `and` ngoài ngoặc (độ ưu tiên khác).
    private static func conjuncts(of expression: String) -> [String]? {
        guard let tokens = try? MLexer.tokenize(expression), let each = tokens.firstIndex(where: { $0.kind == .keyword("each") }),
              let close = tokens.lastIndex(where: { $0.kind == .symbol(")") }), each + 1 < close else { return nil }
        let characters = Array(expression.unicodeScalars)
        var segments: [String] = []
        var depth = 0, start = each + 1, hasOr = false
        func cut(before end: Int) {
            segments.append(String(String.UnicodeScalarView(characters[tokens[start].start..<tokens[end - 1].end])))
        }
        for index in (each + 1)..<close {
            switch tokens[index].kind {
            case .symbol("("), .symbol("["), .symbol("{"): depth += 1
            case .symbol(")"), .symbol("]"), .symbol("}"): depth -= 1
            case .keyword("or") where depth == 0: hasOr = true
            case .keyword("and") where depth == 0:
                guard index > start else { return nil }
                cut(before: index)
                start = index + 1
            default: break
            }
        }
        guard start < close, !(hasOr && !segments.isEmpty) else { return nil }
        cut(before: close)
        return segments
    }

    /// Bỏ một cặp ngoặc bao trọn đoạn.
    private static func unwrapped(_ segment: String) -> String {
        guard let tokens = try? MLexer.tokenize(segment), tokens.count > 2, tokens[0].kind == .symbol("(") else { return segment }
        var depth = 0
        for (index, token) in tokens.enumerated() {
            if token.kind == .symbol("(") { depth += 1 }
            if token.kind == .symbol(")") {
                depth -= 1
                if depth == 0 {
                    guard index == tokens.count - 2 else { return segment }   // token cuối là eof
                    let characters = Array(segment.unicodeScalars)
                    return String(String.UnicodeScalarView(characters[tokens[0].end..<token.start]))
                }
            }
        }
        return segment
    }
}
