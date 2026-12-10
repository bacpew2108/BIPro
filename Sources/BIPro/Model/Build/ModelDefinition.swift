// Đợt 022 (T006, research R3): định nghĩa mô hình trung gian đọc từ `DataModelSchema` (TOM JSON) của `.pbit` và từ TMDL của dự án
// `.pbip`. `ModelBuilder` biến định nghĩa này thành mô hình có dữ liệu bằng các `ModelEdit` T3 đã qua cổng Desktop.
// Chỉ giữ phần dựng mô hình cần: bảng, cột, measure, phân vùng, quan hệ, biểu thức/tham số, chú thích mô hình.

import Foundation
import PBIXKit

struct ModelDefinition: Sendable, Equatable {
    struct Column: Sendable, Equatable {
        var name: String
        /// Tên kiểu TOM/TMDL: `string`, `int64`, `double`, `decimal`, `dateTime`, `boolean`, `binary`.
        var dataType: String?
        var sourceColumn: String?
        /// Cột tính toán DAX.
        var expression: String?
        var formatString: String?
        var isHidden = false
        var summarizeBy: String?
        var dataCategory: String?
        var sortByColumn: String?
        var displayFolder: String?
        var description: String?
    }

    struct Measure: Sendable, Equatable {
        var name: String
        var expression: String
        var formatString: String?
        var displayFolder: String?
        var description: String?
        var isHidden = false
    }

    enum Partition: Sendable, Equatable {
        /// Truy vấn Power Query M.
        case m(String)
        /// Bảng tính toán DAX.
        case dax(String)
        case none
    }

    struct Table: Sendable, Equatable {
        var name: String
        var isHidden = false
        var description: String?
        var columns: [Column] = []
        var measures: [Measure] = []
        var partition: Partition = .none
        /// `LocalDateTable_*` / `DateTableTemplate_*` của Auto date/time: không phát lại, `AutoDateTime` tạo lại khi nạp.
        var isAutoDateTable = false
    }

    struct Relationship: Sendable, Equatable {
        var name: String
        var fromTable: String
        var fromColumn: String
        var toTable: String
        var toColumn: String
        var isActive = true
        /// 1 = một chiều, 2 = hai chiều (enum TOM `CrossFilteringBehavior`).
        var crossFilteringBehavior = 1
        var joinOnDateBehavior: String?
    }

    struct Expression: Sendable, Equatable {
        var name: String
        var expression: String
        var description: String?
        /// `meta [IsParameterQuery=true, …]`: tham số Power Query.
        var isParameter: Bool
    }

    var tables: [Table] = []
    var relationships: [Relationship] = []
    var expressions: [Expression] = []
    var annotations: [String: String] = [:]

    struct DefinitionError: Error, CustomStringConvertible {
        var description: String
    }

    static func isAutoDateTableName(_ name: String) -> Bool {
        name.hasPrefix(AutoDateTime.localTablePrefix) || name.hasPrefix(AutoDateTime.templateTablePrefix)
    }

