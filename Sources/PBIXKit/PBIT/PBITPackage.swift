// Phase O Nhóm 4 (O4-01): Đọc/ghi mẫu báo cáo Power BI Template (`.pbit`).
// Tệp `.pbit` là ZIP giống `.pbix` nhưng KHÔNG chứa `DataModel` nhị phân, thay bằng `DataModelSchema` UTF-16LE JSON.
import Foundation

/// Kiểu tham số Power Query, theo `Type="…"` trong bản ghi `meta` (Desktop 2.160, QUAN-SAT §3.2).
public enum MParamType: String, Sendable, Equatable, CaseIterable {
    case any = "Any", text = "Text", number = "Number", date = "Date", dateTime = "DateTime", dateTimeZone = "DateTimeZone"
    case time = "Time", duration = "Duration", logical = "Logical", binary = "Binary"
}

public enum PBITParameterError: Error, Equatable, Sendable, CustomStringConvertible {
    /// Tham số bắt buộc còn trống.
    case missing(String)
    /// Giá trị không đổi được sang kiểu của tham số.
    case invalid(String, type: MParamType)

    public var description: String {
        switch self {
        case .missing(let name): lt("Tham số \(name) là bắt buộc.", "Parameter \(name) is required.")
        case .invalid(let name, let type): lt("Giá trị của \(name) không phải kiểu \(type.rawValue).", "The value of \(name) is not of type \(type.rawValue).")
        }
    }
}

/// Tham số của mẫu: `<giá trị hiện tại> meta [IsParameterQuery=true, List={…}, DefaultValue=…, Type="…", IsParameterQueryRequired=…]`.
public struct PBITParameterSpec: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public var name: String
    public var description: String?
    public var type: MParamType
    public var isRequired: Bool
    /// Văn bản hiển thị trong hộp hỏi (văn bản không ngoặc kép, ngày `yyyy-MM-dd`…). Lấy `DefaultValue`, không lấy giá trị hiện tại
    /// `null` (Desktop ghi `null` cho mọi tham số khi xuất mẫu).
    public var defaultValue: String?
    /// `List={…}`: tham số là danh sách chọn.
    public var allowedValues: [String]?

    public init(name: String, description: String? = nil, type: MParamType = .text, isRequired: Bool = true,
                defaultValue: String? = nil, allowedValues: [String]? = nil) {
        self.name = name
        self.description = description
        self.type = type
        self.isRequired = isRequired
        self.defaultValue = defaultValue
        self.allowedValues = allowedValues
    }

    /// Đọc từ biểu thức M của một `expression`; nil khi không phải tham số.
    public static func parse(name: String, description: String?, expression: String) -> PBITParameterSpec? {
        guard let split = MetaRecord.split(expression) else { return nil }
        let fields = MetaRecord.fields(split.record)
        guard fields["IsParameterQuery"]?.lowercased() == "true" else { return nil }
        let type = fields["Type"].map(MetaRecord.unquote).flatMap(MParamType.init(rawValue:)) ?? .any
        var spec = PBITParameterSpec(name: name, description: description, type: type,
                                     isRequired: fields["IsParameterQueryRequired"]?.lowercased() == "true")
        if let list = fields["List"], list.hasPrefix("{"), list.hasSuffix("}") {
            spec.allowedValues = MetaRecord.items(String(list.dropFirst().dropLast())).map(MetaRecord.display)
        }
        if let value = fields["DefaultValue"], value != "null" {
            spec.defaultValue = MetaRecord.display(value)
        } else if split.value != "null", !split.value.isEmpty {
            spec.defaultValue = MetaRecord.display(split.value)   // [SUY ĐOÁN] mẫu không có DefaultValue: giá trị hiện tại
        }
        return spec
    }
}

