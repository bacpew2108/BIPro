// Phase K6-01: Tham số Power Query (REA `ParameterQueryHelper`, `ev_f4efbfe7a6a12728`).
// - Định dạng M chuẩn Desktop 2.160: `<giá trị> meta [IsParameterQuery=true, Type="<kiểu>", IsParameterQueryRequired=true/false, ...]`
// - Bảo toàn nguyên văn chuỗi `Expression` của tham số chưa sửa khi lưu PBIX.

import Foundation
import MEngine

public enum QueryParameterType: Sendable, Equatable, Hashable {
    case any
    case column(MColumnType)

    /// Chuỗi `Type="..."` ghi trong metadata record của Power BI Desktop 2.160.
    public var desktopMetadataName: String {
        switch self {
        case .any: "Any"
        case .column(.decimal), .column(.wholeNumber), .column(.percentage): "Number"
        case .column(.fixedDecimal): "Decimal Number"
        case .column(.date): "Date"
        case .column(.dateTime): "DateTime"
        case .column(.dateTimeZone): "DateTimeZone"
        case .column(.time): "Time"
        case .column(.duration): "Duration"
        case .column(.text): "Text"
        case .column(.logical): "Logical"
        case .column(.binary): "Binary"
        case .column(.any): "Any"
        }
    }

    public static func fromDesktopMetadataName(_ raw: String) -> QueryParameterType {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "decimal number", "currency": .column(.fixedDecimal)
        case "number", "int64", "decimal": .column(.decimal)
        case "date": .column(.date)
        case "datetime": .column(.dateTime)
        case "datetimezone": .column(.dateTimeZone)
        case "time": .column(.time)
        case "duration": .column(.duration)
        case "text": .column(.text)
        case "logical": .column(.logical)
        case "binary": .column(.binary)
        default: .any
        }
    }

    /// Các lựa chọn kiểu hiển thị trong hộp Manage Parameters (đúng thứ tự Desktop 2.160).
    public static let pickerChoices: [(type: QueryParameterType, vi: String, en: String)] = [
        (.any, "Bất kỳ", "Any"),
        (.column(.decimal), "Số thập phân", "Decimal Number"),
        (.column(.dateTime), "Ngày/Giờ", "Date/Time"),
        (.column(.date), "Ngày", "Date"),
        (.column(.time), "Giờ", "Time"),
        (.column(.dateTimeZone), "Ngày/Giờ/Múi giờ", "Date/Time/Timezone"),
        (.column(.duration), "Khoảng thời gian", "Duration"),
        (.column(.text), "Văn bản", "Text"),
        (.column(.logical), "Đúng/Sai", "True/False"),
        (.column(.binary), "Nhị phân", "Binary"),
    ]
}

public enum ParameterSuggestedValues: Sendable, Equatable, Hashable {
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

    public init(
        id: UUID = UUID(),
        name: String,
        description: String = "",
        isRequired: Bool = true,
        type: QueryParameterType = .any,
        suggestions: ParameterSuggestedValues = .anyValue,
        currentValue: String
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.isRequired = isRequired
        self.type = type
        self.suggestions = suggestions
        self.currentValue = currentValue
    }
}

/// Trạng thái nội bộ cho từng tham số để bảo toàn nguyên văn biểu thức chưa sửa khi lưu PBIX.
struct QueryParameterEntry: Sendable, Equatable {
    var parameter: QueryParameter
    /// Tên đã lưu trong bảng `Expression` của PBIX (nil nếu tham số mới thêm trong phiên).
    var savedName: String?
    /// Văn bản `Expression` gốc đọc từ PBIX để giữ nguyên byte nếu người dùng không sửa.
    var originalSource: String?
    /// Văn bản M hiện hành sẽ đánh giá và ghi xuống PBIX khi `isModified == true`.
    var currentSource: String
    var parsed: MExpression
    /// Tên truy vấn mẫu cho tham số nhị phân (Combine Files: `BinaryIdentifier=#"Sample File"`).
    var binaryIdentifier: String?
    var isModified: Bool
    /// Mô tả ban đầu đọc từ PBIX.
    var originalDescription: String
}

