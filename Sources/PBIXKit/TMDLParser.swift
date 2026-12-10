import Foundation

// Phase E (T036): bộ phân tích tập con TMDL áp dụng được (specs/009-e-mo-hinh-hoa-luu-t2/contracts/tmdl-subset.md) và bộ tính
// `ModelEdits` từ văn bản đã sửa so với văn bản `TMDLWriter` sinh ra. Áp dụng nguyên khối: có lỗi hay mục ngoài phạm vi thì
// không có thao tác nào.

public struct TMDLParseError: Error, Equatable, CustomStringConvertible {
    public let path: String
    /// Dòng (đếm từ 1) trong tài liệu.
    public let line: Int
    public let message: String
    public var description: String { lt("\(path) dòng \(line): \(message)", "\(path) line \(line): \(message)") }
}

public struct TMDLIssue: Sendable, Hashable, CustomStringConvertible {
    public let path: String
    public let line: Int?
    public let message: String
    /// Phần mà TMDL do BI Pro dựng không mang (thuộc tính `other`, tài liệu model/vai trò/ngôn ngữ): so với TMDL của Desktop thì
    /// luôn khác dù không ai sửa, nên không coi là thay đổi bị bỏ (review 2026-12-08 #7).
    public let unrepresented: Bool
    public init(path: String, line: Int?, message: String, unrepresented: Bool = false) {
        self.path = path
        self.line = line
        self.message = message
        self.unrepresented = unrepresented
    }
    public var description: String { line.map { lt("\(path) dòng \($0): \(message)", "\(path) line \($0): \(message)") } ?? "\(path): \(message)" }
}

public struct TMDLApplyResult: Sendable {
    public let edits: ModelEdits
    public let issues: [TMDLIssue]
    public init(edits: ModelEdits, issues: [TMDLIssue]) {
        self.edits = edits
        self.issues = issues
    }
}

/// Mô hình đọc từ TMDL (chỉ phần thuộc phạm vi áp dụng, phần còn lại giữ làm văn bản `opaque` để biết có bị sửa không).
public struct TMDLModel: Sendable, Equatable {
    public struct Measure: Sendable, Equatable {
        public var name: String
        public var expression: String
        public var formatString: String?
        public var displayFolder: String?
        public var description: String?
        public var isHidden = false
        public var other: [String: String] = [:]
        public var line = 0
    }

    public struct Column: Sendable, Equatable {
        public var name: String
        public var expression: String?
        public var dataType: String?
        public var isHidden = false
        public var isKey = false
        public var formatString: String?
        public var displayFolder: String?
        public var dataCategory: String?
        public var summarizeBy: String?
        public var sourceColumn: String?
        public var sortByColumn: String?
        public var description: String?
        public var other: [String: String] = [:]
        public var line = 0
        public var isCalculated: Bool { expression != nil }
    }

    public struct Table: Sendable, Equatable {
        public var path: String
        public var name: String
        public var isHidden = false
        public var description: String?
        public var other: [String: String] = [:]
        public var measures: [Measure] = []
        public var columns: [Column] = []
        /// Hierarchy, partition và các khối khác chưa áp dụng được: văn bản chuẩn hoá để so sánh.
        public var opaque: [String] = []
        /// Phân vùng đọc được (đợt 022: dựng mô hình từ TMDL khi dự án `.pbip` không có `cache.abf`). Vẫn nằm trong `opaque` để so sửa đổi.
        public var partitions: [Partition] = []
        /// Khối `calculationGroup` (specs/025): bảng là nhóm tính toán. Không nằm trong `opaque`.
        public var calculationGroup: CalculationGroup?
        public var line = 0
    }

    /// `calculationGroup` của một bảng (specs/025, hợp đồng T1).
    public struct CalculationGroup: Sendable, Equatable {
        /// `calculationItem <tên> = <DAX>`; thứ tự mục là thứ tự khối trong tệp.
        public struct Item: Sendable, Equatable {
            public var name: String
            /// DAX nguyên văn; nhiều dòng thì bỏ thụt lề của khối, giữ thụt lề bên trong.
            public var expression: String
            /// Dòng `ordinal:` nếu có. Desktop không ghi (thứ tự khối là thứ tự mục).
            public var ordinal: Int?
            /// Biểu thức của `formatStringDefinition = …` (chuỗi định dạng động), nguyên văn.
            public var formatStringDefinition: String?
            /// Mô tả `///` ngay trên `calculationItem`.
            public var description: String?
            /// Thuộc tính con chưa hiểu, chuẩn hoá theo khoá: BI Pro chưa mang được.
            public var other: [String: String] = [:]
        }

        public var precedence = 0
        public var description: String?
        public var items: [Item] = []
        /// Thuộc tính con chưa hiểu của khối (như `multipleOrEmptySelectionExpression`), chuẩn hoá theo khoá.
        public var other: [String: String] = [:]
        public var line = 0

        /// Cùng định nghĩa (bỏ qua số dòng).
        static func sameDefinition(_ a: CalculationGroup?, _ b: CalculationGroup?) -> Bool {
            guard var a, var b else { return a == nil && b == nil }
            a.line = 0; b.line = 0
            return a == b
        }
    }

    /// `partition <tên> = <m|calculated|…>` với `source` một dòng hoặc nhiều dòng (khối thụt sâu hơn).
    public struct Partition: Sendable, Equatable {
        public var name: String
        public var kind: String
        public var mode: String?
        public var source: String
    }

    public struct Relationship: Sendable, Equatable {
        public var path: String
        public var name: String
        public var fromTable = "", fromColumn = "", toTable = "", toColumn = ""
        public var isActive = true
        public var crossFilteringBehavior = 1
        public var fromCardinality: String?
        public var toCardinality: String?
        public var other: [String: String] = [:]
        public var line = 0
    }