/// Đọc bản ghi `meta [...]` của tham số (cú pháp M đơn giản: chuỗi `"…"` thoát `""`, ngoặc lồng `{}` `[]` `()`).
enum MetaRecord {
    /// Tách `<giá trị> meta [<bản ghi>]` ở chữ `meta` cấp ngoài cùng.
    static func split(_ expression: String) -> (value: String, record: String)? {
        let chars = Array(expression)
        var depth = 0, inString = false, i = 0
        while i < chars.count {
            let c = chars[i]
            if inString {
                if c == "\"" { if i + 1 < chars.count, chars[i + 1] == "\"" { i += 2; continue }; inString = false }
            } else if c == "\"" { inString = true }
            else if "{[(".contains(c) { depth += 1 }
            else if "}])".contains(c) { depth -= 1 }
            else if depth == 0, c == "m", i > 0, chars[i - 1].isWhitespace, String(chars[i..<min(i + 5, chars.count)]) == "meta ",
                    let open = chars[(i + 5)...].firstIndex(of: "["), chars[(i + 5)..<open].allSatisfy(\.isWhitespace),
                    let close = chars.lastIndex(of: "]") {
                return (String(chars[..<i]).trimmingCharacters(in: .whitespacesAndNewlines), String(chars[(open + 1)..<close]))
            }
            i += 1
        }
        return nil
    }

    /// Phần tử cách nhau bởi dấu phẩy cấp ngoài cùng.
    static func items(_ text: String) -> [String] {
        var out: [String] = [], current = "", depth = 0, inString = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inString {
                current.append(c)
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { current.append("\""); i += 2; continue }
                    inString = false
                }
            } else if c == "\"" { inString = true; current.append(c) }
            else if "{[(".contains(c) { depth += 1; current.append(c) }
            else if "}])".contains(c) { depth -= 1; current.append(c) }
            else if c == ",", depth == 0 { out.append(current.trimmingCharacters(in: .whitespacesAndNewlines)); current = "" }
            else { current.append(c) }
            i += 1
        }
        let last = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !last.isEmpty { out.append(last) }
        return out
    }

    static func fields(_ record: String) -> [String: String] {
        var out: [String: String] = [:]
        for item in items(record) {
            guard let eq = item.firstIndex(of: "=") else { continue }
            out[item[..<eq].trimmingCharacters(in: .whitespaces)] = item[item.index(after: eq)...].trimmingCharacters(in: .whitespaces)
        }
        return out
    }

    static func unquote(_ text: String) -> String {
        guard text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") else { return text }
        return String(text.dropFirst().dropLast()).replacingOccurrences(of: "\"\"", with: "\"")
    }

    /// Literal M → văn bản cho ô nhập: chuỗi bỏ ngoặc, `#date(y, m, d)` → `yyyy-MM-dd`, `#datetime(…)` → `yyyy-MM-dd HH:mm:ss`,
    /// `#datetimezone(…, h, m)` → `yyyy-MM-dd HH:mm:ss ±hh:mm`.
    static func display(_ literal: String) -> String {
        let text = literal.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("\"") { return unquote(text) }
        for (prefix, count) in [("#datetimezone(", 8), ("#datetime(", 6), ("#date(", 3), ("#time(", 3)] where text.hasPrefix(prefix) && text.hasSuffix(")") {
            let raw = items(String(text.dropFirst(prefix.count).dropLast())).map { Double($0) }
            guard raw.count == count, raw.allSatisfy({ $0 != nil }) else { return text }
            let n = raw.map { Int($0!) }
            func two(_ v: Int) -> String { v < 10 ? "0\(v)" : "\(v)" }
            switch prefix {
            case "#date(": return "\(n[0])-\(two(n[1]))-\(two(n[2]))"
            case "#time(": return "\(two(n[0])):\(two(n[1])):\(two(n[2]))"
            case "#datetime(": return "\(n[0])-\(two(n[1]))-\(two(n[2])) \(two(n[3])):\(two(n[4])):\(two(n[5]))"
            default:
                let sign = n[6] < 0 || n[7] < 0 ? "-" : "+"
                return "\(n[0])-\(two(n[1]))-\(two(n[2])) \(two(n[3])):\(two(n[4])):\(two(n[5])) \(sign)\(two(abs(n[6]))):\(two(abs(n[7])))"
            }
        }
        return text
    }
}