/// Chuyển đổi hai chiều giữa `QueryParameter` và biểu thức M chuẩn Power BI Desktop 2.160.
enum QueryParameterCodec {
    static func serialize(_ parameter: QueryParameter, binaryIdentifier: String? = nil) -> String {
        let trimmedValue = parameter.currentValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let valueExpr = trimmedValue.isEmpty ? "null" : trimmedValue
        var fields: [String] = ["IsParameterQuery=true"]
        if let binaryIdentifier, !binaryIdentifier.isEmpty {
            fields.append("BinaryIdentifier=\(MQuery.reference(to: binaryIdentifier))")
        }
        switch parameter.suggestions {
        case .anyValue:
            break
        case .list(let values, let defaultValue):
            let cleaned = values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            fields.append("List={\(cleaned.joined(separator: ", "))}")
            if let def = defaultValue?.trimmingCharacters(in: .whitespacesAndNewlines), !def.isEmpty {
                fields.append("DefaultValue=\(def)")
            }
        case .query(let queryName):
            let trimmed = queryName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                fields.append("ExpressionIdentifier=\(MQuery.reference(to: trimmed))")
            }
        }
        fields.append("Type=\(StepFactory.quote(parameter.type.desktopMetadataName))")
        fields.append("IsParameterQueryRequired=\(parameter.isRequired ? "true" : "false")")
        return "\(valueExpr) meta [\(fields.joined(separator: ", "))]"
    }

    static func parse(
        name: String,
        source: String,
        expression: MExpression,
        description: String
    ) -> QueryParameterEntry {
        var paramType: QueryParameterType = .any
        var isRequired = true
        var listValues: [String]?
        var defaultValue: String?
        var querySuggestion: String?
        var binaryID: String?
        var valueExprText = extractValuePrefix(from: source)

        let unwrapped: MExpression
        if case .letIn(let bindings, let result) = expression,
           case .identifier(let refName, _) = result,
           let binding = bindings.first(where: { $0.name == refName }) {
            unwrapped = binding.value
        } else {
            unwrapped = expression
        }

        if case .binary(.meta, let lhs, .record(let fields)) = unwrapped {
            if valueExprText.isEmpty {
                valueExprText = formatExpression(lhs)
            }
            for field in fields {
                switch field.name {
                case "Type":
                    if case .text(let typeName) = field.value {
                        paramType = QueryParameterType.fromDesktopMetadataName(typeName)
                    }
                case "IsParameterQueryRequired":
                    if case .logical(let flag) = field.value {
                        isRequired = flag
                    }
                case "List":
                    if case .list(let items) = field.value {
                        listValues = items.map(formatExpression)
                    }
                case "DefaultValue":
                    defaultValue = formatExpression(field.value)
                case "ExpressionIdentifier":
                    if case .identifier(let qName, _) = field.value {
                        querySuggestion = qName
                    } else if case .text(let qName) = field.value {
                        querySuggestion = qName
                    }
                case "BinaryIdentifier":
                    if case .identifier(let bName, _) = field.value {
                        binaryID = bName
                    }
                default:
                    break
                }
            }
        }

        let suggestions: ParameterSuggestedValues
        if let querySuggestion, !querySuggestion.isEmpty {
            suggestions = .query(name: querySuggestion)
        } else if let listValues {
            suggestions = .list(values: listValues, defaultValue: defaultValue)
        } else {
            suggestions = .anyValue
        }

        let param = QueryParameter(
            name: name,
            description: description,
            isRequired: isRequired,
            type: paramType,
            suggestions: suggestions,
            currentValue: valueExprText.isEmpty ? "null" : valueExprText
        )
        return QueryParameterEntry(
            parameter: param,
            savedName: name,
            originalSource: source,
            currentSource: source,
            parsed: expression,
            binaryIdentifier: binaryID,
            isModified: false,
            originalDescription: description
        )
    }

    /// Tách phần `<value>` trước từ khoá `meta` ở cấp ngoài cùng để giữ nguyên định dạng literal gốc của Desktop.
    private static func extractValuePrefix(from source: String) -> String {
        let tokens = MSyntaxHighlighter.tokens(in: source)
        let ns = source as NSString
        var depth = 0
        for token in tokens {
            let slice = ns.substring(with: NSRange(location: token.utf16Range.lowerBound, length: token.utf16Range.count))
            switch token.kind {
            case .symbol:
                if slice == "(" || slice == "[" || slice == "{" { depth += 1 }
                else if slice == ")" || slice == "]" || slice == "}" { depth = max(0, depth - 1) }
            case .keyword where slice == "meta" && depth == 0:
                return ns.substring(to: token.utf16Range.lowerBound).trimmingCharacters(in: .whitespacesAndNewlines)
            default:
                break
            }
        }
        return ""
    }

    private static func formatExpression(_ expr: MExpression) -> String {
        switch expr {
        case .null: "null"
        case .logical(let b): b ? "true" : "false"
        case .number(let n): n == n.rounded() && abs(n) < 1e15 ? String(Int64(n)) : String(n)
        case .text(let s): StepFactory.quote(s)
        case .identifier(let name, _): MQuery.reference(to: name)
        case .unary(.negate, let inner): "-\(formatExpression(inner))"
        case .invoke(let callee, let args, _):
            "\(formatExpression(callee))(\(args.map(formatExpression).joined(separator: ", ")))"
        case .list(let items):
            "{\(items.map(formatExpression).joined(separator: ", "))}"
        default: "null"
        }
    }
}