    static func isParameterExpression(_ expression: String) -> Bool {
        expression.range(of: #"IsParameterQuery\s*=\s*true"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

// MARK: - TOM JSON (`DataModelSchema` của `.pbit`)

extension ModelDefinition {
    /// `data`: `DataModelSchema` như trong tệp (UTF-16LE không BOM) hoặc đã đổi sang UTF-8.
    init(tomJSON data: Data) throws {
        let utf8 = Self.utf8JSON(data)
        guard let root = try JSONSerialization.jsonObject(with: utf8) as? [String: Any],
              let model = root["model"] as? [String: Any] else {
            throw DefinitionError(description: biN("DataModelSchema không có khối \"model\".", "DataModelSchema has no \"model\" block."))
        }
        self.init()
        for raw in model["tables"] as? [[String: Any]] ?? [] {
            guard let name = raw["name"] as? String else { continue }
            var table = Table(name: name, isHidden: raw["isHidden"] as? Bool ?? false, description: Self.text(raw["description"]))
            let annotations = Self.annotations(raw["annotations"])
            table.isAutoDateTable = Self.isAutoDateTableName(name)
                || annotations["__PBI_LocalDateTable"] == "true" || annotations["__PBI_TemplateDateTable"] == "true"
            for c in raw["columns"] as? [[String: Any]] ?? [] {
                guard let colName = c["name"] as? String, c["type"] as? String != "rowNumber" else { continue }
                let calculated = c["type"] as? String == "calculated"
                table.columns.append(Column(
                    name: colName, dataType: c["dataType"] as? String, sourceColumn: c["sourceColumn"] as? String,
                    expression: calculated ? Self.text(c["expression"]) : nil, formatString: c["formatString"] as? String,
                    isHidden: c["isHidden"] as? Bool ?? false, summarizeBy: c["summarizeBy"] as? String,
                    dataCategory: c["dataCategory"] as? String, sortByColumn: c["sortByColumn"] as? String,
                    displayFolder: c["displayFolder"] as? String, description: Self.text(c["description"])))
            }
            for m in raw["measures"] as? [[String: Any]] ?? [] {
                guard let measureName = m["name"] as? String else { continue }
                table.measures.append(Measure(
                    name: measureName, expression: Self.text(m["expression"]) ?? "", formatString: m["formatString"] as? String,
                    displayFolder: m["displayFolder"] as? String, description: Self.text(m["description"]),
                    isHidden: m["isHidden"] as? Bool ?? false))
            }
            if let source = (raw["partitions"] as? [[String: Any]])?.first?["source"] as? [String: Any] {
                let expression = Self.text(source["expression"]) ?? ""
                switch source["type"] as? String {
                case "m": table.partition = .m(expression)
                case "calculated": table.partition = .dax(expression)
                default: table.partition = .none
                }
            }
            tables.append(table)
        }
        for r in model["relationships"] as? [[String: Any]] ?? [] {
            guard let fromTable = r["fromTable"] as? String, let fromColumn = r["fromColumn"] as? String,
                  let toTable = r["toTable"] as? String, let toColumn = r["toColumn"] as? String else { continue }
            relationships.append(Relationship(
                name: r["name"] as? String ?? UUID().uuidString.lowercased(), fromTable: fromTable, fromColumn: fromColumn,
                toTable: toTable, toColumn: toColumn, isActive: r["isActive"] as? Bool ?? true,
                crossFilteringBehavior: r["crossFilteringBehavior"] as? String == "bothDirections" ? 2 : 1,
                joinOnDateBehavior: r["joinOnDateBehavior"] as? String))
        }
        for e in model["expressions"] as? [[String: Any]] ?? [] {
            guard let name = e["name"] as? String, let text = Self.text(e["expression"]) else { continue }
            expressions.append(Expression(name: name, expression: text, description: Self.text(e["description"]),
                                          isParameter: Self.isParameterExpression(text)))
        }
        annotations = Self.annotations(model["annotations"])
    }

    /// TOM ghi biểu thức nhiều dòng thành mảng chuỗi.
    private static func text(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let lines = value as? [String] { return lines.joined(separator: "\n") }
        return nil
    }

    private static func annotations(_ value: Any?) -> [String: String] {
        var result: [String: String] = [:]
        for item in value as? [[String: Any]] ?? [] {
            if let name = item["name"] as? String { result[name] = text(item["value"]) ?? "" }
        }
        return result
    }

    /// `.pbit` lưu UTF-16LE không BOM; chấp nhận cả UTF-8 (có hoặc không BOM).
    static func utf8JSON(_ data: Data) -> Data {
        let bytes = [UInt8](data.prefix(4))
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { return data.dropFirst(3) }
        if bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xFE {
            return Data((String(data: data.dropFirst(2), encoding: .utf16LittleEndian) ?? "").utf8)
        }
        if bytes.count >= 2, bytes[1] == 0, bytes[0] != 0 {
            return Data((String(data: data, encoding: .utf16LittleEndian) ?? "").utf8)
        }
        return data
    }
}

// MARK: - TMDL (thư mục `definition/` của `<X>.SemanticModel`)

extension ModelDefinition {
    init(tmdl model: TMDLModel) throws {
        self.init()
        for t in model.tables {
            var table = Table(name: t.name, isHidden: t.isHidden, description: t.description)
            table.isAutoDateTable = Self.isAutoDateTableName(t.name)
                || t.opaque.contains { $0.hasPrefix("annotation __PBI_LocalDateTable") || $0.hasPrefix("annotation __PBI_TemplateDateTable") }
            table.columns = t.columns.map {
                Column(name: $0.name, dataType: $0.dataType, sourceColumn: $0.sourceColumn.map(Self.unbracketed), expression: $0.expression,
                       formatString: $0.formatString, isHidden: $0.isHidden, summarizeBy: $0.summarizeBy, dataCategory: $0.dataCategory,
                       sortByColumn: $0.sortByColumn, displayFolder: $0.displayFolder, description: $0.description)
            }
            table.measures = t.measures.map {
                Measure(name: $0.name, expression: $0.expression, formatString: $0.formatString, displayFolder: $0.displayFolder,
                        description: $0.description, isHidden: $0.isHidden)
            }
            if let partition = t.partitions.first {
                switch partition.kind {
                case "m": table.partition = .m(partition.source)
                case "calculated": table.partition = .dax(partition.source)
                default: table.partition = .none
                }
            }
            tables.append(table)
        }
        relationships = model.relationships.map {
            Relationship(name: $0.name, fromTable: $0.fromTable, fromColumn: $0.fromColumn, toTable: $0.toTable, toColumn: $0.toColumn,
                         isActive: $0.isActive, crossFilteringBehavior: $0.crossFilteringBehavior,
                         joinOnDateBehavior: $0.other["joinOnDateBehavior"])
        }
        for (path, text) in model.otherDocuments.sorted(by: { $0.key < $1.key }) {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            if path.hasSuffix("model.tmdl") { annotations.merge(Self.tmdlAnnotations(lines, depth: 0)) { $1 } }
            expressions += Self.tmdlExpressions(lines)
        }
    }

    /// Cột nguồn TMDL của bảng tính toán có dạng `[Date]`.
    private static func unbracketed(_ name: String) -> String {
        name.hasPrefix("[") && name.hasSuffix("]") ? String(name.dropFirst().dropLast()) : name
    }

    private static func depth(_ line: String) -> Int { line.prefix { $0 == "\t" }.count }

    /// `annotation <tên> = <giá trị>` ở cấp `depth`.
    private static func tmdlAnnotations(_ lines: [String], depth wanted: Int) -> [String: String] {
        var result: [String: String] = [:]
        for line in lines where depth(line) == wanted {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("annotation "), let eq = text.firstIndex(of: "=") else { continue }
            let name = text[text.index(text.startIndex, offsetBy: "annotation ".count)..<eq].trimmingCharacters(in: .whitespaces)
            result[name] = text[text.index(after: eq)...].trimmingCharacters(in: .whitespaces)
        }
        return result
    }

    /// `expression <tên> = <biểu thức>` (một dòng, hoặc `=` rồi khối thụt sâu hơn hai cấp); `/// mô tả` ngay trên.
    private static func tmdlExpressions(_ lines: [String]) -> [Expression] {
        var result: [Expression] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            let text = line.trimmingCharacters(in: .whitespaces)
            guard depth(line) == 0, text.hasPrefix("expression "), let eq = text.firstIndex(of: "=") else { i += 1; continue }
            var name = text[text.index(text.startIndex, offsetBy: "expression ".count)..<eq].trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("'"), name.hasSuffix("'"), name.count >= 2 {
                name = String(name.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
            }
            var body = text[text.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            var j = i + 1
            if body.isEmpty {
                var block: [String] = []
                while j < lines.count, depth(lines[j]) >= 2 || lines[j].trimmingCharacters(in: .whitespaces).isEmpty {
                    if depth(lines[j]) >= 2 { block.append(String(lines[j].dropFirst(2))) }
                    j += 1
                }
                body = block.joined(separator: "\n")
            }
            while j < lines.count, depth(lines[j]) >= 1 { j += 1 }
            var description: [String] = []
            var k = i - 1
            while k >= 0, lines[k].hasPrefix("///") {
                description.insert(String(lines[k].dropFirst(3)).trimmingCharacters(in: .whitespaces), at: 0)
                k -= 1
            }
            result.append(Expression(name: name, expression: body, description: description.isEmpty ? nil : description.joined(separator: "\n"),
                                     isParameter: isParameterExpression(body)))
            i = j
        }
        return result
    }
}
