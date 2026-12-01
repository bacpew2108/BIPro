// Phase O Nhóm 4 (O4-01): Đọc/ghi mẫu báo cáo Power BI Template (`.pbit`).
// Tệp `.pbit` là ZIP giống `.pbix` nhưng KHÔNG chứa `DataModel` nhị phân, thay bằng `DataModelSchema` UTF-16LE JSON.
import Foundation

public struct PBITParameterSpec: Codable, Equatable, Sendable, Identifiable {
    public var id: String { name }
    public var name: String
    public var defaultValue: String
    public var description: String?

    public init(name: String, defaultValue: String = "", description: String? = nil) {
        self.name = name
        self.defaultValue = defaultValue
        self.description = description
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
    public static func buildDataModelSchema(from metadata: ModelMetadata) throws -> Data {
        var tablesArray: [[String: Any]] = []
        for table in metadata.tables where table.isUserTable {
            let tableColumns = metadata.columns
                .filter { $0.tableName == table.name && !$0.name.hasPrefix("RowNumber-") }
            let cols: [[String: Any]] = tableColumns.map { col in
                var d: [String: Any] = [
                    "name": col.name,
                    "dataType": col.dataType.tmdlName,
                    "sourceColumn": col.sourceColumn ?? col.name,
                ]
                if let fmt = col.formatString { d["formatString"] = fmt }
                if col.isHidden { d["isHidden"] = true }
                return d
            }
            let measures: [[String: Any]] = metadata.measures
                .filter { $0.tableName == table.name }
                .map { m in
                    var d: [String: Any] = [
                        "name": m.name,
                        "expression": m.expression,
                    ]
                    if let fmt = m.formatString { d["formatString"] = fmt }
                    return d
                }
            let rawMQuery: String
            if let q = metadata.partitionQueries[table.name], !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rawMQuery = q
            } else {
                let colList = tableColumns.map { "\"\($0.name.replacingOccurrences(of: "\"", with: "\"\""))\"" }.joined(separator: ", ")
                rawMQuery = "let\n    Source = #table({\(colList)}, {})\nin\n    Source"
            }
            let partition: [String: Any] = [
                "name": table.name,
                "mode": "import",
                "source": [
                    "type": "m",
                    "expression": rawMQuery.components(separatedBy: "\n"),
                ],
            ]
            var tObj: [String: Any] = [
                "name": table.name,
                "columns": cols,
                "partitions": [partition],
            ]
            if !measures.isEmpty { tObj["measures"] = measures }
            if table.isHidden { tObj["isHidden"] = true }
            tablesArray.append(tObj)
        }

        let relsArray: [[String: Any]] = metadata.relationships.map { r in
            [
                "name": r.name,
                "fromTable": r.fromTable,
                "fromColumn": r.fromColumn,
                "toTable": r.toTable,
                "toColumn": r.toColumn,
                "isActive": r.isActive,
            ]
        }

        let root: [String: Any] = [
            "name": "SemanticModel",
            "compatibilityLevel": 1567,
            "model": [
                "culture": "en-US",
                "dataAccessOptions": [
                    "legacyRedirects": true,
                    "returnErrorValuesAsNull": true,
                ],
                "defaultPowerBIDataSourceVersion": "powerBI_V3",
                "tables": tablesArray,
                "relationships": relsArray,
            ],
        ]
        let utf8 = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        let str = String(decoding: utf8, as: UTF8.self)
        return str.data(using: .utf16LittleEndian) ?? utf8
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
        let archive = try ZipArchive(url: pbitURL)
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

    private static func extractParameters(from schemaData: Data) -> [PBITParameterSpec] {
        let utf8: Data
        if schemaData.count >= 2 && schemaData[0] == 0xFF && schemaData[1] == 0xFE,
           let s = String(data: schemaData.dropFirst(2), encoding: .utf16LittleEndian) {
            utf8 = Data(s.utf8)
        } else if schemaData.count >= 2 && schemaData[1] == 0x00,
                  let s = String(data: schemaData, encoding: .utf16LittleEndian) {
            utf8 = Data(s.utf8)
        } else {
            utf8 = schemaData
        }
        guard let root = try? JSONSerialization.jsonObject(with: utf8) as? [String: Any],
              let model = root["model"] as? [String: Any],
              let expressions = model["expressions"] as? [[String: Any]] else {
            return []
        }
        var out: [PBITParameterSpec] = []
        for expr in expressions {
            guard let name = expr["name"] as? String else { continue }
            let rawExpr: String
            if let s = expr["expression"] as? String {
                rawExpr = s
            } else if let arr = expr["expression"] as? [String] {
                rawExpr = arr.joined(separator: "\n")
            } else {
                continue
            }
            if rawExpr.contains("IsParameterQuery=true") || rawExpr.contains("IsParameterQuery = true") {
                let firstToken = rawExpr.components(separatedBy: " meta ").first?
                    .trimmingCharacters(in: CharacterSet(charactersIn: " \"'\n\r\t")) ?? ""
                out.append(PBITParameterSpec(name: name, defaultValue: firstToken, description: expr["description"] as? String))
            }
        }
        return out
    }
}