    /// `expression <tên> = <M>` (specs/024): truy vấn dùng chung hoặc tham số, thường ở `expressions.tmdl`.
    public struct Expression: Sendable, Equatable {
        public var path: String
        public var name: String
        /// M nguyên văn; nhiều dòng thì bỏ hai cấp thụt của khối, giữ thụt lề bên trong.
        public var expression: String
        public var description: String?
        public var queryGroup: String?
        /// `lineageTag`, annotation của khối (khoá `annotation <tên>`) và thuộc tính khác.
        public var other: [String: String] = [:]
        public var line = 0
        public var isParameter: Bool {
            expression.range(of: #"IsParameterQuery\s*=\s*true"#, options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    public typealias Annotation = ModelMetadata.Annotation

    public var tables: [Table] = []
    public var relationships: [Relationship] = []
    /// Truy vấn dùng chung và tham số theo thứ tự trong tệp (specs/024).
    public var expressions: [Expression] = []
    /// Annotation cấp 0 của tài liệu `model`, theo thứ tự tệp (specs/024).
    public var modelAnnotations: [Annotation] = []
    /// Thuộc tính mô hình `discourageImplicitMeasures` của tài liệu `model` (specs/025). Không còn trong `otherDocuments`.
    public var discourageImplicitMeasures = false
    /// Dòng `ref table <tên>` của tài liệu `model` theo thứ tự tệp (specs/025): bảng có hay không đã theo tệp bảng, nên không so chữ.
    public var tableRefs: [String] = []
    /// Khối `queryGroup <tên>` của tài liệu `model`, theo thứ tự tệp (specs/024).
    public var queryGroups: [String] = []
    /// Mô tả (`///`) của khối `queryGroup` theo tên; thư mục không mô tả thì không có mục.
    public var queryGroupDescriptions: [String: String] = [:]
    /// `PBI_QueryGroupOrder` của khối `queryGroup` theo tên.
    public var queryGroupOrders: [String: Int] = [:]
    /// Dòng con khác của khối `queryGroup` (ngoài mô tả và `PBI_QueryGroupOrder`), chuẩn hoá, theo tên: BI Pro chưa mang được.
    public var queryGroupBlocks: [String: String] = [:]
    /// Tài liệu không phải bảng hay quan hệ (model.tmdl, vai trò, ngôn ngữ): văn bản chuẩn hoá theo đường dẫn, bỏ các khối đã đọc
    /// thành trường riêng (`expression`, `queryGroup`, annotation mô hình). Tài liệu chỉ có các khối đó thì không có mục.
    public var otherDocuments: [String: String] = [:]
}

public enum TMDLParser {
    // MARK: Phân tích

    private struct Line {
        var number: Int
        var depth: Int
        var text: String        // đã bỏ thụt đầu dòng, giữ nguyên phần còn lại
        var raw: String = ""    // nguyên dòng (đã bỏ khoảng trắng cuối): để giữ thụt lề trong biểu thức như Desktop
    }

    /// Văn bản biểu thức nhiều dòng như Desktop đọc (cổng T065): bỏ đúng `strip` tab đầu mỗi dòng, giữ thụt lề còn lại (kể cả dấu
    /// cách), giữ dòng trống giữa các dòng của khối. Dòng không bắt đầu bằng đủ tab (tệp thụt bằng dấu cách) thì dựng lại theo cấp.
    private static func expressionText(_ lines: [Line], indices: [Int], strip: Int) -> String {
        var parts: [String] = []
        var previous: Int?
        for k in indices {
            let line = lines[k]
            if let previous, line.number - previous > 1 { parts += Array(repeating: "", count: line.number - previous - 1) }
            previous = line.number
            let tabs = line.raw.prefix(while: { $0 == "\t" }).count
            if tabs >= strip {
                parts.append(String(line.raw.dropFirst(strip)))
            } else {
                parts.append(String(repeating: "\t", count: max(0, line.depth - strip)) + line.text)
            }
        }
        return parts.joined(separator: "\n")
    }

    public static func parse(documents: [(path: String, text: String)]) throws -> TMDLModel {
        var model = TMDLModel()
        for doc in documents {
            let lines = try split(doc.text, path: doc.path)
            guard let first = lines.first(where: { !$0.text.hasPrefix("///") }) else { continue }
            let keyword = first.text.split(separator: " ", maxSplits: 1).first.map(String.init) ?? ""
            switch keyword {
            case "table":
                model.tables.append(try parseTable(lines, path: doc.path))
            case "relationship":
                model.relationships += try parseRelationships(lines, path: doc.path)
            default:
                guard ["model", "database", "role", "cultureInfo", "ref", "expression", "perspective", "dataSource", "function"].contains(keyword) else {
                    throw TMDLParseError(path: doc.path, line: first.number, message: lt("không nhận ra khối '\(first.text.prefix(30))' (cần table hoặc relationship)", "unrecognized block '\(first.text.prefix(30))' (expected table or relationship)"))
                }
                let rest = try parseOtherDocument(lines, path: doc.path, isModel: keyword == "model", into: &model)
                if !rest.isEmpty { model.otherDocuments[doc.path] = normalized(rest[...]) }
            }
        }
        return model
    }

    private static func split(_ text: String, path: String) throws -> [Line] {
        var result: [Line] = []
        for (index, raw) in text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            var line = String(raw)
            while line.hasSuffix(" ") || line.hasSuffix("\t") { line.removeLast() }
            if line.isEmpty { continue }
            var depth = 0
            var rest = Substring(line)
            while true {
                if rest.hasPrefix("\t") { depth += 1; rest = rest.dropFirst() }
                else if rest.hasPrefix("    ") { depth += 1; rest = rest.dropFirst(4) }
                else { break }
            }
            result.append(Line(number: index + 1, depth: depth, text: String(rest), raw: line))
        }
        return result
    }

    /// Đọc tên (trong nháy đơn hoặc trần) ở đầu `text`; trả tên và phần còn lại.
    private static func readName(_ text: String, path: String, line: Int, stopAtDot: Bool = false) throws -> (name: String, rest: String) {
        let chars = Array(text)
        if chars.first == "'" {
            var name = "", i = 1
            while i < chars.count {
                if chars[i] == "'" {
                    if i + 1 < chars.count, chars[i + 1] == "'" { name.append("'"); i += 2; continue }
                    return (name, String(chars[(i + 1)...]).trimmingCharacters(in: .whitespaces))
                }
                name.append(chars[i]); i += 1
            }
            throw TMDLParseError(path: path, line: line, message: lt("tên trong nháy đơn không đóng", "unterminated single-quoted name"))
        }
        var name = "", i = 0
        while i < chars.count, !chars[i].isWhitespace, chars[i] != "=", !(stopAtDot && chars[i] == ".") { name.append(chars[i]); i += 1 }
        return (name, String(chars[i...]).trimmingCharacters(in: .whitespaces))
    }

    private static func parseProperty(_ text: String) -> (key: String, value: String?) {
        if let colon = text.firstIndex(of: ":"), !text.prefix(upTo: colon).contains(" ") {
            return (String(text[..<colon]), String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespaces))
        }
        return (text, nil)
    }

    /// Các dòng con (sâu hơn `depth`) bắt đầu ngay sau chỉ số `index`.
    private static func children(of index: Int, in lines: [Line]) -> Range<Int> {
        let depth = lines[index].depth
        var end = index + 1
        while end < lines.count, lines[end].depth > depth { end += 1 }
        return (index + 1)..<end
    }

    private static func parseTable(_ all: [Line], path: String) throws -> TMDLModel.Table {
        guard let headerIndex = all.firstIndex(where: { !$0.text.hasPrefix("///") }) else { throw TMDLParseError(path: path, line: 1, message: lt("tài liệu rỗng", "empty document")) }
        let header = all[headerIndex]
        guard header.depth == 0 else { throw TMDLParseError(path: path, line: header.number, message: lt("thụt lề không đúng ở đầu khối", "incorrect indentation at the start of the block")) }
        let (name, _) = try readName(String(header.text.dropFirst("table".count)).trimmingCharacters(in: .whitespaces), path: path, line: header.number)
        var table = TMDLModel.Table(path: path, name: name, line: header.number)
        table.description = docComment(before: headerIndex, in: all)
        let lines = Array(all[(headerIndex + 1)...])
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.text.hasPrefix("///") { i += 1; continue }
            guard line.depth == 1 else {
                throw TMDLParseError(path: path, line: line.number, message: lt("thụt lề không đúng (cần một cấp dưới table)", "incorrect indentation (one level below table expected)"))
            }
            let body = children(of: i, in: lines)
            let keyword = line.text.split(separator: " ", maxSplits: 1).first.map(String.init) ?? line.text
            switch keyword {
            case "measure":
                table.measures.append(try parseMeasure(lines, at: i, body: body, path: path))
            case "column":
                table.columns.append(try parseColumn(lines, at: i, body: body, path: path))
            case "calculationGroup" where table.calculationGroup == nil:
                table.calculationGroup = try parseCalculationGroup(lines, at: i, body: body, path: path)
            case "hierarchy", "partition", "annotation", "calculationGroup", "changedProperty", "extendedProperty", "refreshPolicy":
                table.opaque.append(normalized(lines[i..<body.upperBound]))
                if keyword == "partition" { table.partitions.append(try parsePartition(lines, at: i, body: body, path: path)) }
            default:
                let (key, value) = parseProperty(line.text)
                if body.count > 0 { table.opaque.append(normalized(lines[i..<body.upperBound])) }
                else if key == "isHidden", value == nil || value == "true" { table.isHidden = true }
                else { table.other[key] = value ?? "" }
            }
            i = body.upperBound
        }
        return table
    }