/// Tiêm giá trị người dùng nhập vào tham số của `DataModelSchema` (thay phần trước `meta`, giữ nguyên bản ghi `meta`).
public enum PBITParameterInjector {
    /// `values`: tên tham số → văn bản trong ô nhập. Tham số không có trong `values` giữ biểu thức cũ. Trả JSON UTF-8.
    public static func inject(values: [String: String], specs: [PBITParameterSpec], into schema: Data) throws -> Data {
        var literals: [String: String] = [:]
        for spec in specs {
            let raw = (values[spec.name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty {
                if spec.isRequired { throw PBITParameterError.missing(spec.name) }
                literals[spec.name] = "null"
                continue
            }
            guard let literal = literal(raw, type: spec.type) else { throw PBITParameterError.invalid(spec.name, type: spec.type) }
            literals[spec.name] = literal
        }
        guard var root = try JSONSerialization.jsonObject(with: PBITReader.utf8JSON(schema)) as? [String: Any],
              var model = root["model"] as? [String: Any] else {
            throw WriteError.invalid(lt("DataModelSchema không có khối model", "DataModelSchema has no model block"))
        }
        var expressions = model["expressions"] as? [[String: Any]] ?? []
        for i in expressions.indices {
            guard let name = expressions[i]["name"] as? String, let literal = literals[name] else { continue }
            let text = (expressions[i]["expression"] as? String) ?? (expressions[i]["expression"] as? [String])?.joined(separator: "\n") ?? ""
            guard let split = MetaRecord.split(text) else { continue }
            expressions[i]["expression"] = "\(literal) meta [\(split.record)]"
        }
        model["expressions"] = expressions
        root["model"] = model
        return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
    }

    /// Literal M của `text` theo kiểu; nil khi không đổi được.
    public static func literal(_ text: String, type: MParamType) -> String? {
        let value = text.trimmingCharacters(in: .whitespaces)
        func quoted() -> String { "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        switch type {
        case .text, .any, .binary:
            return quoted()
        case .number:
            guard let number = Double(value), number.isFinite else { return nil }
            return number == number.rounded() && abs(number) < 1e15 ? String(Int64(number)) : String(number)
        case .logical:
            switch value.lowercased() { case "true": return "true"; case "false": return "false"; default: return nil }
        case .date:
            guard let d = dateParts(value), d.count == 3 else { return nil }
            return "#date(\(d[0]), \(d[1]), \(d[2]))"
        case .dateTime, .dateTimeZone:
            var pieces = value.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            // DateTimeZone: phần cuối `±hh:mm` là độ lệch múi giờ; thiếu thì +00:00 `[SUY ĐOÁN]`.
            var offset = [0, 0]
            if type == .dateTimeZone, let last = pieces.last, last.first == "+" || last.first == "-", pieces.count > 1 {
                let sign = last.first == "-" ? -1 : 1
                let hm = last.dropFirst().split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
                guard hm.count == 2, let h = hm[0], let m = hm[1], (0...14).contains(h), (0..<60).contains(m) else { return nil }
                offset = [sign * h, sign * m]
                pieces.removeLast()
            }
            guard (1...2).contains(pieces.count), let d = dateParts(pieces[0]) else { return nil }
            guard let t = pieces.count > 1 ? timeParts(pieces[1]) : [0, 0, 0] else { return nil }
            if type == .dateTimeZone {
                return "#datetimezone(\(d[0]), \(d[1]), \(d[2]), \(t[0]), \(t[1]), \(t[2]), \(offset[0]), \(offset[1]))"
            }
            return "#datetime(\(d[0]), \(d[1]), \(d[2]), \(t[0]), \(t[1]), \(t[2]))"
        case .time:
            guard let t = timeParts(value) else { return nil }
            return "#time(\(t[0]), \(t[1]), \(t[2]))"
        case .duration:
            guard let number = Double(value) else { return nil }
            return "#duration(\(Int(number)), 0, 0, 0)"
        }
    }

    private static func dateParts(_ text: String) -> [Int]? {
        let raw = text.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard raw.allSatisfy({ $0 != nil }) else { return nil }
        let parts = raw.map { $0! }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        var components = DateComponents(); components.year = parts[0]; components.month = parts[1]; components.day = parts[2]
        guard components.isValidDate(in: Calendar(identifier: .gregorian)) else { return nil }
        return parts
    }

    private static func timeParts(_ text: String) -> [Int]? {
        let raw = text.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard (2...3).contains(raw.count), raw.allSatisfy({ $0 != nil }) else { return nil }
        var parts = raw.map { $0! }
        if parts.count == 2 { parts.append(0) }
        guard (0..<24).contains(parts[0]), (0..<60).contains(parts[1]), (0..<60).contains(parts[2]) else { return nil }
        return parts
    }
}

public struct PBITPackage: Sendable, Equatable {
    public var dataModelSchemaJSON: Data
    public var reportParts: [String: Data]
    public var parameters: [PBITParameterSpec]

    public init(dataModelSchemaJSON: Data, reportParts: [String: Data], parameters: [PBITParameterSpec] = []) {
        self.dataModelSchemaJSON = dataModelSchemaJSON
        self.reportParts = reportParts
        self.parameters = parameters
    }
}

public enum PBITWriter {
    /// Xây `DataModelSchema` JSON chuẩn Power BI từ `ModelMetadata` (không chứa dữ liệu dòng hay mật khẩu).
    /// Như Desktop 2.160 (QUAN-SAT §3.2, đợt 022 T054): tham số giữ bản ghi `meta` và giá trị hiện tại thành `null`; cột tính toán
    /// `type: calculated`; bảng tính toán phân vùng `calculated`; bảng Auto date/time không ghi (Desktop tạo lại khi Load) `[SUY ĐOÁN]`;
    /// chú thích mô hình giữ nguyên. Mã hoá UTF-16LE không BOM.
    public static func buildDataModelSchema(from metadata: ModelMetadata) throws -> Data {
        let tableNames = Set(metadata.tables.filter(\.isUserTable).map(\.name))
        var tablesArray: [[String: Any]] = []
        for table in metadata.tables where table.isUserTable {
            let calculatedTable = metadata.calculatedTableExpressions[table.name]
            let tableColumns = metadata.columns
                .filter { $0.tableName == table.name && $0.kind != .rowNumber && !$0.name.hasPrefix("RowNumber-") }
            let cols: [[String: Any]] = tableColumns.map { col in
                var d: [String: Any] = ["name": col.name, "dataType": col.dataType.tmdlName]
                if col.kind == .calculated, let expression = col.expression {
                    d["type"] = "calculated"
                    d["expression"] = lines(expression)
                } else if col.kind == .calculatedTableColumn {
                    d["type"] = "calculatedTableColumn"
                    d["sourceColumn"] = col.sourceColumn ?? "[\(col.name)]"
                } else {
                    d["sourceColumn"] = col.sourceColumn ?? col.name
                }
                if let fmt = col.formatString { d["formatString"] = fmt }
                if col.isHidden { d["isHidden"] = true }
                if col.summarizeBy != 1 { d["summarizeBy"] = col.summarizeByName }
                if let category = col.dataCategory { d["dataCategory"] = category }
                if let folder = col.displayFolder { d["displayFolder"] = folder }
                if let description = col.description { d["description"] = description }
                if let sortID = col.sortByColumnID, let sortBy = metadata.columns.first(where: { $0.id == sortID }) { d["sortByColumn"] = sortBy.name }
                return d
            }
            let measures: [[String: Any]] = metadata.measures
                .filter { $0.tableName == table.name }
                .map { m in
                    var d: [String: Any] = ["name": m.name, "expression": lines(m.expression)]
                    if let fmt = m.formatString { d["formatString"] = fmt }
                    if let folder = m.displayFolder { d["displayFolder"] = folder }
                    if let description = m.description { d["description"] = description }
                    if m.isHidden { d["isHidden"] = true }
                    return d
                }
            let source: [String: Any]
            if let calculatedTable {
                source = ["type": "calculated", "expression": lines(calculatedTable)]
            } else if let q = metadata.partitionQueries[table.name], !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                source = ["type": "m", "expression": lines(q)]
            } else {
                let colList = tableColumns.map { "\"\($0.name.replacingOccurrences(of: "\"", with: "\"\""))\"" }.joined(separator: ", ")
                source = ["type": "m", "expression": lines("let\n    Source = #table({\(colList)}, {})\nin\n    Source")]
            }
            var tObj: [String: Any] = [
                "name": table.name,
                "columns": cols,
                "partitions": [["name": table.name, "mode": "import", "source": source]],
            ]
            if !measures.isEmpty { tObj["measures"] = measures }
            if table.isHidden { tObj["isHidden"] = true }
            tablesArray.append(tObj)
        }

        let relsArray: [[String: Any]] = metadata.relationships
            .filter { tableNames.contains($0.fromTable) && tableNames.contains($0.toTable) }
            .map { r in
                var d: [String: Any] = ["name": r.name, "fromTable": r.fromTable, "fromColumn": r.fromColumn,
                                        "toTable": r.toTable, "toColumn": r.toColumn]
                if !r.isActive { d["isActive"] = false }
                if r.crossFilteringBehavior == 2 { d["crossFilteringBehavior"] = "bothDirections" }
                if r.joinOnDateBehavior == 2 { d["joinOnDateBehavior"] = "datePartOnly" }
                return d
            }

        var names = metadata.expressions.filter { metadata.expressionBodies[$0] != nil }
        names += metadata.expressionBodies.keys.filter { !names.contains($0) }.sorted()
        let expressionsArray: [[String: Any]] = names.compactMap { name in
            guard var body = metadata.expressionBodies[name] else { return nil }
            if PBITParameterSpec.parse(name: name, description: nil, expression: body) != nil, let split = MetaRecord.split(body) {
                body = "null meta [\(split.record)]"
            }
            var d: [String: Any] = ["name": name, "kind": "m", "expression": lines(body)]
            if let description = metadata.expressionDescriptions[name] { d["description"] = description }
            return d
        }