    /// Đọc khối `expression`, `queryGroup` và annotation mô hình cấp 0 của một tài liệu khác (specs/024); trả các dòng còn lại.
    private static func parseOtherDocument(_ lines: [Line], path: String, isModel: Bool, into model: inout TMDLModel) throws -> [Line] {
        var rest: [Line] = []
        var pendingComments: [Line] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.depth == 0, line.text.hasPrefix("///") { pendingComments.append(line); i += 1; continue }
            let body = children(of: i, in: lines)
            let keyword = line.depth == 0 ? (line.text.split(separator: " ", maxSplits: 1).first.map(String.init) ?? "") : ""
            switch keyword {
            case "expression":
                model.expressions.append(try parseExpression(lines, at: i, body: body, path: path))
                pendingComments = []
            case "queryGroup" where isModel:
                let (name, _) = try readName(String(line.text.dropFirst("queryGroup".count)).trimmingCharacters(in: .whitespaces), path: path, line: line.number)
                model.queryGroups.append(name)
                model.queryGroupDescriptions[name] = docComment(before: i, in: lines)
                var rest: [String] = []
                for child in lines[(i + 1)..<body.upperBound] {
                    if child.depth == 1, child.text.hasPrefix("annotation PBI_QueryGroupOrder"),
                       let order = Int(try annotation(child, path: path).value) {
                        model.queryGroupOrders[name] = order
                    } else {
                        rest.append("\(child.depth) \(child.text)")
                    }
                }
                model.queryGroupBlocks[name] = rest.joined(separator: "\n")
                pendingComments = []
            case "ref" where isModel && body.isEmpty && line.text.hasPrefix("ref table "):
                model.tableRefs.append((try? readName(String(line.text.dropFirst("ref table ".count)), path: path, line: line.number).0) ?? "")
                rest += pendingComments
                pendingComments = []
            case "annotation" where isModel && body.isEmpty:
                let (name, value) = try annotation(line, path: path)
                model.modelAnnotations.append(TMDLModel.Annotation(name: name, value: value))
                pendingComments = []
            case "model" where isModel:
                // `discourageImplicitMeasures` (specs/025) đọc thành trường riêng; các thuộc tính khác giữ để so như cũ.
                rest += pendingComments
                pendingComments = []
                rest.append(line)
                var k = body.lowerBound
                while k < body.upperBound {
                    let child = lines[k]
                    let block = children(of: k, in: lines).clamped(to: body)
                    let (key, value) = parseProperty(child.text)
                    if child.depth == line.depth + 1, key == "discourageImplicitMeasures", block.isEmpty {
                        model.discourageImplicitMeasures = value == nil || value == "true"
                    } else {
                        rest += lines[k..<max(block.upperBound, k + 1)]
                    }
                    k = max(block.upperBound, k + 1)
                }
            default:
                rest += pendingComments
                pendingComments = []
                rest += lines[i..<body.upperBound]
            }
            i = body.upperBound
        }
        return rest + pendingComments
    }

    /// `annotation <tên> = <giá trị>`: giá trị là phần sau ` = ` đầu tiên sau tên, giữ nguyên.
    private static func annotation(_ line: Line, path: String) throws -> (name: String, value: String) {
        let (name, rest) = try readName(String(line.text.dropFirst("annotation".count)).trimmingCharacters(in: .whitespaces), path: path, line: line.number)
        guard rest.hasPrefix("=") else {
            throw TMDLParseError(path: path, line: line.number, message: lt("thiếu '=' sau tên annotation \(name)", "missing '=' after annotation name \(name)"))
        }
        return (name, String(rest.dropFirst()).trimmingCharacters(in: .whitespaces))
    }

    private static func parseExpression(_ lines: [Line], at index: Int, body: Range<Int>, path: String) throws -> TMDLModel.Expression {
        let line = lines[index]
        let (name, rest) = try readName(String(line.text.dropFirst("expression".count)).trimmingCharacters(in: .whitespaces), path: path, line: line.number)
        guard !name.isEmpty else { throw TMDLParseError(path: path, line: line.number, message: lt("expression thiếu tên", "expression has no name")) }
        guard rest.hasPrefix("=") else {
            throw TMDLParseError(path: path, line: line.number, message: lt("thiếu dấu '=' và M sau tên expression \(name)", "missing '=' and M after expression name \(name)"))
        }
        var expression = TMDLModel.Expression(path: path, name: name, expression: String(rest.dropFirst()).trimmingCharacters(in: .whitespaces),
                                              line: line.number)
        expression.description = docComment(before: index, in: lines)
        let multi = multilineExpression(lines, body: body, depth: line.depth)
        if expression.expression.isEmpty { expression.expression = multi.text }
        var k = body.lowerBound
        while k < body.upperBound {
            let prop = lines[k]
            let block = children(of: k, in: lines).clamped(to: body)
            defer { k = max(block.upperBound, k + 1) }
            if multi.consumed.contains(k) || prop.text.hasPrefix("///") { continue }
            if prop.text.hasPrefix("annotation "), block.isEmpty {
                let (key, value) = try annotation(prop, path: path)
                expression.other["annotation \(key)"] = value
                continue
            }
            let (key, value) = parseProperty(prop.text)
            if key == "queryGroup", block.isEmpty {
                expression.queryGroup = try value.map { try readName($0, path: path, line: prop.number).name }
            } else if block.isEmpty {
                expression.other[key] = value ?? ""
            } else {
                expression.other[key] = normalized(lines[k..<block.upperBound])
            }
        }
        return expression
    }

    /// Khối `calculationGroup` (hợp đồng T1): `precedence`, các `calculationItem`; khối con khác vào `other`.
    private static func parseCalculationGroup(_ lines: [Line], at index: Int, body: Range<Int>, path: String) throws -> TMDLModel.CalculationGroup {
        let line = lines[index]
        var group = TMDLModel.CalculationGroup(line: line.number)
        group.description = docComment(before: index, in: lines)
        var k = body.lowerBound
        while k < body.upperBound {
            let child = lines[k]
            let block = children(of: k, in: lines).clamped(to: body)
            defer { k = max(block.upperBound, k + 1) }
            if child.text.hasPrefix("///") { continue }
            if child.text.hasPrefix("calculationItem ") {
                group.items.append(try parseCalculationItem(lines, at: k, body: block, path: path))
                continue
            }
            let (key, value) = parseProperty(child.text)
            if key == "precedence", block.isEmpty, let number = value.flatMap({ Int($0) }) {
                group.precedence = number
            } else if let eq = child.text.range(of: " = "), !child.text[..<eq.lowerBound].contains(" ") {
                // `tên = biểu thức` (như `multipleOrEmptySelectionExpression = …`): giữ biểu thức, kể cả nhiều dòng.
                let name = String(child.text[..<eq.lowerBound])
                let inline = String(child.text[eq.upperBound...]).trimmingCharacters(in: .whitespaces)
                group.other[name] = inline.isEmpty ? normalized(lines[block]) : inline
            } else {
                group.other[key] = block.isEmpty ? (value ?? "") : normalized(lines[k..<block.upperBound])
            }
        }
        return group
    }

    /// `calculationItem <tên> = <DAX>`: biểu thức một dòng, hoặc nhiều dòng sâu hơn hai cấp ngay sau; rồi `ordinal`, `formatStringDefinition`.
    private static func parseCalculationItem(_ lines: [Line], at index: Int, body: Range<Int>, path: String) throws -> TMDLModel.CalculationGroup.Item {
        let line = lines[index]
        let (name, rest) = try readName(String(line.text.dropFirst("calculationItem".count)).trimmingCharacters(in: .whitespaces), path: path, line: line.number)
        guard !name.isEmpty else { throw TMDLParseError(path: path, line: line.number, message: lt("calculationItem thiếu tên", "calculationItem has no name")) }
        guard rest.hasPrefix("=") else {
            throw TMDLParseError(path: path, line: line.number, message: lt("thiếu dấu '=' và biểu thức sau tên mục \(name)", "missing '=' and expression after calculation item name \(name)"))
        }
        var item = TMDLModel.CalculationGroup.Item(name: name, expression: String(rest.dropFirst()).trimmingCharacters(in: .whitespaces))
        item.description = docComment(before: index, in: lines)
        // Biểu thức nhiều dòng: các dòng sâu hơn hai cấp liền ngay sau tiêu đề (trước thuộc tính đầu tiên).
        var k = body.lowerBound
        var leading: [Int] = []
        while k < body.upperBound, lines[k].depth >= line.depth + 2 { leading.append(k); k += 1 }
        if item.expression.isEmpty {
            item.expression = expressionText(lines, indices: leading, strip: line.depth + 2).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        while k < body.upperBound {
            let prop = lines[k]
            let block = children(of: k, in: lines).clamped(to: body)
            defer { k = max(block.upperBound, k + 1) }
            if prop.text.hasPrefix("///") { continue }
            if prop.text.hasPrefix("formatStringDefinition"),
               prop.text.dropFirst("formatStringDefinition".count).trimmingCharacters(in: .whitespaces).hasPrefix("=") {
                let inline = String(prop.text.drop(while: { $0 != "=" }).dropFirst()).trimmingCharacters(in: .whitespaces)
                item.formatStringDefinition = inline.isEmpty
                    ? expressionText(lines, indices: Array(block), strip: prop.depth + 2).trimmingCharacters(in: .whitespacesAndNewlines)
                    : inline
                continue
            }
            let (key, value) = parseProperty(prop.text)
            if key == "ordinal", block.isEmpty, let number = value.flatMap({ Int($0) }) {
                item.ordinal = number
            } else {
                item.other[key] = block.isEmpty ? (value ?? "") : normalized(lines[k..<block.upperBound])
            }
        }
        return item
    }

    private static func parsePartition(_ lines: [Line], at index: Int, body: Range<Int>, path: String) throws -> TMDLModel.Partition {
        let line = lines[index]
        let (name, rest) = try readName(String(line.text.dropFirst("partition".count)).trimmingCharacters(in: .whitespaces), path: path, line: line.number)
        guard rest.hasPrefix("=") else {
            throw TMDLParseError(path: path, line: line.number, message: lt("thiếu '= <kiểu>' sau tên phân vùng \(name)", "missing '= <kind>' after partition name \(name)"))
        }
        var partition = TMDLModel.Partition(name: name, kind: String(rest.dropFirst()).trimmingCharacters(in: .whitespaces), mode: nil, source: "")
        var k = body.lowerBound
        while k < body.upperBound {
            let prop = lines[k]
            let (key, value) = parseProperty(prop.text)
            if prop.text.hasPrefix("source") && prop.text.dropFirst("source".count).trimmingCharacters(in: .whitespaces).hasPrefix("=") {
                let inline = String(prop.text.drop(while: { $0 != "=" }).dropFirst()).trimmingCharacters(in: .whitespaces)
                let block = children(of: k, in: lines).clamped(to: body)
                if inline.isEmpty, !block.isEmpty {
                    let base = block.map { lines[$0].depth }.min() ?? 0
                    partition.source = expressionText(lines, indices: Array(block), strip: base)
                } else {
                    partition.source = inline
                }
                k = max(block.upperBound, k + 1)
                continue
            }
            if prop.depth == line.depth + 1, key == "mode" { partition.mode = value }
            k += 1
        }
        return partition
    }

    private static func normalized(_ lines: ArraySlice<Line>) -> String {
        lines.map { String(repeating: "\t", count: $0.depth) + $0.text }.joined(separator: "\n")
    }

    private static func docComment(before index: Int, in lines: [Line]) -> String? {
        var comments: [String] = []
        var j = index - 1
        while j >= 0, lines[j].text.hasPrefix("///"), lines[j].depth == lines[index].depth {
            comments.append(String(lines[j].text.dropFirst(3)).trimmingCharacters(in: CharacterSet(charactersIn: " ")))
            j -= 1
        }
        return comments.isEmpty ? nil : comments.reversed().joined(separator: "\n")
    }

    /// Biểu thức nhiều dòng: các dòng sâu hơn `depth + 1` (hai cấp dưới đối tượng); bỏ thụt lề chung.
    private static func multilineExpression(_ lines: [Line], body: Range<Int>, depth: Int) -> (text: String, consumed: Set<Int>) {
        let indices = body.filter { lines[$0].depth >= depth + 2 }
        let text = expressionText(lines, indices: indices, strip: depth + 2)
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), Set(indices))
    }

    private static func parseMeasure(_ lines: [Line], at index: Int, body: Range<Int>, path: String) throws -> TMDLModel.Measure {
        let line = lines[index]
        let (name, rest) = try readName(String(line.text.dropFirst("measure".count)).trimmingCharacters(in: .whitespaces), path: path, line: line.number)
        guard !name.isEmpty else { throw TMDLParseError(path: path, line: line.number, message: lt("measure thiếu tên", "measure has no name")) }
        guard rest.hasPrefix("=") else { throw TMDLParseError(path: path, line: line.number, message: lt("thiếu dấu '=' và biểu thức sau tên measure \(name)", "missing '=' and expression after measure name \(name)")) }
        var measure = TMDLModel.Measure(name: name, expression: String(rest.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines), line: line.number)
        measure.description = docComment(before: index, in: lines)
        let multi = multilineExpression(lines, body: body, depth: line.depth)
        if measure.expression.isEmpty { measure.expression = multi.text }
        for k in body where !multi.consumed.contains(k) {
            let prop = lines[k]
            if prop.text.hasPrefix("///") { continue }
            let (key, value) = parseProperty(prop.text)
            switch key {
            case "formatString": measure.formatString = value
            case "displayFolder": measure.displayFolder = value
            case "isHidden": measure.isHidden = value == nil || value == "true"
            default: measure.other[key] = value ?? ""
            }
        }
        return measure
    }

    private static func parseColumn(_ lines: [Line], at index: Int, body: Range<Int>, path: String) throws -> TMDLModel.Column {
        let line = lines[index]
        let (name, rest) = try readName(String(line.text.dropFirst("column".count)).trimmingCharacters(in: .whitespaces), path: path, line: line.number)
        guard !name.isEmpty else { throw TMDLParseError(path: path, line: line.number, message: lt("column thiếu tên", "column has no name")) }
        var column = TMDLModel.Column(name: name, line: line.number)
        column.description = docComment(before: index, in: lines)
        var multi: (text: String, consumed: Set<Int>) = ("", [])
        if rest.hasPrefix("=") {
            column.expression = String(rest.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            multi = multilineExpression(lines, body: body, depth: line.depth)
            if column.expression?.isEmpty == true { column.expression = multi.text }
        } else if !rest.isEmpty {
            throw TMDLParseError(path: path, line: line.number, message: lt("sau tên cột chỉ được có '=' và biểu thức", "only '=' and an expression may follow a column name"))
        }
        for k in body where !multi.consumed.contains(k) {
            let prop = lines[k]
            if prop.text.hasPrefix("///") { continue }
            let (key, value) = parseProperty(prop.text)
            switch key {
            case "dataType": column.dataType = value
            case "isHidden": column.isHidden = value == nil || value == "true"
            case "isKey": column.isKey = value == nil || value == "true"
            case "formatString": column.formatString = value
            case "displayFolder": column.displayFolder = value
            case "dataCategory": column.dataCategory = value
            case "summarizeBy": column.summarizeBy = value
            case "sourceColumn": column.sourceColumn = value
            case "sortByColumn": column.sortByColumn = try value.map { try readName($0, path: path, line: prop.number).name }
            default: column.other[key] = value ?? ""
            }
        }
        return column
    }

    private static func parseRelationships(_ all: [Line], path: String) throws -> [TMDLModel.Relationship] {
        var result: [TMDLModel.Relationship] = []
        var i = 0
        while i < all.count {
            let line = all[i]
            if line.text.hasPrefix("///") { i += 1; continue }
            guard line.depth == 0, line.text.hasPrefix("relationship") else {
                throw TMDLParseError(path: path, line: line.number, message: lt("cần khối relationship", "a relationship block is required"))
            }
            let (name, _) = try readName(String(line.text.dropFirst("relationship".count)).trimmingCharacters(in: .whitespaces), path: path, line: line.number)
            var relationship = TMDLModel.Relationship(path: path, name: name, line: line.number)
            let body = children(of: i, in: all)
            for k in body {
                let (key, value) = parseProperty(all[k].text)
                switch key {
                case "fromColumn", "toColumn":
                    let (table, column) = try splitColumnRef(value ?? "", path: path, line: all[k].number)
                    if key == "fromColumn" { relationship.fromTable = table; relationship.fromColumn = column }
                    else { relationship.toTable = table; relationship.toColumn = column }
                case "isActive": relationship.isActive = value != "false"
                case "crossFilteringBehavior": relationship.crossFilteringBehavior = value == "bothDirections" ? 2 : 1
                case "fromCardinality": relationship.fromCardinality = value
                case "toCardinality": relationship.toCardinality = value
                default: relationship.other[key] = value ?? ""
                }
            }
            result.append(relationship)
            i = body.upperBound
        }
        return result
    }

    /// `Bảng.Cột` với mỗi phần trần hoặc trong nháy đơn.
    private static func splitColumnRef(_ text: String, path: String, line: Int) throws -> (table: String, column: String) {
        let (table, rest) = try readName(text, path: path, line: line, stopAtDot: true)
        guard rest.hasPrefix("."), !table.isEmpty else { throw TMDLParseError(path: path, line: line, message: lt("cần dạng Bảng.Cột", "the form Table.Column is required")) }
        let (column, tail) = try readName(String(rest.dropFirst()), path: path, line: line, stopAtDot: true)
        guard !column.isEmpty, tail.isEmpty else { throw TMDLParseError(path: path, line: line, message: lt("cần dạng Bảng.Cột", "the form Table.Column is required")) }
        return (table, column)
    }

    // MARK: So sánh và tính thao tác

    private static func summarizeCode(_ name: String) -> Int? {
        ["default": 1, "none": 2, "sum": 3, "min": 4, "max": 5, "count": 6, "average": 7, "distinctCount": 8][name]
    }

    /// Thao tác đưa mô hình viết bằng `old` thành mô hình viết bằng `new`. Có lỗi cú pháp hoặc mục ngoài phạm vi thì `edits` rỗng
    /// và `issues` liệt kê từng mục (áp nguyên khối).
    /// `lenient`: vẫn trả thao tác làm được khi có mục chưa áp dụng được (dùng khi mở dự án `.pbip`: TMDL là nguồn, `cache.abf`
    /// là dữ liệu; phần ngoài phạm vi thành cảnh báo). Lỗi cú pháp vẫn chặn.
    public static func edits(old: [(path: String, text: String)], new: [(path: String, text: String)], lenient: Bool = false) -> TMDLApplyResult {
        var issues: [TMDLIssue] = []
        let oldModel: TMDLModel
        do { oldModel = try parse(documents: old) } catch let error as TMDLParseError {
            return TMDLApplyResult(edits: ModelEdits(), issues: [TMDLIssue(path: error.path, line: error.line, message: lt("văn bản gốc không đọc được: \(error.message)", "the original text can't be read: \(error.message)"))])
        } catch { return TMDLApplyResult(edits: ModelEdits(), issues: [TMDLIssue(path: "", line: nil, message: "\(error)")]) }
        // Phân tích từng tài liệu mới riêng để báo lỗi đúng tệp.
        var newDocs: [(path: String, text: String)] = []
        for doc in new {
            do { _ = try parse(documents: [doc]); newDocs.append(doc) } catch let error as TMDLParseError {
                issues.append(TMDLIssue(path: error.path, line: error.line, message: error.message))
            } catch { issues.append(TMDLIssue(path: doc.path, line: nil, message: "\(error)")) }
        }
        guard issues.isEmpty, let newModel = try? parse(documents: newDocs) else { return TMDLApplyResult(edits: ModelEdits(), issues: issues) }

        var edits = ModelEdits()
        func issue(_ path: String, _ line: Int?, _ message: String, unrepresented: Bool = false) {
            issues.append(TMDLIssue(path: path, line: line, message: message, unrepresented: unrepresented))
        }

        for (path, text) in newModel.otherDocuments where oldModel.otherDocuments[path] != text {
            issue(path, nil, lt("tài liệu này (model, vai trò, ngôn ngữ) chưa áp dụng được", "this document (model, roles, cultures) can't be applied yet"),
                  unrepresented: true)
        }
        diffExpressions(oldModel, newModel, newPaths: Set(newDocs.map(\.path)), edits: &edits) { issue($0, $1, $2, unrepresented: $3) }
        diffModelAnnotations(oldModel, newModel, edits: &edits) { issue($0, $1, $2, unrepresented: $3) }
        // `discourageImplicitMeasures` (specs/025 hợp đồng T4): bật trước khi thêm nhóm; tắt khi còn nhóm thì Desktop từ chối mở dự án.
        var turnOff = false
        if !oldModel.discourageImplicitMeasures, newModel.discourageImplicitMeasures {
            edits.append(.setDiscourageImplicitMeasures(true))
        } else if oldModel.discourageImplicitMeasures, !newModel.discourageImplicitMeasures {
            if newModel.tables.contains(where: { $0.calculationGroup != nil }) {
                issue("model.tmdl", nil, lt("không bỏ được discourageImplicitMeasures khi mô hình còn nhóm tính toán (Power BI Desktop cũng không mở dự án như vậy)",
                                            "discourageImplicitMeasures can't be removed while the model has calculation groups (Power BI Desktop won't open such a project either)"))
            } else {
                turnOff = true
            }
        }
        let oldTables = Dictionary(oldModel.tables.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let newTableNames = Set(newModel.tables.map(\.name))
        // Nhóm tính toán đổi tên: bảng nhóm cũ mất, bảng nhóm mới cùng `lineageTag` (Desktop giữ thẻ khi đổi tên, QUAN-SAT §7 bước 05).
        var renamedGroup: [String: String] = [:]
        for t in newModel.tables where t.calculationGroup != nil && oldTables[t.name] == nil {
            if let tag = t.other["lineageTag"], let before = oldModel.tables.first(where: {
                $0.calculationGroup != nil && !newTableNames.contains($0.name) && $0.other["lineageTag"] == tag && !renamedGroup.values.contains($0.name)
            }) { renamedGroup[t.name] = before.name }
        }
        for t in oldModel.tables where !newTableNames.contains(t.name) {
            if t.calculationGroup != nil {
                if !renamedGroup.values.contains(t.name) { edits.append(.deleteCalculationGroup(tableName: t.name)) }
                continue
            }
            issue(t.path, nil, lt("xoá bảng \(t.name) chưa được hỗ trợ", "deleting table \(t.name) isn't supported yet"))
        }
        var groupEdits = ModelEdits()
        for table in newModel.tables {
            let before = oldTables[table.name] ?? renamedGroup[table.name].flatMap { oldTables[$0] }
            if table.calculationGroup != nil || before?.calculationGroup != nil {
                diffCalculationGroup(before, table, edits: &groupEdits) { issue($0, $1, $2, unrepresented: $3) }
                continue
            }
            guard let before else {
                issue(table.path, table.line, lt("bảng mới \(table.name) cần nguồn dữ liệu, hãy tạo qua Get Data hoặc Bảng mới", "the new table \(table.name) needs a data source; create it through Get Data or New table"))
                continue
            }
            diffTable(before, table, edits: &edits) { issue($0, $1, $2, unrepresented: $3) }
        }
        let kept = oldModel.tables.filter { $0.calculationGroup != nil && (newTableNames.contains($0.name) || renamedGroup.values.contains($0.name)) }
        for edit in orderedGroupUpserts(groupEdits.items, oldPrecedences: kept.compactMap { t in t.calculationGroup.map { (t.name, $0.precedence) } }) {
            edits.append(edit)
        }
        if turnOff { edits.append(.setDiscourageImplicitMeasures(false)) }

        // Quan hệ
        let oldRel = Dictionary(oldModel.relationships.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let newRelNames = Set(newModel.relationships.map(\.name))
        for r in oldModel.relationships where !newRelNames.contains(r.name) { edits.append(.deleteRelationship(name: r.name)) }
        for r in newModel.relationships {
            guard let before = oldRel[r.name] else {
                if r.fromCardinality == "one" { issue(r.path, r.line, lt("quan hệ một-một chưa được hỗ trợ", "one-to-one relationships aren't supported yet")) }
                else if r.toCardinality == "many" { issue(r.path, r.line, lt("quan hệ nhiều-nhiều chưa được hỗ trợ", "many-to-many relationships aren't supported yet")) }
                else if r.fromTable.isEmpty || r.toTable.isEmpty { issue(r.path, r.line, lt("quan hệ \(r.name) thiếu fromColumn hoặc toColumn", "relationship \(r.name) is missing fromColumn or toColumn")) }
                else {
                    edits.append(.addRelationship(NewRelationship(name: r.name, fromTable: r.fromTable, fromColumn: r.fromColumn, toTable: r.toTable,
                                                                  toColumn: r.toColumn, fromMany: true, toMany: false, isActive: r.isActive,
                                                                  crossFilteringBehavior: r.crossFilteringBehavior)))
                }
                continue
            }
            if (before.fromTable, before.fromColumn, before.toTable, before.toColumn) != (r.fromTable, r.fromColumn, r.toTable, r.toColumn) {
                issue(r.path, r.line, lt("đổi cột đầu quan hệ \(r.name) chưa được hỗ trợ (xoá rồi tạo quan hệ mới)", "changing the end columns of relationship \(r.name) isn't supported yet (delete it and create a new one)"))
            }
            if before.fromCardinality != r.fromCardinality || before.toCardinality != r.toCardinality {
                issue(r.path, r.line, lt("đổi bản số quan hệ \(r.name) chưa được hỗ trợ", "changing the cardinality of relationship \(r.name) isn't supported yet"))
            }
            if before.other != r.other { issue(r.path, r.line, lt("thuộc tính khác của quan hệ \(r.name) chưa được hỗ trợ", "other properties of relationship \(r.name) aren't supported yet"), unrepresented: true) }
            var patch = RelationshipPatch()
            if before.isActive != r.isActive { patch.isActive = r.isActive }
            if before.crossFilteringBehavior != r.crossFilteringBehavior { patch.crossFilteringBehavior = r.crossFilteringBehavior }
            if patch != RelationshipPatch() { edits.append(.updateRelationship(name: r.name, patch: patch)) }
        }
        return TMDLApplyResult(edits: issues.isEmpty || lenient ? edits : ModelEdits(), issues: issues)
    }

    /// Truy vấn dùng chung và tham số (specs/024 hợp đồng P3). Truy vấn mà tài liệu chứa nó không có trong `new` thì không coi là
    /// bị xoá: tệp `expressions.tmdl` vắng hẳn là chưa ghi (dự án 0.5.x), không phải xoá hết (rủi ro ở plan).
    private static func diffExpressions(_ old: TMDLModel, _ new: TMDLModel, newPaths: Set<String>, edits: inout ModelEdits,
                                        report: (String, Int?, String, Bool) -> Void) {
        let oldByName = Dictionary(old.expressions.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let newNames = Set(new.expressions.map(\.name))
        var renamedFrom: [String: TMDLModel.Expression] = [:]
        var renamedOld = Set<String>()
        var foldersChanged = false
        for e in new.expressions where oldByName[e.name] == nil {
            guard let tag = e.other["lineageTag"],
                  let before = old.expressions.first(where: { !newNames.contains($0.name) && !renamedOld.contains($0.name) && $0.other["lineageTag"] == tag })
            else { continue }
            renamedFrom[e.name] = before
            renamedOld.insert(before.name)
        }
        // Tệp vắng hẳn: Desktop xoá `expressions.tmdl` khi xoá truy vấn cuối (QUAN-SAT §6 bước 11) và luôn ghi `PBI_QueryOrder`; dự án
        // 0.5.x chưa từng có tệp lẫn chú thích này. Nên chỉ coi là xoá khi `PBI_QueryOrder` có mà không còn tên.
        let queryOrder = new.modelAnnotations.first { $0.name == "PBI_QueryOrder" }
            .flatMap { try? JSONDecoder().decode([String].self, from: Data($0.value.utf8)) }.map(Set.init)
        for e in old.expressions where !newNames.contains(e.name) && !renamedOld.contains(e.name)
            && (newPaths.contains(e.path) || queryOrder.map { !$0.contains(e.name) } == true) {
            edits.append(.dropQuery(name: e.name))
        }
        for e in new.expressions {
            let before = oldByName[e.name] ?? renamedFrom[e.name]
            guard let before else {
                edits.append(.setQuery(name: e.name, expression: e.expression, description: e.description))
                if e.queryGroup != nil { foldersChanged = true }
                continue
            }
            let renamed = before.name != e.name
            if renamed || before.expression != e.expression || before.description != e.description {
                let description = before.description == e.description ? nil : (e.description ?? "")
                edits.append(.setQuery(name: e.name, expression: e.expression, description: description,
                                       previousName: renamed ? before.name : nil))
            }
            if before.queryGroup != e.queryGroup { foldersChanged = true }
            if before.other != e.other {
                report(e.path, e.line, lt("thuộc tính khác của truy vấn \(e.name) (ví dụ lineageTag) chưa sửa được", "other properties of query \(e.name) (for example lineageTag) can't be edited yet"), true)
            }
        }
        if old.queryGroupBlocks != new.queryGroupBlocks {
            report("model.tmdl", nil, lt("thuộc tính khác của thư mục truy vấn (queryGroup) chưa sửa được", "other properties of a query folder (queryGroup) can't be edited yet"), true)
        }
        // Thư mục (T031): một gói `syncQueryMetadata` chỉ cho truy vấn dùng chung, sau mọi `setQuery`/`dropQuery`. Dự án 0.5.x (không
        // `PBI_QueryOrder`) chưa ghi thư mục ra TMDL nên vắng thư mục không phải là xoá: chỉ báo.
        let groupsChanged = old.queryGroups != new.queryGroups || old.queryGroupDescriptions != new.queryGroupDescriptions
            || old.queryGroupOrders != new.queryGroupOrders
        guard foldersChanged || groupsChanged else { return }
        guard queryOrder != nil else {
            report("model.tmdl", nil, lt("thư mục truy vấn (queryGroup) đổi chưa áp dụng được", "query folder (queryGroup) changes can't be applied yet"), false)
            return
        }
        edits.append(.syncQueryMetadata(ModelEdit.QueryMetadataSync(
            groups: new.queryGroups.enumerated().map {
                ModelMetadata.QueryGroupDefinition(folder: $0.element, description: new.queryGroupDescriptions[$0.element],
                                                   order: new.queryGroupOrders[$0.element] ?? $0.offset)
            },
            queryGroupFolders: Dictionary(new.expressions.compactMap { e in e.queryGroup.map { (e.name, $0) } }, uniquingKeysWith: { a, _ in a }),
            tableDescriptions: [:], expressionDescriptions: [:], excludedFromRefresh: [], expressionsOnly: true)))
    }

    /// Chú thích mô hình (specs/024 hợp đồng P3): mới hoặc khác thì `setModelAnnotation`; chú thích riêng BI Pro (`BIPro_`) bỏ qua;
    /// chú thích mất thì `removeModelAnnotation` khi `model.tmdl` mới có `PBI_QueryOrder` (Desktop luôn ghi; T032), không có thì là dự án
    /// 0.5.x chưa ghi chú thích nào: chỉ `unrepresented`.
    private static func diffModelAnnotations(_ old: TMDLModel, _ new: TMDLModel, edits: inout ModelEdits,
                                             report: (String, Int?, String, Bool) -> Void) {
        let oldValues = Dictionary(old.modelAnnotations.map { ($0.name, $0.value) }, uniquingKeysWith: { a, _ in a })
        let newNames = Set(new.modelAnnotations.map(\.name))
        for a in new.modelAnnotations where !TMDLWriter.isBIProAnnotation(a.name) && oldValues[a.name] != a.value {
            edits.append(.setModelAnnotation(name: a.name, value: a.value))
        }
        let desktopWritten = newNames.contains("PBI_QueryOrder")
        for a in old.modelAnnotations where !newNames.contains(a.name) && !TMDLWriter.isBIProAnnotation(a.name) {
            if desktopWritten { edits.append(.removeModelAnnotation(name: a.name)); continue }
            report("model.tmdl", nil, lt("xoá chú thích mô hình \(a.name) chưa được hỗ trợ", "deleting model annotation \(a.name) isn't supported yet"), true)
        }
    }

    /// Định nghĩa nhóm của bảng TMDL như `ModelMetadata` đọc (hợp đồng T1): cột nhóm là cột `sourceColumn: Name`; thứ tự mục là thứ tự
    /// khối (dòng `ordinal:` nếu có thì xếp theo nó trước).
    public static func calculationGroupDefinition(_ table: TMDLModel.Table) -> ModelMetadata.CalculationGroupDefinition? {
        guard let group = table.calculationGroup else { return nil }
        let column = table.columns.first { $0.sourceColumn?.caseInsensitiveCompare("Name") == .orderedSame }?.name
            ?? table.columns.first { !$0.isCalculated && $0.name.caseInsensitiveCompare("Ordinal") != .orderedSame }?.name ?? "Name"
        let items = group.items.enumerated().sorted { ($0.element.ordinal ?? $0.offset, $0.offset) < ($1.element.ordinal ?? $1.offset, $1.offset) }
            .map(\.element).enumerated().map {
                ModelMetadata.CalculationItemDefinition(name: $1.name, expression: $1.expression, ordinal: $0, formatStringExpression: $1.formatStringDefinition)
            }
        return ModelMetadata.CalculationGroupDefinition(tableName: table.name, columnName: column, precedence: group.precedence, items: items)
    }

    /// Thao tác nhóm áp lần lượt, mỗi upsert kiểm precedence với các nhóm lúc đó: đổi chéo (A 0 → 1, B 1 → 0) sẽ va nhau giữa chừng.
    /// Khi có va thì qua hai lượt: mọi nhóm sang precedence tạm chưa ai dùng, rồi về giá trị mới.
    private static func orderedGroupUpserts(_ edits: [ModelEdit], oldPrecedences: [(String, Int)]) -> [ModelEdit] {
        let same: (String, String) -> Bool = { $0.caseInsensitiveCompare($1) == .orderedSame }
        var state = oldPrecedences
        var clash = false
        for case let .upsertCalculationGroup(previous, group) in edits {
            let current = previous ?? group.tableName
            state.removeAll { same($0.0, current) }
            if state.contains(where: { $0.1 == group.precedence }) { clash = true }
            state.append((group.tableName, group.precedence))
        }
        guard clash else { return edits }
        let upserts = edits.compactMap { edit -> (String?, ModelMetadata.CalculationGroupDefinition)? in
            if case let .upsertCalculationGroup(previous, group) = edit { return (previous, group) } else { return nil }
        }
        let start = (oldPrecedences.map(\.1) + upserts.map(\.1.precedence)).max().map { $0 + 1 } ?? 0
        let others = edits.filter { if case .upsertCalculationGroup = $0 { false } else { true } }
        let parked = upserts.enumerated().map { i, u -> ModelEdit in
            .upsertCalculationGroup(previousName: u.0, group: ModelMetadata.CalculationGroupDefinition(
                tableName: u.1.tableName, columnName: u.1.columnName, precedence: start + i, items: u.1.items))
        }
        return others + parked + upserts.map { .upsertCalculationGroup(previousName: $0.1.tableName, group: $0.1) }
    }

    /// Nhóm tính toán (specs/025 hợp đồng T4): định nghĩa khác (mục, biểu thức, thứ tự, precedence, tên bảng hay cột) thành một
    /// `.upsertCalculationGroup`; phần BI Pro chưa mang được (mô tả, thuộc tính lạ) thành `unrepresented`.
    private static func diffCalculationGroup(_ old: TMDLModel.Table?, _ new: TMDLModel.Table, edits: inout ModelEdits,
                                             report: (String, Int?, String, Bool) -> Void) {
        guard let group = new.calculationGroup, let definition = calculationGroupDefinition(new) else {
            report(new.path, new.line, lt("đổi bảng \(new.name) giữa nhóm tính toán và bảng thường chưa được hỗ trợ", "turning table \(new.name) into or out of a calculation group isn't supported yet"), false)
            return
        }
        if let old, old.calculationGroup == nil {
            report(new.path, new.line, lt("đổi bảng \(new.name) giữa nhóm tính toán và bảng thường chưa được hỗ trợ", "turning table \(new.name) into or out of a calculation group isn't supported yet"), false)
            return
        }
        let before = old.flatMap(calculationGroupDefinition)
        if before != definition { edits.append(.upsertCalculationGroup(previousName: old?.name, group: definition)) }
        let oldGroup = old?.calculationGroup
        let unsupported = group.other != (oldGroup?.other ?? [:]) || group.description != oldGroup?.description
            || zip(group.items, group.items.map { item in oldGroup?.items.first { $0.name == item.name } }).contains { item, previous in
                item.other != (previous?.other ?? [:]) || item.description != previous?.description
            }
        if unsupported {
            report(new.path, group.line, lt("mô tả hoặc thuộc tính khác của nhóm tính toán \(new.name) chưa áp dụng được", "the description or other properties of calculation group \(new.name) can't be applied yet"), true)
        }
        func plain(_ list: [TMDLModel.Measure]) -> [TMDLModel.Measure] { list.map { var m = $0; m.line = 0; return m } }
        // Cột và khối khác (hierarchy…) của bảng nhóm: BI Pro chỉ mang tên cột nhóm (đã ở định nghĩa) và phân vùng theo tên bảng.
        func plainColumns(_ t: TMDLModel.Table) -> [TMDLModel.Column] {
            t.columns.map { var c = $0; c.line = 0; if c.sourceColumn?.caseInsensitiveCompare("Name") == .orderedSame { c.name = "" }; return c }
        }
        func plainOpaque(_ t: TMDLModel.Table) -> [String] { t.opaque.filter { !$0.drop(while: { $0 == "\t" }).hasPrefix("partition ") } }
        if let old, plainColumns(old) != plainColumns(new) || plainOpaque(old) != plainOpaque(new) || old.other != new.other {
            report(new.path, new.line, lt("cột hay hierarchy của bảng nhóm tính toán \(new.name) chưa áp dụng được", "columns or hierarchies of calculation group table \(new.name) can't be applied yet"), true)
        }
        if old.map({ plain($0.measures) != plain(new.measures) || $0.description != new.description || $0.isHidden != new.isHidden }) ?? !new.measures.isEmpty {
            report(new.path, new.line, lt("measure, mô tả hay ẩn của bảng nhóm tính toán \(new.name) chưa áp dụng được", "measures, the description or hiding of calculation group table \(new.name) can't be applied yet"), true)
        }
    }

    private static func assign(_ old: String?, _ new: String?) -> Assignment<String>? {
        old == new ? nil : (new.map { .set($0) } ?? .clear)
    }

    private static func diffTable(_ old: TMDLModel.Table, _ new: TMDLModel.Table, edits: inout ModelEdits,
                                  report: (String, Int?, String, Bool) -> Void) {
        func issue(_ path: String, _ line: Int?, _ message: String, unrepresented: Bool = false) { report(path, line, message, unrepresented) }
        if old.isHidden != new.isHidden { edits.append(.updateTable(name: new.name, patch: TablePatch(isHidden: new.isHidden))) }
        if old.other != new.other { issue(new.path, new.line, lt("thuộc tính của bảng \(new.name) (ví dụ lineageTag) chưa sửa được", "properties of table \(new.name) (for example lineageTag) can't be edited yet"), unrepresented: true) }
        if old.description != new.description { issue(new.path, new.line, lt("mô tả bảng \(new.name) chưa sửa được", "the description of table \(new.name) can't be edited yet")) }
        if old.opaque != new.opaque {
            let kind = new.opaque.first(where: { !old.opaque.contains($0) }) ?? old.opaque.first(where: { !new.opaque.contains($0) }) ?? ""
            let word = kind.split(separator: " ").first.map(String.init) ?? lt("khối", "block")
            issue(new.path, nil, lt("\(word) của bảng \(new.name) đã đổi nhưng chưa áp dụng được (partition, hierarchy chưa sửa được)", "\(word) of table \(new.name) changed but can't be applied yet (partitions and hierarchies can't be edited yet)"))
        }
        // Measure
        let oldM = Dictionary(old.measures.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let newMNames = Set(new.measures.map(\.name))
        for m in old.measures where !newMNames.contains(m.name) { edits.append(.deleteMeasure(table: new.name, name: m.name)) }
        for m in new.measures {
            guard let before = oldM[m.name] else {
                if !m.other.isEmpty { issue(new.path, m.line, lt("measure mới \(m.name) có thuộc tính chưa hỗ trợ: \(m.other.keys.sorted().joined(separator: ", "))", "new measure \(m.name) has unsupported properties: \(m.other.keys.sorted().joined(separator: ", "))")) }
                edits.append(.addMeasure(NewMeasure(table: new.name, name: m.name, expression: m.expression, formatString: m.formatString,
                                                    displayFolder: m.displayFolder, description: m.description, isHidden: m.isHidden)))
                continue
            }
            if before.other != m.other { issue(new.path, m.line, lt("thuộc tính khác của measure \(m.name) (ví dụ lineageTag) chưa sửa được", "other properties of measure \(m.name) (for example lineageTag) can't be edited yet"), unrepresented: true) }
            var patch = MeasurePatch()
            if before.expression != m.expression { patch.expression = m.expression }
            patch.formatString = assign(before.formatString, m.formatString)
            patch.displayFolder = assign(before.displayFolder, m.displayFolder)
            patch.description = assign(before.description, m.description)
            if before.isHidden != m.isHidden { patch.isHidden = m.isHidden }
            if patch != MeasurePatch() { edits.append(.updateMeasure(table: new.name, name: m.name, patch: patch)) }
        }
        // Cột
        let oldC = Dictionary(old.columns.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let newCNames = Set(new.columns.map(\.name))
        for c in old.columns where !newCNames.contains(c.name) { issue(new.path, nil, lt("xoá cột \(c.name) chưa được hỗ trợ", "deleting column \(c.name) isn't supported yet")) }
        for c in new.columns {
            guard let before = oldC[c.name] else { issue(new.path, c.line, lt("cột mới \(c.name) cần dữ liệu, hãy tạo qua Power Query hoặc Cột mới", "the new column \(c.name) needs data; create it through Power Query or New column")); continue }
            if before.dataType != c.dataType { issue(new.path, c.line, lt("đổi kiểu dữ liệu của cột \(c.name) chưa được hỗ trợ", "changing the data type of column \(c.name) isn't supported yet")) }
            if before.expression != c.expression { issue(new.path, c.line, lt("cột tính toán \(c.name) chỉ xem, chưa sửa được công thức", "calculated column \(c.name) is read-only; its formula can't be edited yet")) }
            if before.isKey != c.isKey || before.sourceColumn != c.sourceColumn { issue(new.path, c.line, lt("isKey và sourceColumn của cột \(c.name) chưa sửa được", "isKey and sourceColumn of column \(c.name) can't be edited yet")) }
            if before.other != c.other { issue(new.path, c.line, lt("thuộc tính khác của cột \(c.name) (ví dụ lineageTag) chưa sửa được", "other properties of column \(c.name) (for example lineageTag) can't be edited yet"), unrepresented: true) }
            var patch = ColumnPatch()
            if before.isHidden != c.isHidden { patch.isHidden = c.isHidden }
            patch.formatString = assign(before.formatString, c.formatString)
            patch.displayFolder = assign(before.displayFolder, c.displayFolder)
            patch.description = assign(before.description, c.description)
            patch.dataCategory = assign(before.dataCategory, c.dataCategory)
            patch.sortBy = assign(before.sortByColumn, c.sortByColumn)
            if before.summarizeBy != c.summarizeBy {
                if let name = c.summarizeBy, let code = summarizeCode(name) { patch.summarizeBy = code }
                else { issue(new.path, c.line, lt("summarizeBy của cột \(c.name) không hợp lệ", "summarizeBy of column \(c.name) isn't valid")) }
            }
            if patch != ColumnPatch() { edits.append(.updateColumn(table: new.name, name: c.name, patch: patch)) }
        }
    }
}