        var model: [String: Any] = [
            "culture": metadata.culture ?? "en-US",
            "dataAccessOptions": ["legacyRedirects": true, "returnErrorValuesAsNull": true],
            "defaultPowerBIDataSourceVersion": "powerBI_V3",
            "tables": tablesArray,
            "relationships": relsArray,
        ]
        if !expressionsArray.isEmpty { model["expressions"] = expressionsArray }
        if !metadata.modelAnnotations.isEmpty {
            model["annotations"] = metadata.modelAnnotations.sorted { $0.key < $1.key }.map { ["name": $0.key, "value": $0.value] }
        }
        let root: [String: Any] = ["name": "SemanticModel", "compatibilityLevel": 1567, "model": model]
        let utf8 = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        let str = String(decoding: utf8, as: UTF8.self)
        return str.data(using: .utf16LittleEndian) ?? utf8
    }

    /// TOM ghi biểu thức nhiều dòng thành mảng dòng.
    private static func lines(_ text: String) -> Any {
        let parts = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        return parts.count == 1 ? parts[0] : parts
    }

    /// Ghi tệp `.pbit` ZIP chuẩn OPC của Power BI Desktop (UTF-16LE không BOM cho `Version`/`DataModelSchema`, `[Content_Types].xml` khai báo `/DataModelSchema`, tuyệt đối loại bỏ `DataModel` và `SecurityBindings`).
    public static func write(_ package: PBITPackage, to destinationURL: URL) throws {
        var members: [(path: String, source: ZipWriter.Source)] = []
        let versionData = "1.32".data(using: .utf16LittleEndian) ?? Data("1.32".utf8)
        members.append(("Version", .bytes(versionData, method: 8)))
        members.append(("DataModelSchema", .bytes(package.dataModelSchemaJSON, method: 8)))

        var partNames: [String] = []
        for (path, data) in package.reportParts.sorted(by: { $0.key < $1.key }) {
            let lower = path.lowercased()
            if lower == "datamodel" || lower == "securitybindings" || lower == "datamodelschema" || lower == "version" || lower == "[content_types].xml" {
                continue
            }
            members.append((path, .bytes(data, method: 8)))
            partNames.append(path)
        }

        // Xây [Content_Types].xml chuẩn OPC cho .pbit (không chứa /DataModel, khai báo /DataModelSchema)
        var overrides = [
            #"<Override PartName="/Version" ContentType="" />"#,
            #"<Override PartName="/DataModelSchema" ContentType="" />"#,
        ]
        for name in partNames where !name.contains(".") {
            let ct = (name == "Settings" || name == "Metadata") ? "application/json" : ""
            overrides.append(#"<Override PartName="/\#(name)" ContentType="\#(ct)" />"#)
        }
        let ctXML = "\u{FEFF}" + #"<?xml version="1.0" encoding="utf-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="json" ContentType="" />"# + overrides.joined() + "</Types>"
        members.append(("[Content_Types].xml", .bytes(Data(ctXML.utf8), method: 8)))

        let zipData = try ZipWriter.write(members)
        try zipData.write(to: destinationURL, options: .atomic)
    }

    /// Tạo `PBITPackage` trực tiếp từ một `ZipArchive` `.pbix` + `ModelMetadata`.
    public static func exportFromPBIX(archive: ZipArchive, metadata: ModelMetadata?) throws -> PBITPackage {
        let schemaData: Data
        if let metadata {
            schemaData = try buildDataModelSchema(from: metadata)
        } else {
            let minimal = #"{"name":"SemanticModel","compatibilityLevel":1567,"model":{"culture":"en-US","tables":[]}}"#
            schemaData = minimal.data(using: .utf16LittleEndian) ?? Data(minimal.utf8)
        }

        var reportParts: [String: Data] = [:]
        for entry in archive.entries {
            let lower = entry.path.lowercased()
            if lower == "datamodel" || lower == "securitybindings" { continue }
            if entry.path.hasPrefix("Report/") || lower == "settings" || lower == "metadata" || lower == "[content_types].xml" || lower == "diagramlayout" {
                reportParts[entry.path] = try archive.read(entry)
            }
        }
        return PBITPackage(dataModelSchemaJSON: schemaData, reportParts: reportParts)
    }
}

public enum PBITReader {
    /// Đọc tệp `.pbit` ZIP, xác nhận không chứa `DataModel` nhị phân, giải mã `DataModelSchema` và trích tham số Power Query (nếu có).
    public static func read(pbitURL: URL) throws -> PBITPackage {
        try read(archive: try ZipArchive(url: pbitURL))
    }

    public static func read(data: Data) throws -> PBITPackage {
        try read(archive: try ZipArchive(data: data))
    }

    private static func read(archive: ZipArchive) throws -> PBITPackage {
        guard let schemaEntry = archive.entry("DataModelSchema") else {
            throw WriteError.invalid("Not a valid .pbit template: missing DataModelSchema")
        }
        let schemaBytes = try archive.read(schemaEntry)

        var reportParts: [String: Data] = [:]
        for entry in archive.entries where entry.path != "DataModelSchema" && entry.path != "DataModel" {
            reportParts[entry.path] = try archive.read(entry)
        }

        let params = extractParameters(from: schemaBytes)
        return PBITPackage(dataModelSchemaJSON: schemaBytes, reportParts: reportParts, parameters: params)
    }

    /// `DataModelSchema` → JSON UTF-8 (tệp ghi UTF-16LE không BOM; chấp nhận cả có BOM và UTF-8).
    public static func utf8JSON(_ data: Data) -> Data {
        if data.count >= 2, data[data.startIndex] == 0xFF, data[data.startIndex + 1] == 0xFE {
            return Data((String(data: data.dropFirst(2), encoding: .utf16LittleEndian) ?? "").utf8)
        }
        if data.count >= 2, data[data.startIndex + 1] == 0, data[data.startIndex] != 0 {
            return Data((String(data: data, encoding: .utf16LittleEndian) ?? "").utf8)
        }
        if data.starts(with: [0xEF, 0xBB, 0xBF]) { return data.dropFirst(3) }
        return data
    }

    /// Tham số theo thứ tự trong mẫu (FR-015).
    static func extractParameters(from schemaData: Data) -> [PBITParameterSpec] {
        guard let root = try? JSONSerialization.jsonObject(with: utf8JSON(schemaData)) as? [String: Any],
              let model = root["model"] as? [String: Any] else { return [] }
        return (model["expressions"] as? [[String: Any]] ?? []).compactMap { expr in
            guard let name = expr["name"] as? String else { return nil }
            let text = (expr["expression"] as? String) ?? (expr["expression"] as? [String])?.joined(separator: "\n") ?? ""
            return PBITParameterSpec.parse(name: name, description: expr["description"] as? String, expression: text)
        }
    }
}
